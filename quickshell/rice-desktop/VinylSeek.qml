import QtQuick
import QtQuick.Shapes

// The Vinyl player's seek line (VinylPanel.qml): a thick track, and over the played part a soft wave of the music
// (CavaFeed) that the knob uncovers, the low notes first. Drag or click to go there.
Item {
    id: sk
    property real frac: 0            // where the song is, 0..1
    property bool canSeek: false
    property bool playing: false
    property var levels: []          // 0..1, the low notes first
    property color acc: "white"
    property color ink: "black"
    property color track: Qt.rgba(1, 1, 1, 0.15)
    signal seek(real f)

    readonly property int samples: 64
    readonly property int bands: 8
    readonly property real stroke: 8
    readonly property real knob: 16
    readonly property real amp: 18
    readonly property real pad: knob / 2
    readonly property real cy: height - knob / 2 - 2
    property real drag: -1
    readonly property real f: drag >= 0 ? drag : frac
    readonly property real px: pad + f * (width - pad * 2)
    implicitHeight: 38

    // each band eases toward cava (fast up, slow down), so the wave flows instead of jumping between frames
    property real phase: 0
    property var bl: []
    FrameAnimation {
        running: sk.visible && sk.playing
        onTriggered: {
            sk.phase = (sk.phase + frameTime * 2.4) % (Math.PI * 200)
            const n = sk.levels.length, next = []
            for (let i = 0; i < sk.bands; i++) {
                const cur = sk.bl[i] || 0
                const target = n ? Math.sqrt(sk.levels[Math.min(n - 1, Math.floor(i * n / sk.bands))] || 0) : 0
                next.push(cur + (target - cur) * Math.min(1, frameTime * (target > cur ? 18 : 6)))
            }
            sk.bl = next
        }
    }
    // the level at t (0..1), blended between neighbouring bands with a cosine: one smooth curve, no steps
    function at(t) {
        const n = bl.length
        if (n === 0) return 0
        const x = t * (n - 1), i = Math.floor(x), w = (1 - Math.cos((x - i) * Math.PI)) / 2
        return (bl[i] || 0) * (1 - w) + (bl[Math.min(n - 1, i + 1)] || 0) * w
    }
    function wave() {
        const o = [], x0 = pad, span = Math.max(1, width - pad * 2), x1 = Math.max(x0 + 1, px)
        const live = playing ? 1 : 0.3, steps = Math.max(2, Math.ceil(samples * (x1 - x0) / span))
        o.push(Qt.point(x0, cy))
        for (let i = 0; i <= steps; i++) {
            const x = x0 + (x1 - x0) * i / steps, t = (x - x0) / span
            const s = Math.sin(t * 7 + phase) * 0.5 + 0.5
            const taper = Math.min(1, t * 25, (x1 - x) / 14)
            o.push(Qt.point(x, cy - amp * taper * live * (0.25 * s + 0.75 * at(t))))
        }
        o.push(Qt.point(x1, cy))
        return o
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: sk.track; strokeWidth: sk.stroke; capStyle: ShapePath.RoundCap; fillColor: "transparent"
            startX: sk.pad; startY: sk.cy
            PathLine { x: sk.width - sk.pad; y: sk.cy }
        }
        ShapePath {
            strokeColor: "transparent"; fillColor: sk.acc
            PathPolyline { path: sk.wave() }
        }
        ShapePath {
            strokeColor: sk.acc; strokeWidth: sk.stroke; capStyle: ShapePath.RoundCap; fillColor: "transparent"
            startX: sk.pad; startY: sk.cy
            PathLine { x: Math.max(sk.pad + 0.1, sk.px); y: sk.cy }
        }
    }
    Rectangle {
        x: sk.px - width / 2; y: sk.cy - height / 2
        width: sk.knob; height: width; radius: width / 2
        color: sk.acc; border.width: 3; border.color: sk.ink
    }
    MouseArea {
        anchors.fill: parent
        enabled: sk.canSeek
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        preventStealing: true
        function fx(x) { return Math.max(0, Math.min(1, (x - sk.pad) / Math.max(1, sk.width - sk.pad * 2))) }
        onPressed: function(m) { sk.drag = fx(m.x) }
        onPositionChanged: function(m) { if (pressed) sk.drag = fx(m.x) }
        onReleased: function(m) { sk.seek(fx(m.x)); sk.drag = -1 }
        onCanceled: sk.drag = -1
    }
}
