import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

// The Vinyl player's equalizer (VinylPanel.qml): the shell's own EasyEffects equalizer (rice-eq, the same one as
// Settings > Sound > Equalizer), its ten bands and its presets. Drag, scroll or double-click a band and it becomes
// your own curve ("custom"); a preset sends the knobs across in a wave.
ColumnLayout {
    id: eq
    property bool shown: false
    property real intro: 1
    property real bass: 0
    property color fg: "white"
    property color dim: "grey"
    property color acc: "white"
    property color ink: "black"
    property color plate: Qt.rgba(1, 1, 1, 0.07)
    property color plateHi: Qt.rgba(1, 1, 1, 0.14)
    property color groove: Qt.rgba(1, 1, 1, 0.12)
    property bool sq: false

    property var st: ({ installed: true, current: "off", presets: [], custom: null })
    readonly property bool on: st.current !== "off"
    property string last: "flat"
    readonly property var labels: ["32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    readonly property real range: 12
    function bandsOf(k) {
        if (k === "custom" && st.custom) return st.custom
        for (const p of st.presets || []) if (p.key === k) return p.bands
        return [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    }
    readonly property var gains: bandsOf(st.current)

    Process {
        id: read
        command: ["bash", "-c", "\"$HOME/.local/bin/rice-eq\" state 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: { try { eq.st = JSON.parse(text); if (eq.on) eq.last = eq.st.current } catch (e) { } } }
    }
    onShownChanged: if (shown) read.running = true
    Component.onCompleted: if (shown) read.running = true
    function run(args) { Quickshell.execDetached(["bash", "-c", "\"$HOME/.local/bin/rice-eq\" \"$@\"", "_"].concat(args)) }
    function put(k, custom) {
        const n = Object.assign({}, st); n.current = k; if (custom) n.custom = custom; st = n
        if (k !== "off") last = k
    }
    function use(k) { saveT.stop(); sweepT.restart(); sweep++; put(k); run(k === "off" ? ["off"] : ["use", k]) }
    function setBand(i, g) {
        const c = gains.slice(); c[i] = Math.max(-range, Math.min(range, g))
        put("custom", c); saveT.restart()
    }
    // one write for a whole turn of the wheel; picking a preset (or off) drops a write that still waits
    Timer { id: saveT; interval: 200; onTriggered: eq.run(["set"].concat(eq.st.custom.map(String))) }
    property int sweep: 0
    readonly property bool sweeping: sweepT.running
    Timer { id: sweepT; interval: 1000 }

    spacing: 10

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        MIcon { name: "graphic_eq"; glyph: String.fromCodePoint(0xF1450); size: 20; color: eq.acc }
        Column {
            Layout.fillWidth: true
            Text { text: Tr.t("Equalizer"); color: eq.fg; font.family: Fonts.main; font.pixelSize: 14; font.weight: Font.DemiBold }
            Text { width: parent.width; elide: Text.ElideRight; color: eq.dim; font.family: Fonts.main; font.pixelSize: 11
                text: "EasyEffects · " + (eq.on ? Tr.t(eq.st.current === "custom" ? "Your own" : Tr.cap(eq.st.current)) : Tr.t("Off")) }
        }
        Rectangle {   // on and off
            width: 32; height: 32; radius: eq.sq ? 0 : 16
            color: eq.on ? eq.acc : (pwm.containsMouse ? eq.plateHi : "transparent")
            MIcon { anchors.centerIn: parent; name: "power_settings_new"; glyph: String.fromCodePoint(0xF0425); size: 18; color: eq.on ? eq.ink : eq.fg }
            MouseArea { id: pwm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: eq.use(eq.on ? "off" : eq.last) }
        }
    }

    Text {
        Layout.fillWidth: true; Layout.fillHeight: true
        visible: !eq.st.installed
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap
        color: eq.dim; font.family: Fonts.main; font.pixelSize: 13
        text: Tr.t("The equalizer needs EasyEffects: sudo pacman -S easyeffects")
    }

    RowLayout {
        Layout.fillWidth: true; Layout.fillHeight: true
        visible: eq.st.installed
        spacing: 4
        Repeater {
            model: 10
            delegate: ColumnLayout {
                id: band
                required property int index
                readonly property real gain: Number(eq.gains[index] || 0)
                readonly property real rise: Math.max(0, Math.min(1, (eq.intro - 0.45 - index * 0.03) / 0.22))
                Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.fillHeight: true
                spacing: 4
                Text { Layout.alignment: Qt.AlignHCenter; text: (tr.shown > 0 ? "+" : "") + tr.shown.toFixed(1)
                    color: eq.dim; font.family: Fonts.main; font.pixelSize: 10 }
                Item {
                    id: tr
                    Layout.fillWidth: true; Layout.fillHeight: true
                    property real dragGain: NaN
                    property real anim: band.gain
                    Behavior on anim {
                        enabled: eq.sweeping
                        SequentialAnimation { PauseAnimation { duration: band.index * 35 } NumberAnimation { duration: 450; easing.type: Easing.OutBack } }
                    }
                    readonly property real shown: isNaN(dragGain) ? anim : dragGain
                    readonly property real knob: 24
                    readonly property real travel: height - knob
                    readonly property real ky: (1 - (shown + eq.range) / (eq.range * 2)) * travel
                    readonly property real sy: travel - (travel - ky) * band.rise
                    // a light that runs across the bands when a preset is picked
                    Rectangle {
                        id: flash
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: tr.knob + 6; height: parent.height; radius: eq.sq ? 0 : width / 2
                        color: eq.acc; opacity: 0
                        SequentialAnimation {
                            id: flashA
                            PauseAnimation { duration: band.index * 35 }
                            NumberAnimation { target: flash; property: "opacity"; to: 0.3; duration: 140; easing.type: Easing.OutQuad }
                            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 420; easing.type: Easing.InQuad }
                        }
                        Connections { target: eq; function onSweepChanged() { flashA.restart() } }
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: tr.knob / 2; width: 12; height: tr.travel; radius: eq.sq ? 0 : 6
                        color: eq.groove
                        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: parent.height - tr.sy; radius: parent.radius; color: eq.on ? eq.acc : eq.dim }
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: tr.sy; width: tr.knob; height: width; radius: eq.sq ? 0 : width / 2
                        color: eq.on ? eq.acc : eq.dim; border.width: 4; border.color: eq.ink
                        scale: 1 + 0.18 * eq.bass
                        layer.enabled: eq.shown
                        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: eq.acc; shadowBlur: 1
                            shadowScale: 1.2 + 0.6 * eq.bass; shadowOpacity: 0.2 + 0.8 * eq.bass }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        preventStealing: true
                        function gainAt(y) {
                            const t = 1 - (y - tr.knob / 2) / Math.max(1, tr.travel)
                            return Math.round(Math.max(-eq.range, Math.min(eq.range, t * eq.range * 2 - eq.range)) * 2) / 2
                        }
                        onPressed: function(m) { tr.dragGain = gainAt(m.y) }
                        onPositionChanged: function(m) { if (pressed && !isNaN(tr.dragGain)) tr.dragGain = gainAt(m.y) }
                        // NaN: the double click just put it on 0, and its own release must not undo that
                        onReleased: function(m) { if (!isNaN(tr.dragGain)) eq.setBand(band.index, gainAt(m.y)); tr.dragGain = NaN }
                        onCanceled: tr.dragGain = NaN
                        onDoubleClicked: { tr.dragGain = NaN; eq.setBand(band.index, 0) }
                        onWheel: function(w) { eq.setBand(band.index, band.gain + 0.5 * Look.notches(w)) }
                    }
                }
                Text { Layout.alignment: Qt.AlignHCenter; text: eq.labels[band.index]; color: eq.fg; font.family: Fonts.main; font.pixelSize: 11 }
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        visible: eq.st.installed
        opacity: Math.max(0, Math.min(1, (eq.intro - 0.75) / 0.25))
        columns: 4; rowSpacing: 6; columnSpacing: 6
        Repeater {
            model: eq.st.presets || []
            delegate: Rectangle {
                required property var modelData
                readonly property bool chosen: eq.st.current === modelData.key
                Layout.fillWidth: true; Layout.preferredWidth: 1
                implicitHeight: 30; radius: eq.sq ? 0 : 15
                color: chosen ? eq.acc : (pm.containsMouse ? eq.plateHi : eq.plate)
                Behavior on color { ColorAnimation { duration: 160 } }
                Text { anchors.centerIn: parent; text: Tr.t(Tr.cap(modelData.key)); color: parent.chosen ? eq.ink : eq.fg
                    font.family: Fonts.main; font.pixelSize: 12 }
                MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: eq.use(modelData.key) }
            }
        }
    }
}
