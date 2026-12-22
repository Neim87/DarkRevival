import QtQuick
import QtQuick.Effects

// The Vinyl player's record (VinylPanel.qml): the cover pressed over the whole disc, faint grooves and a vinyl
// centre, turning while the song plays, a ring of spectrum bars round it (CavaFeed) and a halo that swells with
// the bass.
Item {
    id: vr
    property string art: ""
    property bool spinning: false
    property var levels: []          // 0..1, the low notes first
    property real bass: 0
    property color acc: "white"
    property color fg: "white"
    property color dim: "grey"
    property color dark: "black"

    readonly property int bars: 60
    readonly property real ring: 16          // the longest a bar reaches past the disc
    readonly property real disc: Math.min(width, height) - ring * 2
    function lv(i) { const n = levels.length; return n ? (levels[Math.min(n - 1, Math.floor(i * n / (bars / 2)))] || 0) : 0 }

    // the halo of your color behind the record
    Rectangle {
        anchors.centerIn: parent
        width: vr.disc; height: width; radius: width / 2
        color: vr.acc
        layer.enabled: vr.visible
        layer.effect: MultiEffect {
            shadowEnabled: true; shadowColor: vr.acc; shadowBlur: 1; blurMax: 48
            shadowScale: 1.04 + 0.16 * vr.bass
            shadowOpacity: 0.25 + 0.75 * vr.bass
        }
    }

    // the spectrum, mirrored left and right: the bass at the top and the bottom of the record
    Repeater {
        model: vr.bars
        delegate: Item {
            readonly property real level: vr.lv(index < vr.bars / 2 ? index : vr.bars - 1 - index)
            anchors.fill: parent
            rotation: index * 360 / vr.bars
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 3; radius: 1.5
                height: 3 + (vr.ring - 3) * parent.level
                y: vr.height / 2 - vr.disc / 2 - height - 1
                color: vr.acc
                opacity: 0.35 + 0.65 * parent.level
                Behavior on height { NumberAnimation { duration: 90 } }
            }
        }
    }

    Item {
        id: rec
        anchors.centerIn: parent
        width: vr.disc; height: vr.disc
        RotationAnimator on rotation {
            from: rec.rotation; to: rec.rotation + 360
            duration: 9000; loops: Animation.Infinite
            running: vr.spinning && vr.visible
        }
        Image {
            id: cover
            anchors.fill: parent
            source: vr.art
            visible: false
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(width * 2, height * 2)
        }
        Rectangle { id: discMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            visible: cover.status === Image.Ready
            source: cover
            maskEnabled: true; maskSource: discMask
        }
        Rectangle {
            anchors.fill: parent
            visible: cover.status !== Image.Ready
            radius: width / 2
            color: Qt.lighter(vr.dark, 1.8)
            MIcon { anchors.centerIn: parent; name: "music_note"; glyph: String.fromCodePoint(0xF075A); size: parent.width * 0.26; color: vr.dim }
        }
        // grooves over the cover, so it still reads as a record
        Repeater {
            model: 7
            delegate: Rectangle {
                anchors.centerIn: parent
                width: rec.width * (0.92 - index * 0.08); height: width; radius: width / 2
                color: "transparent"
                border.width: 1; border.color: index % 2 === 0 ? vr.fg : vr.dark
                opacity: 0.08 + 0.04 * vr.bass
            }
        }
        // the label: dark with a rim of your color, and the spindle
        Rectangle {
            anchors.centerIn: parent
            width: rec.width * 0.28; height: width; radius: width / 2
            color: vr.dark
            border.width: 1.5; border.color: Qt.rgba(vr.acc.r, vr.acc.g, vr.acc.b, 0.5 + 0.5 * vr.bass)
            scale: 1 + 0.04 * vr.bass
            Rectangle { anchors.centerIn: parent; width: parent.width * 0.6; height: width; radius: width / 2
                color: "transparent"; border.width: 1; border.color: Qt.rgba(vr.fg.r, vr.fg.g, vr.fg.b, 0.12) }
            Rectangle { anchors.centerIn: parent; width: parent.width * 0.18; height: width; radius: width / 2; color: vr.fg; opacity: 0.6 }
        }
    }
}
