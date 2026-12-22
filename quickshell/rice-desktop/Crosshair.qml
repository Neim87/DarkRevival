import Quickshell
import Quickshell.Wayland
import QtQuick

// A tiny ring in the middle of the screen, over games too (Overlay layer), clicks go through it.
// Game bar (SUPER + G) button, or on with gaming mode (Settings > Gaming); rice-effects writes the state.
PanelWindow {
    id: cw
    screen: Mon.screen
    property bool on: false
    Trigger { name: "crosshair"; every: 3000; onContent: function(t) { cw.on = t.trim() === "on" } }
    visible: on
    // no anchors: the compositor puts it in the middle; even size, so its center is the screen's center
    implicitWidth: 10; implicitHeight: 10
    color: "transparent"
    mask: Region { }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "rice-crosshair"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // a dark edge around the white ring: it stays visible on bright and dark scenes alike
    Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.7)
        Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: "transparent"; border.width: 1.5; border.color: "white" } }
}
