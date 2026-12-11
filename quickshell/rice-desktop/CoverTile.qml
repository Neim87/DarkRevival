import QtQuick

// The cover of a song in the mini player pill (PillOsd.qml): the picture, or a note on a tile when there is none.
Item {
    property string src: ""
    property color tileColor: "#333"
    property color inkColor: "#fff"
    width: 38; height: 38
    RoundImage { anchors.fill: parent; cornerRadius: 12; source: parent.src; visible: parent.src !== "" }
    Rectangle { anchors.fill: parent; radius: Look.sq ? 0 : 12; visible: parent.src === ""; color: parent.tileColor
        MIcon { anchors.centerIn: parent; size: 18; name: "music_note"; glyph: String.fromCodePoint(0xF0387); color: parent.parent.inkColor } }
}
