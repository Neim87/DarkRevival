import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

// Wallhaven: find wallpapers on wallhaven.cc. It unfolds under the bar in the middle, like the launcher: a search,
// filters (General / Anime / People, SFW / Sketchy / NSFW, the smallest size, one color), a grid four wide that
// scrolls, 24 pictures a page (the arrows or PageUp / PageDown turn the page). A click
// downloads the picture into your wallpaper folder and sets it (rice-walls wh-search / wh-get).
// Opened by `rice-walls wallhaven` (the Wallhaven button of the wallpaper picker); Esc closes.
PanelWindow {
    id: wh
    screen: Mon.screen
    property bool open: false
    // the bar's look (Settings > DarkShadow bar): its Transparency, its shadow and its style's colors
    readonly property real barAlpha: bc.opacity !== undefined ? bc.opacity : 0.72
    readonly property bool barGoo: bc.style === undefined || ["google", "dynamic", "edge", "frame", "floating"].indexOf(bc.style) >= 0
    NPal { id: pal; theme: "shell"; alpha: Math.min(1, wh.barAlpha + 0.04) }
    readonly property var ink: pal          // the colors, for WhChip (its own `pal` would hide this one)

    Trigger { name: "wallhaven-open"; fresh: true; onFired: function(l) { wh.open = !wh.open } }
    onOpenChanged: {
        if (open) { barProc.running = true; if (items.length === 0 && !srch.running) search(1); focusT.restart() }
    }
    Timer { id: focusT; interval: 60; onTriggered: field.forceActiveFocus() }

    // under the bar (rice-bar state: its height and style), like the power menu
    property var bc: ({})
    readonly property real barTop: bc.position === "bottom" || bc.enabled === false ? 16
                                : (bc.height ? bc.height : 38) + (bc.style === "flat" ? 0 : 16) + 8
    Process {
        id: barProc
        command: ["bash", "-c", "\"$HOME/.local/bin/rice-bar\" state 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: { try { wh.bc = JSON.parse(text) } catch (e) { } } }
    }

    // ---------- the search ----------
    property var items: []
    property int page: 1
    property int last: 1
    property string error: ""
    property string asked: ""
    property string fetching: ""          // the picture being downloaded
    property string done: ""              // the last one set
    // ---------- the filters ----------
    property var cats: [true, true, true]           // General, Anime, People
    property var pur: [true, false, false]          // SFW, Sketchy, NSFW (NSFW needs your API key)
    property bool hasKey: false
    // the shape of the picture (Wallhaven's ratios), from a list that drops from its chip
    property string ratio: ""
    property bool ratioOpen: false
    readonly property var ratios: [{ k: "", n: "Any shape" }, { head: "Wide" }, { k: "landscape", n: "All wide" }, { k: "16x9", n: "16:9" },
                                   { k: "16x10", n: "16:10" }, { k: "21x9", n: "21:9 ultrawide" }, { k: "32x9", n: "32:9" }, { k: "48x9", n: "48:9" },
                                   { head: "Tall" }, { k: "portrait", n: "All tall" }, { k: "9x16", n: "9:16" }, { k: "10x16", n: "10:16" },
                                   { k: "9x18", n: "9:18" }, { head: "Other" }, { k: "1x1", n: "1:1" }, { k: "3x2", n: "3:2" }, { k: "4x3", n: "4:3" },
                                   { k: "5x4", n: "5:4" }]
    function closeLists() { sortOpen = false; ratioOpen = false; keyOpen = false }
    property string hue: ""
    readonly property var colors: ["660000", "990000", "cc0000", "cc3333", "ea4c88", "993399", "663399", "333399", "0066cc", "0099cc",
                                   "66cccc", "77cc33", "669900", "336600", "666600", "999900", "cccc33", "ffff00", "ffcc33", "ff9900",
                                   "ff6600", "cc6633", "996633", "663300", "000000", "999999", "cccccc", "ffffff", "424153"]
    function flip(list, i) {
        const l = list.slice(); l[i] = !l[i]
        return l.indexOf(true) < 0 ? list : l      // one of them stays on
    }
    function bits(l) { return l.map(function(b) { return b ? "1" : "0" }).join("") }
    function search(p) {
        if (srch.running) { again = true; return }
        page = Math.max(1, p); error = ""; asked = field.text
        const o = ["purity=" + bits(pur), "categories=" + bits(cats)]
        if (ratio !== "") o.push("ratios=" + ratio)
        if (hue !== "") o.push("colors=" + hue)
        if (sorting !== "") o.push("sorting=" + sorting)
        srch.command = ["bash", "-c", "\"$HOME/.local/bin/rice-walls\" wh-search \"$@\"", "_", field.text, String(page)].concat(o)
        srch.running = true
    }
    // a filter changed while it was still looking: it looks again when that is done
    property bool again: false
    onCatsChanged: search(1)
    onPurChanged: search(1)
    onRatioChanged: search(1)
    onHueChanged: search(1)
    // how they are ordered ("": Relevance with a search, Toplist without, like the site)
    property string sorting: ""
    property bool sortOpen: false
    readonly property var sorts: [{ k: "relevance", n: "Relevance" }, { k: "random", n: "Random" }, { k: "date_added", n: "Date Added" },
                                  { k: "views", n: "Views" }, { k: "favorites", n: "Favorites" }, { k: "toplist", n: "Toplist" }, { k: "hot", n: "Hot" }]
    // Relevance needs a search (without one Wallhaven gives empty pages): the toplist then
    readonly property string sortNow: sorting !== "" && (sorting !== "relevance" || asked.trim() !== "") ? sorting
                                      : (asked.trim() !== "" ? "relevance" : "toplist")
    onSortingChanged: search(1)
    // your API key (NSFW, and your own Wallhaven settings): typed here, kept by rice-walls wh-key (read from stdin,
    // so it is never on a command line)
    property bool keyOpen: false
    property string keyMsg: ""
    Process {
        id: keyP
        property string input: ""
        property bool clip: false
        command: ["bash", "-c", "\"$HOME/.local/bin/rice-walls\" wh-key" + (clip ? " clipboard" : "")]
        stdinEnabled: true
        onStarted: { write(input + "\n"); stdinEnabled = false }
        stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") wh.keyMsg = text.trim().replace(/^rice-walls: /, "") }
        onExited: function(code) {
            if (code !== 0) return
            wh.keyMsg = ""; wh.keyOpen = false; keyField.text = ""
            wh.search(1)                         // looks again with it (and knows whether it has one)
        }
    }
    function saveKey(k) { if (keyP.running) return; keyMsg = ""; keyP.clip = false; keyP.input = k; keyP.stdinEnabled = true; keyP.running = true }
    // straight from the clipboard (a paste into the field could come in cut short)
    function pasteKey() { if (keyP.running) return; keyMsg = ""; keyP.clip = true; keyP.input = ""; keyP.stdinEnabled = true; keyP.running = true }
    Process {
        id: srch
        stdout: StdioCollector { onStreamFinished: {
            let j = null
            try { j = JSON.parse(text) } catch (e) { }
            if (wh.again) { wh.again = false; Qt.callLater(function() { wh.search(1) }); return }
            if (!j || j.error) { wh.error = j && j.error ? j.error : "no answer"; wh.items = []; return }
            wh.items = j.items || []; wh.last = j.last || 1; wh.hasKey = j.key === true
            grid.contentY = 0
        } }
    }
    Timer { id: typeT; interval: 600; onTriggered: if (field.text !== wh.asked) wh.search(1) }
    function get(it) {
        if (getP.running) return
        fetching = it.url
        Sfx.play("click")
        getP.command = ["bash", "-c", "\"$HOME/.local/bin/rice-walls\" wh-get \"$1\"", "_", it.url]
        getP.running = true
    }
    Process { id: getP; onExited: function(code) { if (code === 0) wh.done = wh.fetching; wh.fetching = "" } }

    // ---------- the window ----------
    visible: open || p > 0.01
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "rice-launcher"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    MouseArea { anchors.fill: parent; onClicked: wh.open = false }
    NiriBlur { win: wh; items: [card]; radius: Look.sq ? 0 : card.radius; on: wh.p > 0.15; visual: true; tick: wh.p }

    // in on the emphasized-decelerate curve, out quicker (the launcher's)
    property real p: 0
    NumberAnimation { id: pA; target: wh; property: "p"; easing.type: Easing.BezierSpline }
    onVisibleChanged: if (!visible) p = 0
    Connections {
        target: wh
        function onOpenChanged() {
            pA.stop(); pA.from = wh.p; pA.to = wh.open ? 1 : 0
            pA.duration = wh.open ? 560 : 230
            pA.easing.bezierCurve = wh.open ? [0.05, 0.7, 0.1, 1, 1, 1] : [0.3, 0, 0.8, 0.15, 1, 1]
            pA.start()
        }
    }
    readonly property real cp: Math.max(0, Math.min(1, (p - 0.28) / 0.72))

    readonly property int cols: 4
    readonly property real cellW: 236
    readonly property real cellH: 150
    readonly property real headH: 168               // the search bar and the two rows of filters
    readonly property real fullH: Math.min(wh.height - wh.barTop - 24, headH + 3.2 * (cellH + 10) + 56)
    Shadow { anchors.fill: card; radius: card.radius; opacity: card.opacity; scale: card.scale; transformOrigin: Item.Top
        on: wh.bc.shadow !== false && Look.shadows && Look.shadowBar }
    Rectangle {
        id: card
        Frame { }
        width: wh.cols * (wh.cellW + 10) + 26
        height: 72 + (wh.fullH - 72) * wh.p
        x: (wh.width - width) / 2
        y: wh.barTop - (1 - wh.p) * 14
        radius: Look.sq ? 0 : 34
        clip: true
        color: Look.sq || wh.barGoo ? pal.surface : Qt.rgba(0.05, 0.05, 0.05, Look.flat ? 1 : wh.barAlpha)
        border.width: wh.barGoo ? 0 : 1; border.color: Qt.rgba(1, 1, 1, 0.09)
        opacity: Math.min(1, wh.p * 3.5)
        scale: 0.95 + 0.05 * wh.p
        transformOrigin: Item.Top
        MouseArea { anchors.fill: parent; onClicked: wh.closeLists() }
        Keys.onEscapePressed: wh.open = false

        // the search bar, the pages and close
        Row {
            id: head
            x: 14; y: 14; spacing: 8
            Rectangle {
                width: card.width - 28 - 8 * 5 - 44 * 3 - pageT.width - sortC.width; height: 48
                radius: Look.sq ? 0 : 24; color: pal.card
                border.width: field.activeFocus ? 2 : 0; border.color: pal.primary
                MIcon { x: 16; anchors.verticalCenter: parent.verticalCenter; size: 20; name: "search"; glyph: ""; color: pal.dim }
                TextInput {
                    id: field
                    x: 46; width: parent.width - 60; anchors.verticalCenter: parent.verticalCenter
                    color: pal.fg; font.family: Fonts.main; font.pixelSize: 15; clip: true
                    selectionColor: pal.primary; selectedTextColor: pal.inkPrimary
                    onTextChanged: typeT.restart()
                    onAccepted: { typeT.stop(); wh.search(1) }
                    Text { visible: field.text === ""; text: Tr.t("Search Wallhaven (empty: the month's best)"); color: pal.dim; font: field.font }
                    Keys.onEscapePressed: { if (field.text !== "") field.text = ""; else wh.open = false }
                    Keys.onPressed: function(e) {
                        if (e.key === Qt.Key_PageDown) { if (wh.page < wh.last) wh.search(wh.page + 1); e.accepted = true }
                        else if (e.key === Qt.Key_PageUp) { if (wh.page > 1) wh.search(wh.page - 1); e.accepted = true }
                        else if (e.key === Qt.Key_Down) { grid.flick(0, -900); e.accepted = true }
                        else if (e.key === Qt.Key_Up) { grid.flick(0, 900); e.accepted = true }
                    }
                }
            }
            WhChip { id: sortC; pal: wh.ink; height: 44; anchors.verticalCenter: parent.verticalCenter; icon: wh.sortOpen ? "arrow_drop_up" : "arrow_drop_down"
                text: Tr.t(wh.sorts.filter(function(x) { return x.k === wh.sortNow })[0].n); on: wh.sortOpen; onHit: { const o = !wh.sortOpen; wh.closeLists(); wh.sortOpen = o } }
            Btn { icon: "chevron_left"; on: wh.page > 1; onHit: wh.search(wh.page - 1) }
            Text { id: pageT; anchors.verticalCenter: parent.verticalCenter; width: 72; horizontalAlignment: Text.AlignHCenter
                text: wh.page + " / " + wh.last; color: pal.fg; font.family: Fonts.main; font.pixelSize: 14; font.weight: Font.DemiBold }
            Btn { icon: "chevron_right"; on: wh.page < wh.last; onHit: wh.search(wh.page + 1) }
            Btn { icon: "close"; on: true; onHit: wh.open = false }
        }

        // the filters: kinds, purity and the size; then one color
        Row {
            id: filt
            x: 14; y: 72; spacing: 6
            opacity: wh.cp
            Repeater {
                model: ["General", "Anime", "People"]
                WhChip { pal: wh.ink; required property string modelData; required property int index
                    text: Tr.t(modelData); on: wh.cats[index]; onHit: wh.cats = wh.flip(wh.cats, index) }
            }
            Item { width: 10; height: 1 }
            Repeater {
                model: ["SFW", "Sketchy", "NSFW"]
                WhChip { pal: wh.ink; required property string modelData; required property int index
                    text: modelData; icon: index === 2 && !wh.hasKey ? "lock" : ""     // NSFW: the key first (the gear)
                    on: wh.pur[index]; usable: index !== 2 || wh.hasKey
                    onHit: wh.pur = wh.flip(wh.pur, index) }
            }
            Item { width: 10; height: 1 }
            WhChip { id: ratioC; pal: wh.ink
                icon: wh.ratioOpen ? "arrow_drop_up" : "aspect_ratio"; on: wh.ratio !== "" || wh.ratioOpen
                text: Tr.t(wh.ratios.filter(function(x) { return x.k === wh.ratio })[0].n)
                onHit: { const o = !wh.ratioOpen; wh.closeLists(); wh.ratioOpen = o }
            }
            Item { width: 10; height: 1 }
            // the gear: your API key
            WhChip { id: keyC; pal: wh.ink; icon: "settings"; radius: Look.sq ? 0 : 10; on: wh.keyOpen
                text: wh.hasKey ? Tr.t("API key") + "  ✓" : Tr.t("API key")
                onHit: { const o = !wh.keyOpen; wh.closeLists(); wh.keyOpen = o; if (o) keyField.forceActiveFocus() } }
        }
        Row {
            x: 14; y: 120; spacing: 4
            opacity: wh.cp
            Repeater {
                model: wh.colors
                Rectangle {
                    required property string modelData
                    readonly property bool on: wh.hue === modelData
                    width: 28; height: 28; radius: Look.sq ? 0 : (on ? 8 : 14)
                    color: "#" + modelData
                    border.width: on ? 3 : 1; border.color: on ? pal.fg : pal.line
                    scale: dm.pressed ? 0.88 : (dm.containsMouse || on ? 1.12 : 1)
                    Behavior on scale { NumberAnimation { duration: 140 } }
                    Behavior on radius { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                    MouseArea { id: dm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: wh.hue = parent.on ? "" : parent.modelData }
                }
            }
        }

        GridView {
            id: grid
            x: 13; y: wh.headH; width: card.width - 26; height: wh.fullH - wh.headH - 52
            opacity: wh.cp
            clip: true
            cellWidth: wh.cellW + 10; cellHeight: wh.cellH + 10
            boundsBehavior: Flickable.StopAtBounds
            model: wh.items
            delegate: Item {
                id: tile
                required property var modelData
                required property int index
                readonly property bool busy: wh.fetching === modelData.url
                readonly property bool set: wh.done === modelData.url
                width: wh.cellW + 10; height: wh.cellH + 10
                Rectangle {
                    id: pic
                    x: 5; y: 5; width: wh.cellW; height: wh.cellH
                    radius: Look.sq ? 0 : 18
                    color: pal.card
                    clip: true
                    scale: tm.pressed ? 0.96 : (tm.containsMouse ? 1.03 : 1)
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Image {
                        anchors.fill: parent
                        source: tile.modelData.thumb
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true; cache: true
                        sourceSize.width: wh.cellW * 2; sourceSize.height: wh.cellH * 2
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                    }
                    // the size on the picture while the pointer is on it
                    Rectangle {
                        visible: tm.containsMouse || tile.busy || tile.set
                        anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 8
                        width: lab.implicitWidth + 18; height: 26; radius: 13; color: Qt.rgba(0, 0, 0, 0.6)
                        Text { id: lab; anchors.centerIn: parent; color: "white"; font.family: Fonts.main; font.pixelSize: 11; font.weight: Font.DemiBold
                            text: tile.busy ? Tr.t("Downloading …") : (tile.set ? Tr.t("Set") : tile.modelData.res + "  ·  " + (tile.modelData.size / 1048576).toFixed(1) + " MB") }
                    }
                    Rectangle { anchors.fill: parent; radius: parent.radius; color: "transparent"; border.width: 3; border.color: pal.primary; visible: tile.set || tile.busy }
                    MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: wh.get(tile.modelData) }
                }
            }
        }
        // the API key: drops from the gear
        Rectangle {
            id: keyL
            z: 20
            visible: wh.keyOpen
            width: 380; height: keyCol.implicitHeight + 32
            x: Math.min(card.width - width - 14, filt.x + keyC.x + keyC.width - width); y: filt.y + 46
            radius: Look.sq ? 0 : 20
            color: Qt.rgba(pal.surface.r, pal.surface.g, pal.surface.b, 1)     // solid: the grid must not show through
            border.width: 1; border.color: pal.line
            MouseArea { anchors.fill: parent }
            Column {
                id: keyCol
                x: 16; y: 16; width: parent.width - 32; spacing: 10
                Text { text: Tr.t("Wallhaven API key"); color: pal.fg; font.family: Fonts.main; font.pixelSize: 15; font.weight: Font.DemiBold }
                Text { width: parent.width; wrapMode: Text.WordWrap; color: pal.dim; font.family: Fonts.main; font.pixelSize: 12
                    text: wh.hasKey ? Tr.t("A key is saved: NSFW is open, and your Wallhaven settings count.")
                                    : Tr.t("For NSFW. On wallhaven.cc: Settings > Account > API Key. It stays on this computer.") }
                Rectangle {
                    width: parent.width; height: 44; radius: Look.sq ? 0 : 12; color: pal.card
                    border.width: keyField.activeFocus ? 2 : 0; border.color: pal.primary
                    TextInput {
                        id: keyField
                        x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter
                        echoMode: TextInput.Password
                        color: pal.fg; font.family: Fonts.main; font.pixelSize: 14; clip: true
                        selectionColor: pal.primary; selectedTextColor: pal.inkPrimary
                        Text { visible: keyField.text === ""; text: wh.hasKey ? Tr.t("A new key") : Tr.t("Paste your key"); color: pal.dim; font: keyField.font }
                        onAccepted: if (text.trim() !== "") wh.saveKey(text.trim())
                        Keys.onEscapePressed: { wh.keyOpen = false; field.forceActiveFocus() }
                    }
                }
                Text { visible: wh.keyMsg !== ""; width: parent.width; wrapMode: Text.WordWrap; text: wh.keyMsg; color: "#ff8a80"; font.family: Fonts.main; font.pixelSize: 12 }
                Row {
                    anchors.right: parent.right; spacing: 8
                    WhChip { pal: wh.ink; visible: wh.hasKey; icon: "delete"; text: Tr.t("Remove"); onHit: wh.saveKey("") }
                    WhChip { pal: wh.ink; icon: "content_paste"; text: Tr.t("Paste"); usable: !keyP.running; onHit: wh.pasteKey() }
                    WhChip { pal: wh.ink; on: true; text: Tr.t("Save"); usable: keyField.text.trim() !== "" && !keyP.running; onHit: wh.saveKey(keyField.text.trim()) }
                }
            }
        }
        // the order, and the shape: lists that drop from their chips
        WhList {
            visible: wh.sortOpen
            pal: wh.ink; model: wh.sorts; current: wh.sortNow
            off: function(k) { return k === "relevance" && wh.asked.trim() === "" ? "needs a search" : "" }
            x: head.x + sortC.x + sortC.width - width; y: head.y + 52
            onPicked: function(k) { wh.sorting = k; wh.sortOpen = false }
        }
        WhList {
            visible: wh.ratioOpen
            pal: wh.ink; model: wh.ratios; current: wh.ratio; width: 210
            x: Math.min(card.width - width - 14, filt.x + ratioC.x); y: filt.y + 44
            onPicked: function(k) { wh.ratio = k; wh.ratioOpen = false }
        }
        Text {
            anchors.centerIn: grid
            visible: wh.items.length === 0 && wh.cp > 0.5
            text: srch.running ? Tr.t("Looking …") : (wh.error !== "" ? Tr.t("Wallhaven did not answer: ") + wh.error : Tr.t("Nothing on Wallhaven for that"))
            color: pal.dim; font.family: Fonts.main; font.pixelSize: 14
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter; y: wh.fullH - 40
            opacity: wh.cp
            text: Tr.t("Click a picture: it is downloaded to your wallpapers and set  ·  PageUp / PageDown: pages  ·  Esc closes")
            color: pal.dim; font.family: Fonts.main; font.pixelSize: 11
        }
    }

    component Btn: Item {
        id: b
        property string icon: ""
        property bool on: true
        signal hit()
        width: 44; height: 44
        anchors.verticalCenter: parent.verticalCenter
        opacity: on ? 1 : 0.35
        Rectangle { anchors.fill: parent; radius: Look.sq ? 0 : (bm.pressed ? 14 : 22); color: bm.containsMouse && b.on ? pal.cardHi : pal.card
            Behavior on radius { NumberAnimation { duration: 200 } } }
        MIcon { anchors.centerIn: parent; size: 22; name: b.icon; glyph: ""; color: pal.fg }
        MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; enabled: b.on; cursorShape: Qt.PointingHandCursor; onClicked: b.hit() }
    }
}
