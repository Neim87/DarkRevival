import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// The Vinyl player (Super + Shift + Q, rice-vinyl): a card under the bar, in the top-left corner. The cover turns as
// a record in a ring of the music (CavaFeed), the seek line uncovers a wave of it, and under the player you pick
// the words of the song (Lyrics, a click on a line goes there) or the equalizer (rice-eq). It is
// the same frosted glass as the island's info card (DynIsland.qml) and opens at its pace; the parts come in one
// after another. A click outside or Esc closes it,
// Space plays or pauses. Made only when asked for (LazyPanel "vinyl-open").
PanelWindow {
    id: vp
    screen: Mon.screen
    property bool open: false
    property string tab: "lyrics"

    // the glass of the island's card: the shell's surface, as see-through as the bar (Bar.qml: gp)
    NPal { id: pal; theme: "shell"; alpha: Math.min(1, (vp.bc.opacity !== undefined ? vp.bc.opacity : 0.72) + 0.04) }
    readonly property color fg: pal.fg
    readonly property color dim: pal.dim
    readonly property color line: Qt.rgba(1, 1, 1, 0.09)
    readonly property color plate: pal.card
    readonly property color plateHi: pal.cardHi
    // your theme color, soft (as the control center has it), and the dark ink that sits on it
    readonly property color acc: pal.primary
    readonly property color ink: pal.inkPrimary

    // ---------- opening ----------
    Trigger {
        name: "vinyl-open"; fresh: true
        onFired: function(o) {
            const w = o.split(" ")[1] || "toggle"
            if (w === "close") { vp.open = false; return }
            if (w === "lyrics" || w === "equalizer") { vp.tab = w; vp.show(); return }
            if (vp.open) vp.open = false; else vp.show()
        }
    }
    function show() { open = true }
    // the bar's settings: where it is and how see-through. Read before the first frame, so the card does not jump
    property var bc: ({})
    FileView {
        path: Quickshell.env("HOME") + "/.config/rice/bar.json"
        blockLoading: true; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { vp.bc = JSON.parse(text()) } catch (e) { } }
    }
    // under a bar at the top, beside one on the left
    readonly property real barSpace: (bc.enabled === false ? 34 : (bc.height ? bc.height : 38)) + (bc.style === "flat" ? 0 : 16) + 8
    readonly property real gap: 16

    // 0 hidden .. 1 out: the parts come in one after another (st), and leave together, faster
    property real intro: open ? 1 : 0
    // the island card's own pace (DynIsland.qml): slow and soft on the way in, quicker on the way out
    Behavior on intro { id: tB; NumberAnimation { duration: tB.targetValue > 0.5 ? (Look.lite ? 340 : 620) : 280
        easing.type: tB.targetValue > 0.5 ? Easing.OutBack : Easing.InOutCubic; easing.overshoot: Look.lite ? 0 : 0.9 } }
    function st(a, span) { return Math.max(0, Math.min(1, (intro - a) / span)) }

    visible: open || intro > 0.01
    NiriBlur { win: vp; items: [card]; radius: Look.sq ? 0 : card.radius; on: vp.intro > 0.15; visual: true; tick: vp.intro }
    color: "transparent"
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "rice-vinyl"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; enabled: vp.open; onPressed: vp.open = false }

    // ---------- the music ----------
    Instantiator { model: vp.open ? 1 : 0; delegate: QtObject { Component.onCompleted: Player.hold(); Component.onDestruction: Player.release() } }
    LyricsUser { active: vp.open && vp.tab === "lyrics" }
    CavaUser { active: vp.open && Player.playing }
    readonly property var levels: { const b = CavaFeed.bands, o = []; for (let i = 0; i < b.length; i++) o.push(Math.min(1, b[i] / 100)); return o }
    // the bass, from cava's lowest bands, fast up and slow down, so the glows pulse on the beat
    property real bass: 0
    FrameAnimation {
        running: vp.visible && Player.playing
        onRunningChanged: if (!running) vp.bass = 0
        onTriggered: {
            const b = CavaFeed.bands
            let s = 0
            for (let i = 0; i < 6; i++) s += (b[i] || 0)
            const target = Math.sqrt(Math.min(1, s / 6 / 100))
            vp.bass += (target - vp.bass) * Math.min(1, frameTime * (target > vp.bass ? 20 : 5))
        }
    }
    readonly property string from: Player.p ? String(Player.p.identity || "") : ""
    readonly property bool canSeek: !!Player.p && Player.p.canSeek && Player.length > 0

    component Key: Rectangle {
        id: k
        property string name: ""
        property int glyph: 0
        property bool big: false
        signal clicked()
        width: big ? 44 : 32; height: width; radius: Look.sq ? 0 : 10
        color: km.containsMouse ? vp.plateHi : vp.plate
        opacity: enabled ? 1 : 0.4
        MIcon { anchors.centerIn: parent; name: k.name; glyph: String.fromCodePoint(k.glyph); size: k.big ? 26 : 18
            color: k.big ? (km.containsMouse ? vp.acc : vp.fg) : (km.containsMouse ? vp.fg : vp.dim)
            Behavior on color { ColorAnimation { duration: 200 } } }
        MouseArea { id: km; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: k.clicked() }
    }

    Shadow { anchors.fill: card; radius: Look.sq ? 0 : card.radius; opacity: card.opacity; scale: card.scale; on: Look.shadows && Look.shadowPanels }
    Rectangle {
        id: card
        x: vp.bc.position === "left" ? vp.barSpace : vp.gap
        y: (vp.bc.position || "top") === "top" ? vp.barSpace : vp.gap
        width: 560
        height: body.implicitHeight + 36
        radius: Look.sq ? 0 : 30
        color: pal.surface
        clip: true
        opacity: vp.intro < 0.02 ? 0 : Math.min(1, vp.intro * 4)
        scale: 0.9 + 0.1 * vp.intro
        transformOrigin: Item.TopLeft
        focus: vp.open
        Keys.onEscapePressed: vp.open = false
        Keys.onSpacePressed: Player.toggle()
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        ColumnLayout {
            id: body
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 18
                VinylRecord {
                    id: rec
                    readonly property real s: vp.st(0.1, 0.45)
                    opacity: s
                    transform: [Rotation { origin.x: rec.width / 2; origin.y: rec.height / 2; angle: -40 * (1 - rec.s) },
                                Translate { x: -36 * (1 - rec.s) }]
                    Layout.preferredWidth: 224; Layout.preferredHeight: 224
                    art: Player.art; spinning: Player.playing; levels: vp.levels; bass: vp.bass
                    acc: vp.acc; fg: vp.fg; dim: vp.dim; dark: pal.inkPrimary
                }
                ColumnLayout {
                    id: info
                    readonly property real s: vp.st(0.2, 0.45)
                    opacity: s
                    transform: Translate { y: 10 * (1 - info.s) }
                    Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter
                    spacing: 6
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: Player.title; color: vp.fg
                        font.family: Fonts.main; font.pixelSize: 18; font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; visible: Player.artist !== ""; text: Player.artist
                        color: vp.dim; font.family: Fonts.main; font.pixelSize: 14 }
                    Rectangle {
                        visible: vp.from !== ""
                        implicitWidth: via.implicitWidth + 20; implicitHeight: via.implicitHeight + 8
                        radius: Look.sq ? 0 : 8; color: vp.plate
                        Text { id: via; anchors.centerIn: parent; text: vp.from; color: vp.fg; font.family: Fonts.main; font.pixelSize: 11 }
                    }
                    VinylSeek {
                        Layout.fillWidth: true; Layout.topMargin: 4
                        frac: Player.frac; canSeek: vp.canSeek; playing: Player.playing; levels: vp.levels
                        acc: vp.acc; ink: vp.ink; track: Qt.rgba(1, 1, 1, 0.15)
                        onSeek: function(f) { Player.seekTo(f) }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: Player.clock(Player.pos); color: vp.dim; font.family: Fonts.main; font.pixelSize: 11 }
                        Item { Layout.fillWidth: true }
                        Text { text: Player.length > 0 ? Player.clock(Player.length) : ""; color: vp.dim; font.family: Fonts.main; font.pixelSize: 11 }
                    }
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 18
                        Key { anchors.verticalCenter: parent.verticalCenter; name: "skip_previous"; glyph: 0xF04AE
                            enabled: !!Player.p && Player.p.canGoPrevious; onClicked: Player.prev() }
                        Key { big: true; name: Player.playing ? "pause" : "play_arrow"; glyph: Player.playing ? 0xF03E4 : 0xF040A
                            enabled: Player.has; onClicked: Player.toggle() }
                        Key { anchors.verticalCenter: parent.verticalCenter; name: "skip_next"; glyph: 0xF04AD
                            enabled: !!Player.p && Player.p.canGoNext; onClicked: Player.next() }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: vp.line }

            // Equalizer | Lyrics: a block of your color slides under the one that is picked
            Rectangle {
                id: tabs
                readonly property var ids: ["equalizer", "lyrics"]
                readonly property int pad: 3
                readonly property real seg: (width - pad * 2) / 2
                opacity: vp.st(0.35, 0.4)
                implicitWidth: 92 * 2 + pad * 2; implicitHeight: 30
                radius: Look.sq ? 0 : 10
                color: vp.plate; border.width: 1; border.color: vp.line
                Rectangle {
                    x: tabs.pad + tabs.ids.indexOf(vp.tab) * tabs.seg; y: tabs.pad
                    width: tabs.seg; height: tabs.height - tabs.pad * 2
                    radius: Math.max(0, tabs.radius - tabs.pad / 2); color: vp.acc
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                }
                Row {
                    anchors { fill: parent; margins: tabs.pad }
                    Repeater {
                        model: tabs.ids
                        delegate: MouseArea {
                            required property string modelData
                            readonly property bool chosen: vp.tab === modelData
                            width: tabs.seg; height: parent.height
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: vp.tab = modelData
                            Text { anchors.centerIn: parent; text: Tr.t(modelData === "lyrics" ? "Lyrics" : "Equalizer")
                                color: parent.chosen ? vp.ink : (parent.containsMouse ? vp.fg : vp.dim)
                                font.family: Fonts.main; font.pixelSize: 12; font.weight: parent.chosen ? Font.DemiBold : Font.Normal
                                Behavior on color { ColorAnimation { duration: 200 } } }
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 290

                // the words: the line being sung large and in your color, the ones round it fading out
                Item {
                    anchors.fill: parent
                    visible: vp.tab === "lyrics"
                    opacity: vp.st(0.4, 0.45)
                    readonly property bool has: Lyrics.lines.length > 0
                    Text {
                        anchors.centerIn: parent; width: parent.width - 32
                        visible: !parent.has && Lyrics.plain === ""
                        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                        color: vp.dim; font.family: Fonts.main; font.pixelSize: 14
                        text: !Player.has ? Tr.t("Play something to see its lyrics") : Lyrics.loading ? Tr.t("Looking for the lyrics...")
                            : Lyrics.lyOff ? Tr.t("Lyrics are off: Settings > Language & region") : Tr.t("No lyrics for this song")
                    }
                    // words without times: they scroll by hand
                    Flickable {
                        anchors.fill: parent; clip: true
                        visible: !parent.has && Lyrics.plain !== ""
                        contentHeight: words.implicitHeight; boundsBehavior: Flickable.StopAtBounds
                        Text { id: words; width: parent.width; wrapMode: Text.WordWrap; text: Lyrics.plain
                            color: vp.fg; font.family: Fonts.main; font.pixelSize: 14; lineHeight: 1.25 }
                    }
                    ListView {
                        id: lyr
                        anchors.fill: parent
                        visible: parent.has
                        clip: true; interactive: false; spacing: 6
                        model: parent.has ? Lyrics.lines : []
                        preferredHighlightBegin: height / 2 - 18; preferredHighlightEnd: height / 2 + 18
                        highlightRangeMode: ListView.ApplyRange
                        highlightMoveDuration: 400
                        // set by hand: a list goes back to its first line when new words arrive, and a binding stays quiet then
                        function follow() { currentIndex = Math.max(0, Lyrics.cur) }
                        onCountChanged: Qt.callLater(follow)
                        Connections { target: Lyrics; function onCurChanged() { lyr.follow() } }
                        delegate: Text {
                            id: ln
                            required property var modelData
                            required property int index
                            readonly property bool now: index === Lyrics.cur
                            width: ListView.view.width
                            wrapMode: Text.WordWrap
                            text: String(modelData[1] || "") || "♪"
                            color: now ? vp.acc : vp.fg
                            font.family: Fonts.main; font.pixelSize: now ? 18 : 14; font.weight: now ? Font.Bold : Font.Medium
                            opacity: now || lm.containsMouse ? 1 : Math.max(0.4, 0.8 - Math.abs(index - Lyrics.cur) * 0.15)
                            Behavior on opacity { NumberAnimation { duration: 400 } }
                            MouseArea { id: lm; anchors.fill: parent; enabled: vp.canSeek; hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor; onClicked: Player.seekTo(ln.modelData[0] / Player.length) }
                        }
                    }
                }

                VinylEq {
                    anchors.fill: parent
                    visible: vp.tab === "equalizer"
                    shown: vp.open && vp.tab === "equalizer"
                    opacity: vp.st(0.4, 0.45)
                    intro: vp.intro; bass: vp.bass
                    fg: vp.fg; dim: vp.dim; acc: vp.acc; ink: vp.ink; plate: vp.plate; plateHi: vp.plateHi
                    sq: Look.sq
                }
            }
        }
        Frame { }
    }
}
