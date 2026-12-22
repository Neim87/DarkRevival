import Quickshell
import QtQuick

// "Open with": every app on the computer (like Dolphin's chooser), the ones made for this kind of file first.
// Search, arrows / Enter or a double click to open, and "Always use it" makes it the default for the kind.
// Opened by Overlay.pickApp({ file, name, mime, apps, onPick(app, always) }).
Item {
    id: pk
    anchors.fill: parent
    property bool open: false
    property var o: ({})
    property bool always: false
    property int cur: 0
    readonly property var shown: {
        const q = search.text.trim().toLowerCase(), l = o.apps || []
        if (q === "") return l
        // the name first, then what the app says it does
        const byName = l.filter(function(a) { return a.name.toLowerCase().indexOf(q) >= 0 })
        return byName.concat(l.filter(function(a) { return byName.indexOf(a) < 0 && (a.about || "").toLowerCase().indexOf(q) >= 0 }))
    }
    onShownChanged: cur = shown.length > 0 ? 0 : -1
    signal closed()

    function show(opts) {
        o = opts; always = false; search.text = ""; cur = 0; open = true
        list.positionViewAtBeginning()
        search.input.forceActiveFocus()
    }
    function close() { if (!open) return; open = false; closed() }
    function pick(i) {
        const a = shown[i]; if (!a) return
        const f = o.onPick, al = always
        close()
        if (typeof f === "function") f(a, al)
    }
    function step(d) {
        if (shown.length === 0) return
        cur = Math.max(0, Math.min(shown.length - 1, cur + d))
        list.positionViewAtIndex(cur, ListView.Contain)
    }
    function icon(n) {
        if (!n) return ""
        if (n.charAt(0) === "/") return "file://" + n
        return Quickshell.iconPath(n, true)
    }

    visible: scrim.opacity > 0.01
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Theme.scrim
        opacity: pk.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.d(200) } }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: pk.close(); onWheel: {} }
    }
    Rectangle {
        id: card
        width: Math.min(pk.width - 48, 460)
        height: Math.min(pk.height - 48, 600)
        anchors.centerIn: parent
        radius: Theme.sq ? 0 : Theme.rXL
        color: Theme.surfaceHigh
        opacity: pk.open ? 1 : 0
        scale: pk.open ? 1 : 0.92
        Behavior on opacity { NumberAnimation { duration: Theme.d(180) } }
        Behavior on scale { NumberAnimation { duration: Theme.d(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emph } }
        MouseArea { anchors.fill: parent }

        T { id: title; x: 24; y: 22; width: parent.width - 48; role: "headline"; text: "Open with" }
        T { id: sub; x: 24; anchors.top: title.bottom; anchors.topMargin: 4; width: parent.width - 48; color: Theme.inkVar
            text: "“" + (pk.o.name || "") + "”" + (pk.o.mime ? "  ·  " + pk.o.mime : "") }
        Search {
            id: search
            x: 16; anchors.top: sub.bottom; anchors.topMargin: 14; width: parent.width - 32
            hint: "Search apps"
            onAccepted: pk.pick(pk.cur)
            onEscaped: pk.close()
        }
        // arrows and page keys the search field does not use come up to here
        Keys.onPressed: function(e) {
            const d = { [Qt.Key_Down]: 1, [Qt.Key_Up]: -1, [Qt.Key_PageDown]: 8, [Qt.Key_PageUp]: -8 }[e.key]
            if (d) { pk.step(d); e.accepted = true }
        }
        ListView {
            id: list
            anchors.top: search.bottom; anchors.topMargin: 10
            anchors.bottom: foot.top; anchors.bottomMargin: 8
            x: 8; width: parent.width - 16
            clip: true
            model: pk.shown
            boundsBehavior: Flickable.StopAtBounds
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                // a heading where a group starts: the apps made for this kind of file, then the others
                readonly property bool head: index === 0 || pk.shown[index - 1].match !== modelData.match
                width: list.width; height: (head ? 30 : 0) + 52
                T { visible: row.head; width: parent.width; height: 30; leftPadding: 16; role: "label"; color: Theme.primary
                    text: row.modelData.match ? "Made for this kind of file" : "Other apps" }
                Rectangle {
                y: row.head ? 30 : 0; width: parent.width; height: 52
                radius: Theme.sq ? 0 : 26
                color: pk.cur === row.index ? Theme.secondaryContainer : (rm.containsMouse ? Theme.alpha(Theme.ink, 0.06) : "transparent")
                Behavior on color { ColorAnimation { duration: 120 } }
                Image {
                    id: ico
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    width: 30; height: 30; sourceSize.width: 60; sourceSize.height: 60
                    source: pk.icon(row.modelData.icon); smooth: true; asynchronous: true
                    visible: status === Image.Ready
                }
                Ic { x: 17; anchors.verticalCenter: parent.verticalCenter; visible: !ico.visible; name: "apps"; size: 24; color: Theme.inkVar }
                Column {
                    x: 58; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 58 - 16
                    T { width: parent.width; text: row.modelData.name + (row.modelData.default ? "  ·  default" : "")
                        color: pk.cur === row.index ? Theme.inkSecondaryC : Theme.ink }
                    T { width: parent.width; visible: !!row.modelData.about; text: row.modelData.about || ""; role: "small"
                        color: pk.cur === row.index ? Theme.inkSecondaryC : Theme.inkVar; opacity: 0.8 }
                }
                MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: pk.cur = row.index
                    onDoubleClicked: pk.pick(row.index) }
                }
            }
        }
        VScroll { flick: list; anchors.right: list.right; anchors.top: list.top; anchors.bottom: list.bottom }
        T { anchors.centerIn: list; visible: pk.shown.length === 0; text: "No app with this name"; color: Theme.inkVar }

        Item {
            id: foot
            anchors.bottom: parent.bottom; anchors.bottomMargin: 16
            x: 16; width: parent.width - 32; height: 44
            // the checkbox: this app opens every file of this kind from now on
            Row {
                anchors.verticalCenter: parent.verticalCenter; spacing: 10
                Rectangle {
                    width: 20; height: 20; radius: Theme.sq ? 0 : 5; anchors.verticalCenter: parent.verticalCenter
                    color: pk.always ? Theme.primary : "transparent"; border.width: 2; border.color: pk.always ? Theme.primary : Theme.inkVar
                    Ic { anchors.centerIn: parent; visible: pk.always; name: "check"; size: 15; color: Theme.inkPrimary }
                }
                T { text: "Always use it for this kind"; role: "label"; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea { width: 240; height: parent.height; cursorShape: Qt.PointingHandCursor; onClicked: pk.always = !pk.always }
            Row {
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                Btn { kind: "text"; text: "Cancel"; onClicked: pk.close() }
                Btn { kind: "filled"; text: "Open"; enabledBtn: pk.cur >= 0; onClicked: pk.pick(pk.cur) }
            }
        }
    }
}
