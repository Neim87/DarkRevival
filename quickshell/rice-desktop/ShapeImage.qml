import QtQuick
import QtQuick.Effects

// A picture (album art ...) cut into one of the soft shapes of Blob.qml: cookie, flower, circle ...
// While there is no picture: the shape with an icon. A cover that did not load (the network, the player was early) is
// asked for again a few times.
Item {
    id: si
    property string source: ""
    property string kind: "cookie"
    property color empty: "#2a2c30"
    property string fallbackIcon: "music_note"
    property string fallbackGlyph: ""
    property color fallbackColor: "#8a8a8f"
    readonly property bool ready: img.status === Image.Ready
    property int tries: 0
    onSourceChanged: { tries = 0; again.stop() }
    Timer { id: again; interval: 1500 * si.tries }
    Image {
        id: img
        anchors.fill: parent
        visible: false
        asynchronous: true; cache: false; mipmap: true
        source: again.running ? "" : si.source
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 512; sourceSize.height: 512
        onStatusChanged: if (status === Image.Error && si.tries < 5) Qt.callLater(function() { if (img.status === Image.Error) { si.tries++; again.restart() } })
    }
    Blob { id: msk; anchors.fill: parent; kind: si.kind; color: "white"; visible: false; layer.enabled: true; layer.smooth: true }
    MultiEffect {
        anchors.fill: parent
        source: img
        maskEnabled: true; maskSource: msk
        maskThresholdMin: 0.5; maskSpreadAtMin: 1.0
        visible: si.ready
    }
    Blob {
        anchors.fill: parent
        kind: si.kind
        color: si.empty
        visible: !si.ready
        MIcon { anchors.centerIn: parent; size: parent.width * 0.3; name: si.fallbackIcon; glyph: si.fallbackGlyph; color: si.fallbackColor }
    }
}
