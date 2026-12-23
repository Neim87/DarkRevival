import Quickshell
import Quickshell.Io
import QtQuick

// Settings > System > Keybinds: every bind of ~/.config/niri/binds.kdl, in its sections and with its comments
// (rice-keymap). Type to find one. The pencil gives a bind other keys, or takes it out; at the end: a bind of your own.
Item {
    id: page
    property var ctl
    property string q: ""
    property var groups: []        // [{name, sym, keys: [{keys, bind, what, action}]}]
    property var editing: null     // the row being changed
    function keysFor(action) {
        for (const g of groups) for (const k of g.keys) if (k.action.indexOf(action) >= 0) return k.keys
        return ""
    }
    Process {
        id: kmProc
        command: ["bash", "-c", "\"$HOME/.local/bin/rice-keymap\" list 2>/dev/null"]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { page.groups = JSON.parse(text).groups } catch (e) { } } }
    }
    Process {
        id: kmSet
        stderr: StdioCollector { onStreamFinished: { if (text.trim() !== "" && page.ctl) page.ctl.status = text.trim().split("\n")[0]; kmProc.running = true } }
    }
    onVisibleChanged: if (visible) kmProc.running = true
    function kmRun(args) { kmSet.command = ["bash", "-c", "\"$HOME/.local/bin/rice-keymap\" \"$@\"", "_"].concat(args); kmSet.running = true }

    function match(k) {
        if (q === "") return true
        const s = q.toLowerCase()
        return k.keys.toLowerCase().indexOf(s) >= 0 || k.what.toLowerCase().indexOf(s) >= 0
    }

    // one key, drawn as a key cap
    component Cap: Rectangle {
        property string label: ""
        readonly property bool plus: label === "+"
        width: plus ? lt.implicitWidth : Math.max(30, lt.implicitWidth + 18)
        height: 30
        radius: M3.sq ? 0 : (9 * M3.shapeK)
        color: plus ? "transparent" : M3.surfaceHighest
        border.width: plus ? 0 : 1
        border.color: M3.outlineVariant
        // the edge under a key
        Rectangle { visible: !parent.plus; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.leftMargin: 4; anchors.rightMargin: 4; height: 2; radius: M3.sq ? 0 : (1); color: M3.alpha(M3.ink, 0.12) }
        T { id: lt; anchors.centerIn: parent; text: parent.label; font.pixelSize: 12; font.weight: parent.plus ? Font.Normal : Font.DemiBold
            color: parent.plus ? M3.inkDim : M3.ink }
    }
    // "Super + Shift + 1" -> caps
    component Caps: Row {
        property string keys: ""
        spacing: 5
        Repeater {
            model: parent.keys.split(" + ").reduce((a, k, i) => i ? a.concat(["+", k]) : [k], [])
            Cap { label: modelData; anchors.verticalCenter: parent ? parent.verticalCenter : undefined }
        }
    }

    PageScroll {
        anchors.fill: parent

        // ---------- the keys you use most ----------
        Rectangle {
            width: parent.width
            height: 196
            radius: M3.sq ? 0 : (M3.rXL)
            color: M3.primaryContainer
            clip: true
            Blob { width: 240; height: 240; x: parent.width - 170; y: -60; kind: "flower"; color: M3.alpha(M3.inkPrimaryC, 0.06) }
            T { x: 24; y: 20; text: I18n.t("KEYS TO KNOW"); font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.2
                color: M3.alpha(M3.inkPrimaryC, 0.75) }
            T { x: 24; y: 40; kind: "title"; text: I18n.t("Super is the key with the Windows logo"); font.pixelSize: 22; font.weight: Font.Medium
                color: M3.inkPrimaryC; width: parent.width - 48; elide: Text.ElideRight }
            Row {
                x: 24; y: 92
                spacing: 12
                Repeater {
                    model: [[page.keysFor("rice-term"), "Terminal", "terminal"],
                            [page.keysFor("rice-launch"), "Apps", "apps"],
                            [page.keysFor("rice-settings"), "Settings", "settings"],
                            [page.keysFor("rice-walls\" \"pick"), "Wallpaper", "wallpaper"]]
                    delegate: Rectangle {
                        width: (page.width - 48 - 2 * 24 - 36) / 4
                        height: 82
                        radius: M3.sq ? 0 : (M3.rL)
                        color: M3.alpha(M3.surface, 0.55)
                        Row {
                            x: 14; y: 12; spacing: 8
                            Icon { name: modelData[2]; glyph: ""; size: 18; color: M3.inkPrimaryC; anchors.verticalCenter: parent.verticalCenter }
                            T { text: modelData[1]; font.pixelSize: 13; font.weight: Font.DemiBold; color: M3.inkPrimaryC; anchors.verticalCenter: parent.verticalCenter }
                        }
                        Caps { x: 14; y: 44; keys: modelData[0] }
                    }
                }
            }
        }

        // ---------- find a key ----------
        Item {
            width: parent.width
            height: 48
            Field {
                id: find
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                placeholder: I18n.t("Find a key: screenshot, close, workspace ...")
                onTextChanged: page.q = text.trim()
            }
        }

        // ---------- every key, in groups ----------
        Repeater {
            model: page.groups
            delegate: Column {
                id: grp
                required property var modelData
                readonly property var shown: modelData.keys.filter(k => page.match(k))
                visible: shown.length > 0
                width: parent ? parent.width : 400
                spacing: 6
                topPadding: 8
                Row {
                    spacing: 10
                    Rectangle {
                        width: 32; height: 32; radius: M3.sq ? 0 : (16); color: M3.secondaryContainer
                        Icon { anchors.centerIn: parent; name: grp.modelData.sym; glyph: ""; size: 18; color: M3.inkSecondaryC }
                    }
                    T { text: grp.modelData.name; font.pixelSize: 16; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                }
                Rectangle {
                    width: parent.width
                    height: list.implicitHeight
                    radius: M3.sq ? 0 : (M3.rL)
                    color: M3.surfaceC
                    clip: true
                    Column {
                        id: list
                        width: parent.width
                        Repeater {
                            model: grp.shown
                            delegate: Rectangle {
                                // found by the search in the sidebar
                                property string label: modelData.what
                                property string desc: modelData.keys
                                width: list.width
                                height: 52
                                color: rh.hovered ? M3.surfaceHigh : "transparent"
                                HoverHandler { id: rh }
                                readonly property bool editable: modelData.bind !== ""
                                T { x: 18; anchors.verticalCenter: parent.verticalCenter; width: parent.width - caps.width - 52 - (pen.visible ? 44 : 0)
                                    text: modelData.what; font.pixelSize: 14; elide: Text.ElideRight }
                                Caps { id: caps; keys: modelData.keys; anchors.right: pen.visible ? pen.left : parent.right; anchors.rightMargin: pen.visible ? 8 : 14
                                    anchors.verticalCenter: parent.verticalCenter }
                                // change the keys
                                Rectangle {
                                    id: pen
                                    visible: parent.editable
                                    width: 34; height: 34; radius: M3.sq ? 0 : (17)
                                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                    color: penH.hovered ? M3.secondaryContainer : (rh.hovered ? M3.surfaceHighest : "transparent")
                                    HoverHandler { id: penH; cursorShape: Qt.PointingHandCursor }
                                    Icon { anchors.centerIn: parent; name: "edit"; glyph: "\uf044"; size: 16; color: penH.hovered ? M3.inkSecondaryC : M3.inkDim }
                                    TapHandler { onTapped: page.editing = modelData }
                                }
                                Rectangle { visible: index > 0; width: parent.width - 36; x: 18; height: 1; color: M3.outlineVariant; opacity: 0.6 }
                            }
                        }
                    }
                }
            }
        }

        T {
            visible: page.q !== "" && page.groups.every(g => g.keys.filter(k => page.match(k)).length === 0)
            width: parent.width; wrapMode: Text.WordWrap; topPadding: 12
            text: I18n.t("No key for \"") + page.q + "\""
            color: M3.inkDim
        }

        // ---------- your own ----------
        T { text: I18n.t("Your own keybinds"); font.pixelSize: 16; font.weight: Font.DemiBold; topPadding: 12 }
        T { width: parent.width; wrapMode: Text.WordWrap; kind: "dim"
            text: I18n.t("Run any command with a key combination. niri takes changes at once.") + " ~/.config/niri/binds.kdl" }
        Row {
            width: parent.width
            spacing: 8
            Field { id: keysField; width: 170; placeholder: I18n.t("SUPER + X") }
            Field { id: cmdField; width: parent.width - 170 - addPill.width - 16; placeholder: I18n.t("Command, e.g. kitty  (or pick one below)").split("  ")[0]
                onAccepted: addPill.clicked() }
            Pill {
                id: addPill
                label: I18n.t("Add")
                onClicked: {
                    const k = keysField.text.trim(), c = cmdField.text.trim()
                    if (k === "" || c === "") { page.ctl.status = I18n.t("Type keys and a command"); return }
                    page.kmRun(["add", k, c])
                    keysField.text = ""; cmdField.text = ""
                }
            }
        }
    }

    // ---------- change the keys of one bind ----------
    Rectangle {
        anchors.fill: parent
        visible: page.editing !== null
        color: M3.alpha("#000000", 0.45)
        MouseArea { anchors.fill: parent; onClicked: page.editing = null }
        onVisibleChanged: if (visible) {
            const cur = page.editing.bind.split("+")
            ed.key = cur[cur.length - 1]
            ed.mods = { Super: cur.indexOf("Mod") >= 0, Ctrl: cur.indexOf("Ctrl") >= 0, Alt: cur.indexOf("Alt") >= 0, Shift: cur.indexOf("Shift") >= 0 }
            cap.forceActiveFocus()
        }
        Rectangle {
            id: ed
            property string key: ""
            property var mods: ({})
            readonly property string human: ["Super", "Ctrl", "Alt", "Shift"].filter(m => mods[m]).concat(key ? [key] : []).join(" + ")
            readonly property string niri: ["Mod", "Ctrl", "Alt", "Shift"].filter((m, i) => mods[["Super", "Ctrl", "Alt", "Shift"][i]]).concat(key ? [key] : []).join("+")
            function norm(h) { const p = h.toLowerCase().split("+"), k = p.pop(); return p.sort().concat([k]).join("+") }
            readonly property bool plain: !mods.Super && !mods.Ctrl && !mods.Alt && !/^(F\d+|Print|XF86.*)$/.test(key)
            readonly property var clash: {
                if (!key || !page.editing || norm(niri) === norm(page.editing.bind)) return null
                for (const g of page.groups) for (const k of g.keys) if (k.bind && norm(k.bind) === norm(niri)) return k.what
                return null
            }
            width: Math.min(560, parent.width - 48)
            height: col.implicitHeight + 48
            anchors.centerIn: parent
            radius: M3.sq ? 0 : (M3.rXL)
            color: M3.surfaceHigh
            MouseArea { anchors.fill: parent }
            Column {
                id: col
                x: 24; y: 24
                width: parent.width - 48
                spacing: 16
                T { text: I18n.t("Change the keys"); kind: "title"; font.pixelSize: 22 }
                T { text: page.editing ? page.editing.what : ""; color: M3.inkDim; width: parent.width; wrapMode: Text.WordWrap }
                // the keys to hold
                Row {
                    spacing: 8
                    Repeater {
                        model: ["Super", "Ctrl", "Alt", "Shift"]
                        Rectangle {
                            readonly property bool on: !!ed.mods[modelData]
                            width: ml.implicitWidth + (on ? 40 : 28); height: 36; radius: M3.sq ? 0 : (on ? 18 : 10)
                            color: on ? M3.primary : M3.surfaceHighest
                            Behavior on color { ColorAnimation { duration: 140 } }
                            Row { anchors.centerIn: parent; spacing: 6
                                Icon { visible: parent.parent.on; name: "check"; glyph: "\uf00c"; size: 14; color: M3.inkPrimary; anchors.verticalCenter: parent.verticalCenter }
                                T { id: ml; text: modelData; font.pixelSize: 13; font.weight: Font.Medium; color: parent.parent.on ? M3.inkPrimary : M3.ink; anchors.verticalCenter: parent.verticalCenter } }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { const n = Object.assign({}, ed.mods); n[modelData] = !n[modelData]; ed.mods = n; cap.forceActiveFocus() } }
                        }
                    }
                }
                // press the key
                Rectangle {
                    id: cap
                    width: parent.width; height: 64; radius: M3.sq ? 0 : (M3.rL)
                    color: activeFocus ? M3.alpha(M3.primary, 0.10) : M3.surfaceC
                    border.width: activeFocus ? 2 : 1; border.color: activeFocus ? M3.primary : M3.outlineVariant
                    focus: true
                    T { visible: !ed.key; anchors.centerIn: parent; text: I18n.t("Press a key (a letter, a number, F1 ... F12, Print ...)"); color: M3.inkDim; font.pixelSize: 13 }
                    Caps { visible: !!ed.key; anchors.centerIn: parent; keys: ed.human }
                    MouseArea { anchors.fill: parent; onClicked: cap.forceActiveFocus() }
                    Keys.onPressed: e => {
                        const named = { [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return", [Qt.Key_Space]: "Space", [Qt.Key_Tab]: "Tab",
                            [Qt.Key_Print]: "Print", [Qt.Key_Backspace]: "BackSpace", [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert",
                            [Qt.Key_Home]: "Home", [Qt.Key_End]: "End", [Qt.Key_PageUp]: "Page_Up", [Qt.Key_PageDown]: "Page_Down",
                            [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right", [Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down",
                            [Qt.Key_Minus]: "Minus", [Qt.Key_Equal]: "Equal", [Qt.Key_Comma]: "Comma", [Qt.Key_Period]: "Period",
                            [Qt.Key_Slash]: "Slash", [Qt.Key_Semicolon]: "Semicolon", [Qt.Key_BracketLeft]: "BracketLeft",
                            [Qt.Key_BracketRight]: "BracketRight", [Qt.Key_Backslash]: "Backslash", [Qt.Key_QuoteLeft]: "Grave",
                            [Qt.Key_Apostrophe]: "Apostrophe" }
                        let k = ""
                        if (e.key === Qt.Key_Escape) { page.editing = null; e.accepted = true; return }
                        if (e.key >= Qt.Key_A && e.key <= Qt.Key_Z) k = String.fromCharCode(e.key)
                        else if (e.key >= Qt.Key_0 && e.key <= Qt.Key_9) k = String.fromCharCode(e.key)
                        else if (e.key >= Qt.Key_F1 && e.key <= Qt.Key_F24) k = "F" + (e.key - Qt.Key_F1 + 1)
                        else if (named[e.key]) k = named[e.key]
                        if (!k) return
                        const m = e.modifiers
                        if (m & (Qt.ControlModifier | Qt.AltModifier | Qt.ShiftModifier | Qt.MetaModifier))
                            ed.mods = { Super: !!(m & Qt.MetaModifier), Ctrl: !!(m & Qt.ControlModifier), Alt: !!(m & Qt.AltModifier), Shift: !!(m & Qt.ShiftModifier) }
                        ed.key = k
                        e.accepted = true
                    }
                }
                // V7.0 (issue #46): Super + a key never reaches this window: the window manager runs its action first
                // (Super + T stacked windows instead of being typed here). The keys to hold are switched above
                T {
                    width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 12; color: M3.inkDim
                    text: I18n.t("Tip: Super + a key is caught by the window manager before it gets here. Turn Super (or Ctrl, Alt, Shift) on above, then press only the key, like T or Return.")
                }
                T {
                    width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 12
                    visible: text !== ""
                    color: ed.plain || ed.clash ? M3.error : M3.inkDim
                    text: !ed.key ? "" : (ed.plain ? I18n.t("Add Super, Ctrl or Alt: a key alone would stop working in your apps.")
                         : (ed.clash ? I18n.t("Already used by") + ": " + ed.clash + ". " + I18n.t("Saving takes it over.") : I18n.t("Free to use.")))
                }
                Item {
                    width: parent.width; height: 40
                    Btn { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Remove"); variant: "text"
                        onClicked: { page.kmRun(["remove", page.editing.bind]); page.editing = null } }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Btn { text: I18n.t("Cancel"); variant: "text"; onClicked: page.editing = null }
                        Btn { text: I18n.t("Save"); variant: "filled"; enabled: !!ed.key && !ed.plain; opacity: enabled ? 1 : 0.5
                            onClicked: { page.kmRun(["set", page.editing.bind, ed.niri]); page.editing = null } }
                    }
                }
            }
        }
    }
}
