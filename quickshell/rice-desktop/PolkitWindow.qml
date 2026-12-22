import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import QtQuick

// The password window for administrator rights (polkit), in the shell's own style: the shell is the polkit agent.
// The password is never kept here: it goes straight to polkit (PAM) through Quickshell, as any agent does.
// When the shell cannot register (another agent runs), hyprpolkitagent keeps doing it (rice-polkit-fallback).
Scope {
    id: pk
    PolkitAgent { id: agent }
    // another agent got there first (or this Quickshell cannot be one): hyprpolkitagent does it, so a password
    // can always be asked for
    Timer {
        interval: 4000; running: true
        onTriggered: if (!agent.isRegistered) Quickshell.execDetached(["bash", "-c", "\"$HOME/.local/bin/rice-polkit-fallback\""])
    }
    readonly property var flow: agent.flow
    readonly property bool active: agent.isActive && flow !== null

    // what is asked, in plain words (the action id says it; the message of the app is shown too)
    function what(f) {
        if (!f) return ""
        const a = String(f.actionId || "")
        if (/gvfs|file-operations/.test(a)) return "Files wants to open a folder as administrator"
        if (/packagekit|pacman|pamac|octopi/.test(a)) return "Installing or removing programs"
        if (/udisks/.test(a)) return "Changing disks and drives"
        if (/NetworkManager/.test(a)) return "Changing network settings"
        if (/systemd1|login1/.test(a)) return "Changing system services or power"
        if (/policykit\.exec/.test(a)) return "A program wants to run as administrator"
        return "An app wants administrator rights"
    }

    PanelWindow {
        id: win
        screen: Mon.screen
        property real t: 0
        Behavior on t { id: tB; NumberAnimation { duration: tB.targetValue > 0.5 ? 420 : 180; easing.type: Easing.Linear } }
        readonly property real et: 1 - Math.pow(1 - t, 4)
        visible: t > 0.01 || pk.active
        Connections {
            target: pk
            function onActiveChanged() {
                win.t = pk.active ? 1 : 0
                if (pk.active) { field.text = ""; win.details = false; win.err = ""; win.sent = 0; Qt.callLater(function() { field.forceActiveFocus() }) }
            }
        }
        property bool details: false
        // the shapes the password is drawn with, one after another
        readonly property var shapes: ["cookie4", "clover", "triangle", "heart", "pentagon", "flower", "diamond", "softburst", "gem", "clover8", "arch", "cookie"]
        // after Unlock: the shapes stay (as many as were typed) and ripple until polkit answers
        property int sent: 0
        readonly property bool checking: pk.active && sent > 0 && !!pk.flow && !pk.flow.isResponseRequired
        property string err: ""
        property real shakeX: 0
        SequentialAnimation {
            id: shake
            NumberAnimation { target: win; property: "shakeX"; to: 14; duration: 50 }
            NumberAnimation { target: win; property: "shakeX"; to: -12; duration: 70 }
            NumberAnimation { target: win; property: "shakeX"; to: 8; duration: 60 }
            NumberAnimation { target: win; property: "shakeX"; to: -4; duration: 50 }
            NumberAnimation { target: win; property: "shakeX"; to: 0; duration: 50 }
        }
        Connections {
            target: pk.flow
            ignoreUnknownSignals: true
            function onAuthenticationFailed() { win.err = "Wrong password, try again"; win.sent = 0; field.text = ""; shake.restart(); Sfx.play("click") }
            function onSupplementaryMessageChanged() { if (pk.flow && pk.flow.supplementaryMessage) win.err = pk.flow.supplementaryMessage }
        }
        function submit() {
            if (!pk.flow || !pk.flow.isResponseRequired) return
            win.err = ""
            win.sent = field.length
            pk.flow.submit(field.text)
            field.text = ""
        }
        function cancel() { if (pk.flow) pk.flow.cancelAuthenticationRequest() }

        color: "transparent"
        anchors { top: true; left: true; right: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "rice-polkit"
        WlrLayershell.keyboardFocus: pk.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        NiriBlur { win: win; items: [card]; radius: Look.sq ? 0 : card.radius; on: win.et > 0.15; visual: true; tick: win.et }

        readonly property color fg: "#F6F5F4"
        readonly property color dim: Qt.rgba(0.965, 0.961, 0.957, 0.62)

        // the rest of the screen dims, so the request is the one thing to look at
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.42 * win.et) }
        MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus() }

        Rectangle {
            id: card
            width: 400
            height: col.implicitHeight + 56
            x: (parent.width - width) / 2 + win.shakeX
            y: (parent.height - height) / 2
            radius: Look.sq ? 0 : 28
            color: Qt.rgba(0.05, 0.05, 0.05, Look.flat ? 1 : 0.66)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.09)
            opacity: Math.min(1, win.et * 1.6)
            scale: 0.92 + 0.08 * win.et
            transform: Translate { y: (1 - win.et) * 18 }
            MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus() }
            Keys.onEscapePressed: win.cancel()

            Column {
                id: col
                x: 28; y: 28; width: parent.width - 56
                spacing: 14
                // the lock, in the wallpaper's accent
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 64; height: 64; radius: Look.sq ? 0 : 22
                    color: Qt.rgba(Look.accentHi.r, Look.accentHi.g, Look.accentHi.b, 0.18)
                    MIcon { anchors.centerIn: parent; size: 32; name: "admin_panel_settings"; glyph: String.fromCodePoint(0xF0483); color: Look.accentHi }
                }
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                    text: "Administrator rights"; color: win.fg; font.family: Fonts.main; font.pixelSize: 22; font.weight: 600
                }
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                    text: pk.what(pk.flow); color: win.dim; font.family: Fonts.main; font.pixelSize: 14
                }
                // the password
                Rectangle {
                    width: parent.width; height: 52
                    radius: Look.sq ? 0 : 26
                    color: Qt.rgba(1, 1, 1, 0.07)
                    border.width: field.activeFocus ? 2 : 1
                    border.color: win.err !== "" ? "#ff8a8a" : (field.activeFocus ? Look.accentHi : Qt.rgba(1, 1, 1, 0.12))
                    Behavior on border.color { ColorAnimation { duration: 160 } }
                    MIcon { x: 18; anchors.verticalCenter: parent.verticalCenter; size: 20; name: "key"; glyph: String.fromCodePoint(0xF0306); color: win.dim }
                    TextInput {
                        id: field
                        x: 50; width: parent.width - 66; anchors.verticalCenter: parent.verticalCenter
                        // the typed text itself is never drawn: the shapes below stand for it
                        color: pk.flow && pk.flow.responseVisible ? win.fg : "transparent"
                        cursorDelegate: Item { }
                        font.family: Fonts.main; font.pixelSize: 16
                        echoMode: pk.flow && pk.flow.responseVisible ? TextInput.Normal : TextInput.Password
                        enabled: !!pk.flow && pk.flow.isResponseRequired
                        clip: true
                        selectionColor: Qt.rgba(Look.accentHi.r, Look.accentHi.g, Look.accentHi.b, 0.4)
                        onAccepted: win.submit()
                        Keys.onEscapePressed: win.cancel()
                        onTextChanged: if (text !== "") win.err = ""
                        Text {
                            visible: field.text === "" && !win.checking
                            text: pk.flow && pk.flow.isResponseRequired ? "Your password" : "Checking …"
                            color: win.dim; font: field.font
                        }
                    }
                    // what you typed: a Material 3 shape for every character, each a different one, popping in with a
                    // little turn; while polkit checks they ripple one after another, a wrong password turns them red
                    property real ripple: 0
                    NumberAnimation on ripple { from: 0; to: 1; duration: 1100; loops: Animation.Infinite; running: win.checking }
                    Row {
                        x: 50; anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        visible: !(pk.flow && pk.flow.responseVisible)
                        Repeater {
                            model: Math.min(win.checking ? win.sent : field.length, Math.floor((card.width - 56 - 66) / 27))
                            delegate: Item {
                                id: sh
                                required property int index
                                width: 21; height: 21
                                property real p: 0
                                Component.onCompleted: p = 1
                                Behavior on p { NumberAnimation { duration: 460; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.emph } }
                                readonly property real bob: win.checking ? Math.sin(2 * Math.PI * (parent.parent.ripple - sh.index * 0.09)) : 0
                                Blob {
                                    anchors.centerIn: parent
                                    width: 21; height: 21
                                    kind: win.shapes[sh.index % win.shapes.length]
                                    color: win.err !== "" ? "#ff8a8a" : Look.accentHi
                                    Behavior on color { ColorAnimation { duration: 220 } }
                                    scale: 0.2 + 0.8 * sh.p + (win.checking ? 0.14 * Math.max(0, sh.bob) : 0)
                                    opacity: Math.min(1, sh.p * 1.6) * (win.checking ? 0.6 + 0.4 * Math.max(0, sh.bob) : 1)
                                    rotation: -140 * (1 - sh.p)
                                    transform: Translate { y: (1 - sh.p) * 6 - (win.checking ? 3 * Math.max(0, sh.bob) : 0) }
                                }
                            }
                        }
                    }
                }
                Text {
                    visible: win.err !== ""
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                    text: win.err; color: "#ff8a8a"; font.family: Fonts.main; font.pixelSize: 13
                }
                // the details: what the app itself said, and the action's id
                Text {
                    visible: win.details
                    width: parent.width; wrapMode: Text.Wrap
                    text: (pk.flow ? pk.flow.message : "") + "\n" + (pk.flow ? pk.flow.actionId : "")
                    color: win.dim; font.family: Fonts.main; font.pixelSize: 12
                }
                Item {
                    width: parent.width; height: 44
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.details ? "Hide details" : "Details"; color: win.dim; font.family: Fonts.main; font.pixelSize: 13
                        MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: win.details = !win.details }
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Rectangle {
                            width: 96; height: 42; radius: Look.sq ? 0 : 21
                            color: cm.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                            Text { anchors.centerIn: parent; text: "Cancel"; color: win.fg; font.family: Fonts.main; font.pixelSize: 14 }
                            MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.cancel() }
                        }
                        Rectangle {
                            width: 110; height: 42; radius: Look.sq ? 0 : 21
                            color: Look.accentHi
                            opacity: field.text !== "" ? 1 : 0.5
                            Text { anchors.centerIn: parent; text: "Unlock"; color: "#1b1b1f"; font.family: Fonts.main; font.pixelSize: 14; font.weight: 600 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.submit() }
                        }
                    }
                }
            }
        }
    }
}
