import QtQuick

// A list that drops from a chip of the Wallhaven panel (the order, the shape of the picture). `model`: [{ k, n }]
// ({ sep: true } a line, { head: "..." } a small heading); `off(k)` says why one cannot be picked ("" when it can).
Rectangle {
    id: l
    property var pal: null
    property var model: []
    property string current: ""
    property var off: function(k) { return "" }
    signal picked(string k)
    z: 20
    width: 250; height: col.implicitHeight + 12
    radius: Look.sq ? 0 : 18
    color: pal ? Qt.rgba(pal.surface.r, pal.surface.g, pal.surface.b, 1) : "black"     // solid: the grid must not show through
    border.width: 1; border.color: pal ? pal.line : "transparent"
    MouseArea { anchors.fill: parent }
    Column {
        id: col
        x: 6; y: 6; width: parent.width - 12
        Repeater {
            model: l.model
            Item {
                id: row
                required property var modelData
                readonly property bool sep: modelData.sep === true
                readonly property bool head: modelData.head !== undefined
                readonly property bool on: !sep && !head && l.current === modelData.k
                readonly property string why: sep || head ? "" : l.off(modelData.k)
                width: col.width; height: sep ? 9 : (head ? 26 : 32)
                Rectangle { visible: row.sep; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: l.pal.line }
                Text { visible: row.head; x: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 4; text: row.head ? Tr.t(row.modelData.head) : ""
                    color: l.pal.dim; font.family: Fonts.main; font.pixelSize: 11; font.weight: Font.DemiBold }
                Rectangle {
                    visible: !row.sep && !row.head
                    anchors.fill: parent; radius: Look.sq ? 0 : 12
                    opacity: row.why === "" ? 1 : 0.45
                    color: row.on ? l.pal.primary : (rm.containsMouse ? l.pal.cardHi : "transparent")
                    Text { x: 14; anchors.verticalCenter: parent.verticalCenter
                        text: row.sep || row.head ? "" : Tr.t(row.modelData.n) + (row.why === "" ? "" : "  ·  " + Tr.t(row.why))
                        color: row.on ? l.pal.inkPrimary : l.pal.fg; font.family: Fonts.main; font.pixelSize: 13; font.weight: Font.DemiBold }
                    MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; enabled: row.why === ""; cursorShape: Qt.PointingHandCursor
                        onClicked: l.picked(row.modelData.k) }
                }
            }
        }
    }
}
