import QtQuick

// a filter chip of the Wallhaven panel (WallhavenPanel.qml): filled with a check while it is on
Rectangle {
    id: c
    property var pal: null
    property string text: ""
    property string icon: ""
    property bool on: false
    property bool usable: true
    signal hit()
    width: cr.implicitWidth + 26; height: 38
    radius: Look.sq ? 0 : (on ? 19 : 10)
    color: on ? pal.primary : (cm.containsMouse && usable ? pal.cardHi : pal.card)
    opacity: usable ? 1 : 0.45
    Behavior on radius { NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.6 } }
    Behavior on color { ColorAnimation { duration: 160 } }
    Row {
        id: cr; anchors.centerIn: parent; spacing: 6
        MIcon { visible: c.on || c.icon !== ""; anchors.verticalCenter: parent.verticalCenter; size: 16; name: c.icon !== "" ? c.icon : "check"; glyph: ""
            color: c.on ? c.pal.inkPrimary : c.pal.fg }
        Text { anchors.verticalCenter: parent.verticalCenter; text: c.text; color: c.on ? c.pal.inkPrimary : c.pal.fg
            font.family: Fonts.main; font.pixelSize: 13; font.weight: Font.DemiBold }
    }
    MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; enabled: c.usable; cursorShape: Qt.PointingHandCursor; onClicked: c.hit() }
}
