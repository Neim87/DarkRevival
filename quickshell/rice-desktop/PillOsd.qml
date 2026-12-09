import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQml
import QtQuick

// Two small pills near the top of the screen, under the bar,, in the shell's style, over everything (the Overlay layer: full screen
// windows too):
//  - the keyboard layout: for a moment whenever it changes ("RU  Russian"),
//  - Caps Lock and Num Lock: the same pill, with On or Off (the keyboard's LEDs in sysfs, looked at every 120 ms),
//  - the mini player: the song and previous / pause / next, when a play, pause, next or previous key is pressed
//    (rice-media writes ~/.cache/rice/media-pill). The buttons work with the mouse while it is out; it stays while
//    the pointer is on it.
// The layout comes from niri's event stream (KeyboardLayoutSwitched), so every way of switching shows it.
PanelWindow {
    screen: Mon.screen
    id: osd
    // the bar's look (Dynamic bar: Material 3 tonal surface, a light blur behind it, its transparency, no outline,
    // chips in the container color, the bar's shadow), so the pills are cut from the same cloth
    property var nc: ({})
    function v(k, d) { return nc[k] !== undefined ? nc[k] : d }
    FileView {
        path: Quickshell.env("HOME") + "/.config/rice/bar.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { osd.nc = JSON.parse(text()) } catch (e) { } }
    }
    NPal { id: pal; theme: "shell"; alpha: Math.min(1, osd.v("opacity", 0.72) + 0.04) }

    property string kind: "layout"           // layout | lock | media
    property bool shown: false
    property real t: 0
    // in with a small overshoot (it pops up), out quickly
    Behavior on t { NumberAnimation { duration: osd.shown ? 340 : 200; easing.type: osd.shown ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.5 } }
    onShownChanged: t = shown ? 1 : 0
    readonly property real et: Math.max(0, Math.min(1, t))

    // ---- the layout ----
    property var names: []
    property int idx: 0
    property bool primed: false              // the first state of the stream is not a change
    readonly property string name: idx >= 0 && idx < names.length ? names[idx] : ""
    readonly property var codes: ({ "english": "EN", "russian": "RU", "ukrainian": "UA", "german": "DE", "french": "FR",
                                    "spanish": "ES", "polish": "PL", "italian": "IT", "japanese": "JP", "korean": "KR", "chinese": "ZH",
                                    "turkish": "TR", "czech": "CS", "portuguese": "PT", "arabic": "AR", "hebrew": "HE" })
    function code(n) { const w = n.split(/[ (]/)[0].toLowerCase(); return codes[w] || n.substring(0, 2).toUpperCase() }
    readonly property string full: name.replace(/ \(.*\)$/, "")
    Process {
        id: stream
        running: true
        command: ["niri", "msg", "-j", "event-stream"]
        stdout: SplitParser {
            onRead: function(line) {
                if (line.indexOf("Keyboard") < 0) return
                let j
                try { j = JSON.parse(line) } catch (e) { return }
                if (j.KeyboardLayoutsChanged) {
                    const k = j.KeyboardLayoutsChanged.keyboard_layouts
                    osd.names = k.names || []
                    osd.idx = k.current_idx || 0
                    osd.primed = true
                } else if (j.KeyboardLayoutSwitched) {
                    osd.idx = j.KeyboardLayoutSwitched.idx
                    if (osd.primed) osd.pop("layout")
                }
            }
        }
        onRunningChanged: if (!running) again.start()
    }
    Timer { id: again; interval: 3000; onTriggered: stream.running = true }

    // ---- Caps Lock and Num Lock ----
    property var ledPaths: []
    property var ledVals: ({})
    property bool ledReady: false
    property string lockWhich: "caps"
    function ledAny(n) { for (const p in ledVals) if (p.indexOf("::" + n + "/") >= 0 && ledVals[p]) return true; return false }
    readonly property bool caps: ledAny("capslock")
    readonly property bool num: ledAny("numlock")
    readonly property bool lockOn: lockWhich === "caps" ? caps : num
    onCapsChanged: if (ledReady) { lockWhich = "caps"; pop("lock") }
    onNumChanged: if (ledReady) { lockWhich = "num"; pop("lock") }
    Process {
        running: true
        command: ["sh", "-c", "ls /sys/class/leds/*::capslock/brightness /sys/class/leds/*::numlock/brightness 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: { osd.ledPaths = text.trim().split("\n").filter(function(p) { return p !== "" }); ready.start() } }
    }
    // what is already on at start is not a change
    Timer { id: ready; interval: 700; onTriggered: osd.ledReady = true }
    Instantiator {
        id: leds
        model: osd.ledPaths
        delegate: FileView {
            path: modelData
            printErrors: false
            onLoaded: {
                const on = text().trim() === "1"
                if (osd.ledVals[path] !== on) { const o = Object.assign({}, osd.ledVals); o[path] = on; osd.ledVals = o }
            }
        }
    }
    Timer {
        interval: 120; repeat: true; running: osd.ledPaths.length > 0
        onTriggered: { for (let i = 0; i < leds.count; i++) leds.objectAt(i).reload() }
    }

    // ---- the music ----
    Trigger { name: "media-pill"; onFired: function(l) { osd.pop("media") } }

    function pop(k) {
        // a layout change while the player is out does not take its place (it would pull the buttons away)
        if (k !== "media" && shown && kind === "media") return
        kind = k
        shown = true
        hideT.interval = k === "media" ? 3200 : 1400
        hideT.restart()
    }
    Timer { id: hideT; interval: 1400; onTriggered: { if (media.hovered) hideT.restart(); else osd.shown = false } }

    visible: shown || t > 0.01
    NiriBlur { win: osd; items: [pill]; radius: Look.sq ? 0 : (pill.radius); on: osd.t > 0.4; visual: true; tick: osd.t }
    color: "transparent"
    anchors { top: true }
    margins { top: 62 }
    implicitWidth: 460
    implicitHeight: 72
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "rice-pill"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // clicks go through, except on the player while it is out
    mask: Region { x: pill.x; y: pill.y; width: osd.kind === "media" && osd.shown ? pill.width : 0; height: osd.kind === "media" && osd.shown ? pill.height : 0 }

    // the bar's soft shadow under its pills: two dark layers, a little lower than the pill
    Repeater {
        model: Look.shadows && Look.shadowBar && osd.v("shadow", true) !== false ? [[1, 0.18], [3, 0.08]] : []
        delegate: Rectangle {
            // modelData: how far it reaches past the pill, and how dark
            x: pill.x - modelData[0]; y: pill.y + 3 - modelData[0]
            width: pill.width + 2 * modelData[0]; height: pill.height + 2 * modelData[0]
            radius: Look.sq ? 0 : height / 2
            color: Qt.rgba(0, 0, 0, modelData[1])
            opacity: pill.opacity; scale: pill.scale
        }
    }
    Rectangle {
        id: pill
        Frame { }
        readonly property bool isMedia: osd.kind === "media"
        width: isMedia ? 400 : (osd.kind === "lock" ? lk.implicitWidth : lay.implicitWidth) + 28
        height: 56
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 8
        Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        radius: Look.sq ? 0 : 26
        color: pal.surface
        readonly property color tile: pal.container
        readonly property color tileHi: Qt.lighter(pal.container, 1.25)
        opacity: osd.et
        scale: 0.78 + 0.22 * osd.t
        transform: Translate { y: -(1 - osd.et) * 26 }
        clip: true

        // ---- layout: the code on a tile like the dock's, then the name ----
        Row {
            id: lay
            visible: osd.kind === "layout"
            anchors.centerIn: parent
            spacing: 10
            Rectangle {
                width: 40; height: 40; radius: Look.sq ? 0 : 14; color: pal.primary
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    id: codeT
                    anchors.centerIn: parent
                    text: osd.code(osd.name); color: pal.inkPrimary
                    font.family: Fonts.main; font.pixelSize: 16; font.weight: Font.Bold
                    // a little bounce each time it changes
                    onTextChanged: bounce.restart()
                    SequentialAnimation { id: bounce
                        NumberAnimation { target: codeT; property: "scale"; to: 0.7; duration: 0 }
                        NumberAnimation { target: codeT; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: 8
                text: osd.full; color: pal.fg
                font.family: Fonts.main; font.pixelSize: 13; font.weight: Font.DemiBold
            }
        }

        // ---- Caps Lock / Num Lock: the same pill; the tile is in the key color while it is on ----
        Row {
            id: lk
            visible: osd.kind === "lock"
            anchors.centerIn: parent
            spacing: 10
            Rectangle {
                id: lkTile
                width: 40; height: 40; radius: Look.sq ? 0 : 14
                anchors.verticalCenter: parent.verticalCenter
                color: osd.lockOn ? pal.primary : pill.tile
                Behavior on color { ColorAnimation { duration: 200 } }
                MIcon {
                    id: lkIcon
                    anchors.centerIn: parent; size: 22
                    color: osd.lockOn ? pal.inkPrimary : pal.inkContainer
                    name: osd.lockWhich === "caps" ? "keyboard_capslock" : "dialpad"
                    glyph: String.fromCodePoint(osd.lockWhich === "caps" ? 0xF0632 : 0xF061D)
                    onNameChanged: lkBounce.restart()
                    Connections { target: osd; function onLockOnChanged() { lkBounce.restart() } }
                    SequentialAnimation { id: lkBounce
                        NumberAnimation { target: lkIcon; property: "scale"; to: 0.7; duration: 0 }
                        NumberAnimation { target: lkIcon; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: osd.lockWhich === "caps" ? Tr.t("Caps Lock") : Tr.t("Num Lock"); color: pal.fg
                font.family: Fonts.main; font.pixelSize: 13; font.weight: Font.DemiBold
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: 8
                text: osd.lockOn ? Tr.t("On") : Tr.t("Off"); color: pal.dim
                font.family: Fonts.main; font.pixelSize: 13; font.weight: Font.Medium
            }
        }

        // ---- the player: cover, song, and previous / pause / next as the dock's round buttons ----
        Item {
            id: media
            visible: pill.isMedia
            anchors.fill: parent
            readonly property bool hovered: mm.containsMouse || prevM.containsMouse || playM.containsMouse || nextM.containsMouse
            MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true }
            Component.onCompleted: Player.hold()
            RoundImage {
                x: 9; width: 38; height: 38; anchors.verticalCenter: parent.verticalCenter
                cornerRadius: 12; source: Player.art; visible: Player.art !== ""
            }
            Rectangle {
                x: 9; width: 38; height: 38; radius: Look.sq ? 0 : 12; anchors.verticalCenter: parent.verticalCenter
                visible: Player.art === ""; color: pill.tile
                MIcon { anchors.centerIn: parent; size: 18; name: "music_note"; glyph: String.fromCodePoint(0xF0387); color: pal.inkContainer }
            }
            Column {
                x: 57; width: parent.width - 57 - 138; anchors.verticalCenter: parent.verticalCenter
                Text { width: parent.width; elide: Text.ElideRight; text: Player.title; color: pal.fg
                    font.family: Fonts.main; font.pixelSize: 12; font.bold: true }
                Text { width: parent.width; elide: Text.ElideRight; visible: Player.artist !== ""; text: Player.artist; color: pal.dim
                    font.family: Fonts.main; font.pixelSize: 10 }
            }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 11; anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Rectangle { width: 34; height: 34; radius: Look.sq ? 0 : (prevM.pressed ? 11 : 17); color: prevM.containsMouse ? pill.tileHi : pill.tile
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on radius { NumberAnimation { duration: 160 } }
                    MIcon { anchors.centerIn: parent; size: 16; name: "skip_previous"; glyph: String.fromCodePoint(0xF04AE); color: pal.inkContainer }
                    MouseArea { id: prevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { Player.prev(); hideT.restart() } }
                }
                // pause / play in the middle, in the key color
                Rectangle { width: 40; height: 34; radius: Look.sq ? 0 : (playM.pressed ? 11 : 17); color: pal.primary
                    Behavior on radius { NumberAnimation { duration: 160 } }
                    MIcon { anchors.centerIn: parent; size: 18; color: pal.inkPrimary
                        name: Player.playing ? "pause" : "play_arrow"; glyph: String.fromCodePoint(Player.playing ? 0xF03E4 : 0xF040A) }
                    MouseArea { id: playM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { Player.toggle(); hideT.restart() } }
                }
                Rectangle { width: 34; height: 34; radius: Look.sq ? 0 : (nextM.pressed ? 11 : 17); color: nextM.containsMouse ? pill.tileHi : pill.tile
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on radius { NumberAnimation { duration: 160 } }
                    MIcon { anchors.centerIn: parent; size: 16; name: "skip_next"; glyph: String.fromCodePoint(0xF04AD); color: pal.inkContainer }
                    MouseArea { id: nextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { Player.next(); hideT.restart() } }
                }
            }
        }
    }
}
