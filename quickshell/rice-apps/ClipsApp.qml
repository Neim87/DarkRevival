import Quickshell
import Quickshell.Io
import QtQuick
import QtMultimedia
import Qt.labs.folderlistmodel

// Clips: the clips of the last seconds (rice-replay; F8 / SUPER + ALT + C), in the look of Photos and Music.
// Home: the buffer (is it on, how long, the key) in a greeting card with your latest clips cut to our shapes, then
// Recent and Favorites. All clips / Favorites: by day, like Photos. A click plays one here (VideoStage, the
// Player's), Escape goes back; a right click: favorite, copy (paste it in Discord ...), rename, Files, trash.
// The lists follow the folder: a clip saved while Clips is open shows up on its own.
Item {
    id: clips
    objectName: "app"
    focus: true
    readonly property string title: tab === "video" && cur ? "Clips — " + cur.title : "Clips"

    property var items: []
    property string dir: ""
    property bool loading: true
    property string view: "home"          // home, all, favs
    property var favs: []
    property bool prefsLoaded: false
    property string query: ""
    property var replay: ({ mode: "manual", secs: 30, running: false })
    property string key: "F8"

    // ---------------------------------------------------------------- what VideoStage asks of a player
    property string tab: "clips"          // clips, video
    readonly property string lastTab: "clips"
    property bool theater: false
    property var cur: null
    readonly property var upNext: []
    property real vol: 0.8
    property bool muted: false
    readonly property bool playing: mp.playbackState === MediaPlayer.PlayingState
    readonly property real pos: mp.position / 1000
    readonly property real len: mp.duration > 0 ? mp.duration / 1000 : (cur ? cur.dur : 0)
    function toggle() { if (playing) mp.pause(); else mp.play() }
    function seekTo(s) { mp.position = Math.max(0, Math.min(len, s)) * 1000 }
    function seekBy(d) { seekTo(pos + d) }
    function setVol(v) { vol = Math.max(0, Math.min(1, v)); muted = false }
    function next() { }
    onTabChanged: if (tab !== "video") { mp.stop(); theater = false; clips.forceActiveFocus() }

    // ---------------------------------------------------------------- the clips
    function start(args) {
        Sys.run(["prefs", "clips", "get"], function(j) { clips.favs = (j && j.favs) || []; clips.prefsLoaded = true })
        load()
    }
    function load() {
        Sys.run(["clips"], function(r) {
            clips.loading = false
            if (!r) return
            clips.dir = r.dir
            clips.items = r.items.map(function(x) { return Object.assign(x, { title: clips.nice(x) }) })
        })
    }
    // "Replay_2026-12-17_16-51-29.mp4" (gpu-screen-recorder's name) reads as its time; other names as they are
    function nice(x) {
        return /^Replay_\d/.test(x.name) ? Qt.formatDateTime(new Date(x.t), "HH:mm:ss, d MMM") : x.name.replace(/\.[^.]*$/, "")
    }
    function isFav(x) { return favs.indexOf(x.path) >= 0 }
    function fav(x) {
        const f = favs.slice(), i = f.indexOf(x.path)
        if (i >= 0) f.splice(i, 1); else f.push(x.path)
        favs = f
        if (prefsLoaded) Sys.savePrefs("clips", { favs: favs })
    }
    readonly property var shown: {
        const q = query.toLowerCase(), f = favs
        return items.filter(function(x) {
            return (view !== "favs" || f.indexOf(x.path) >= 0) && (q === "" || x.title.toLowerCase().indexOf(q) >= 0 || x.name.toLowerCase().indexOf(q) >= 0)
        })
    }
    readonly property real totalDur: items.reduce(function(a, x) { return a + (x.dur || 0) }, 0)
    readonly property real totalSize: items.reduce(function(a, x) { return a + (x.size || 0) }, 0)
    function size(b) { return b >= 1073741824 ? (b / 1073741824).toFixed(1) + " GB" : Math.max(1, Math.round(b / 1048576)) + " MB" }
    function mins(s) { if (s < 60) return Math.round(s) + " s"; const m = Math.round(s / 60); return m >= 60 ? Math.floor(m / 60) + " h " + (m % 60) + " min" : m + " min" }

    function play(x) {
        cur = x
        mp.source = Theme.url(x.path)
        tab = "video"
        mp.play()
    }
    function rename(x) {
        const ext = x.name.replace(/^.*(\.[^.]*)$/, "$1")
        Ui.ask({ icon: "edit", title: "Rename the clip", field: x.name.slice(0, x.name.length - ext.length), ok: "Rename",
                 onOk: function(v) {
                     Sys.run(["rename", x.path, v.trim() + ext], function(r) {
                         if (r && !r.ok) { Ui.snack(r.error); return }
                         if (r && r.path && clips.isFav(x)) { clips.fav(x); clips.fav({ path: r.path }) }
                         clips.load()
                     })
                 } })
    }
    function trash(x) {
        if (cur && cur.path === x.path) tab = "clips"
        Sys.run(["trash", x.path], function() { clips.load(); Ui.snack("Moved to the trash") })
    }
    function menu(x, src, mx, my) {
        Ui.menu([{ icon: "play_arrow", text: "Play", act: function() { clips.play(x) } },
                 { icon: "favorite", text: clips.isFav(x) ? "Remove from Favorites" : "Add to Favorites", act: function() { clips.fav(x) } },
                 { icon: "content_copy", text: "Copy (paste it in a chat)", act: function() { Sys.run(["clip", "copy", x.path], function() { Ui.snack("Copied: paste it in Discord, Telegram or Files") }) } },
                 { icon: "edit", text: "Rename", act: function() { clips.rename(x) } },
                 { icon: "folder_open", text: "Show in Files", act: function() { Sys.app("files", [clips.dir]) } },
                 { icon: "delete", text: "Move to the trash", act: function() { clips.trash(x) } }], src, mx, my)
    }

    // ---------------------------------------------------------------- the buffer (rice-replay)
    function bin(a) { Quickshell.execDetached(["bash", "-c", "\"$HOME/.local/bin/" + a[0] + "\" \"${@}\"", "_"].concat(a.slice(1))) }
    Process {
        id: stateP
        command: ["bash", "-c", "\"$HOME/.local/bin/rice-replay\" state; \"$HOME/.local/bin/rice-keymap\" list"]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(l) {
                let j = null
                try { j = JSON.parse(l) } catch (e) { return }
                if (j.mode !== undefined) clips.replay = j
                else if (j.keys && j.keys.clip) clips.key = String(j.keys.clip.now).split(" + ").map(function(k) {
                    return k.length > 1 ? k.charAt(0) + k.slice(1).toLowerCase() : k }).join(" + ")
            }
        }
    }
    Timer { interval: 2500; repeat: true; running: clips.visible && clips.tab === "clips"; onTriggered: if (!stateP.running) stateP.running = true }
    function buffer(on) {
        bin(["rice-replay", on ? "on" : "off"])
        replay = Object.assign({}, replay, { running: on })
    }

    // a clip saved while Clips is open comes in on its own (a moment later: it is still being written)
    FolderListModel {
        folder: clips.dir !== "" ? Theme.url(clips.dir) : ""
        showDirs: false
        onCountChanged: if (clips.dir !== "") reloadT.restart()
    }
    Timer { id: reloadT; interval: 1500; onTriggered: clips.load() }

    MediaPlayer {
        id: mp
        audioOutput: AudioOutput { volume: clips.muted ? 0 : Math.pow(clips.vol, 2) }
        videoOutput: stage.output
        onErrorOccurred: function(e, s) { Ui.snack("It cannot be played: " + s) }
    }

    Keys.onPressed: function(k) {
        if (Ui.busy()) return
        if (tab === "video") {
            if (k.key === Qt.Key_Escape) { if (theater) theater = false; else tab = "clips" }
            else if (k.key === Qt.Key_Space) toggle()
            else if (k.key === Qt.Key_Left) seekBy(-5)
            else if (k.key === Qt.Key_Right) seekBy(5)
            else if (k.key === Qt.Key_F) theater = !theater
            else return
            k.accepted = true
        } else if (k.key === Qt.Key_F5) { load(); k.accepted = true }
        else if (k.key === Qt.Key_Escape && query !== "") { query = ""; k.accepted = true }
    }

    // ---------------------------------------------------------------- one clip as a card
    component Tile: Item {
        id: tl
        property var c
        property real w: 280
        width: w; height: Math.round(w * 9 / 16) + 64
        readonly property bool hot: ma.containsMouse || hb.containsMouse
        Rectangle {
            id: card
            anchors.fill: parent
            radius: Theme.sq ? 0 : Theme.rL
            color: tl.hot ? Theme.surfaceHigh : Theme.surfaceC
            Behavior on color { ColorAnimation { duration: Theme.d(140) } }
        }
        Rectangle {
            id: frame
            x: 6; y: 6; width: parent.width - 12; height: Math.round(width * 9 / 16)
            radius: Theme.sq ? 0 : Theme.rM
            color: Theme.surfaceHighest
            Ic { visible: !tl.c.thumb; anchors.centerIn: parent; name: "movie"; size: 36; color: Theme.inkVar }
            Pic { anchors.fill: parent; radius: parent.radius; res: 480; source: tl.c.thumb ? Theme.url(tl.c.thumb) : "" }
            // the play button grows in while the pointer is on it
            Rectangle {
                anchors.centerIn: parent
                width: 56; height: 56; radius: Theme.sq ? 0 : 28
                color: Theme.primary
                scale: tl.hot ? 1 : 0.6
                opacity: tl.hot ? 1 : 0
                Behavior on scale { NumberAnimation { duration: Theme.d(260); easing.type: Easing.OutBack; easing.overshoot: 2 } }
                Behavior on opacity { NumberAnimation { duration: Theme.d(160) } }
                Ic { anchors.centerIn: parent; name: "play_arrow"; size: 32; color: Theme.inkPrimary }
            }
            Rectangle {
                anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 8
                width: dur.implicitWidth + 16; height: 24; radius: Theme.sq ? 0 : 12
                color: Theme.alpha("#000000", 0.62)
                T { id: dur; anchors.centerIn: parent; role: "small"; font.weight: 600; color: "white"; text: Theme.clock(tl.c.dur) }
            }
        }
        Column {
            x: 16; anchors.top: frame.bottom; anchors.topMargin: 10
            width: parent.width - 32 - 40
            spacing: 2
            T { width: parent.width; role: "label"; text: tl.c.title; elide: Text.ElideRight }
            T { width: parent.width; role: "small"; color: Theme.inkVar; text: clips.size(tl.c.size) }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: function(m) { if (m.button === Qt.RightButton) clips.menu(tl.c, tl, m.x, m.y); else clips.play(tl.c) }
        }
        // the heart: always there on a favorite, on the others while the pointer is on the card
        Item {
            anchors.right: parent.right; anchors.rightMargin: 8
            anchors.bottom: parent.bottom; anchors.bottomMargin: 12
            width: 36; height: 36
            readonly property bool on: clips.isFav(tl.c)
            opacity: on || tl.hot ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.d(140) } }
            Ic { anchors.centerIn: parent; name: "favorite"; size: 22; color: parent.on ? Theme.error : Theme.inkVar }
            MouseArea { id: hb; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: clips.fav(tl.c) }
        }
    }
    component Head: Item {
        id: hd
        property string text: ""
        property var list: null
        width: parent ? parent.width : 0; height: 52
        T { role: "headline"; text: hd.text; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; x: 4 }
        Row {
            visible: hd.list !== null && hd.list.contentWidth > hd.list.width
            anchors.right: parent.right; anchors.bottom: parent.bottom
            spacing: 6
            IconBtn { kind: "tonal"; icon: "chevron_left"; enabledBtn: hd.list && hd.list.contentX > 1
                onClicked: hd.list.contentX = Math.max(0, hd.list.contentX - hd.list.width * 0.8) }
            IconBtn { kind: "tonal"; icon: "chevron_right"; enabledBtn: hd.list && hd.list.contentX < hd.list.contentWidth - hd.list.width - 1
                onClicked: hd.list.contentX = Math.min(hd.list.contentWidth - hd.list.width, hd.list.contentX + hd.list.width * 0.8) }
        }
    }

    // ---------------------------------------------------------------- the window
    Rail {
        id: rail
        anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
        value: clips.view
        fabIcon: "history"
        fabTip: "Save the last " + clips.replay.secs + " s (" + clips.key + ")"
        onFab: { if (clips.replay.running) clips.bin(["rice-replay", "save"]); else Ui.snack("The buffer is off: turn it on on Home") }
        items: [{ key: "home", icon: "home", text: "Home" }, { key: "all", icon: "video_library", text: "All clips" },
                { key: "favs", icon: "favorite", text: "Favorites" }]
        onPicked: function(k) { clips.view = k; clips.query = "" }
        mark: [AppIcon { app: "clips"; width: 44; height: 44; anchors.centerIn: parent
            Rectangle { anchors.centerIn: parent; width: 40; height: 40; radius: Theme.sq ? 0 : (14); color: Theme.tertiary
                Ic { anchors.centerIn: parent; name: "movie"; size: 24; color: Theme.inkPrimary } } }]
    }
    Rectangle {
        id: pane
        anchors.left: rail.right
        anchors.right: parent.right; anchors.rightMargin: 8
        anchors.top: parent.top; anchors.topMargin: 8
        anchors.bottom: parent.bottom; anchors.bottomMargin: 8
        radius: Theme.sq ? 0 : (Theme.rXL)
        color: Theme.surfaceLow
        clip: true

        // ================================================================ Home
        Flickable {
            id: home
            anchors.fill: parent
            visible: clips.view === "home"
            contentHeight: col.height + 32
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: col
                x: 20; y: 20
                width: home.width - 40
                spacing: 14

                // ---------------- the buffer, in the greeting card of Music
                Rectangle {
                    id: hero
                    width: parent.width
                    height: 248
                    radius: Theme.sq ? 0 : (Theme.rXL + 8)
                    color: Theme.primaryContainer
                    clip: true
                    Shape { width: 260; height: 260; x: hero.width * 0.44; y: -110; kind: "clover8"; color: Theme.alpha(Theme.inkPrimaryC, 0.07)
                        RotationAnimator on rotation { from: 0; to: 360; duration: 70000; loops: Animation.Infinite; running: home.visible } }
                    Shape { width: 90; height: 90; x: Math.max(hero.width * 0.38, 470); y: hero.height - 60; kind: "sun"; color: Theme.tertiary; opacity: 0.85
                        RotationAnimator on rotation { from: 360; to: 0; duration: 26000; loops: Animation.Infinite; running: home.visible } }
                    Column {
                        x: 32
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        T { role: "label"; font.letterSpacing: 1.6; color: Theme.inkPrimaryC; opacity: 0.85
                            text: clips.loading ? "LOOKING FOR YOUR CLIPS" : (clips.items.length + (clips.items.length === 1 ? " CLIP" : " CLIPS") + "  ·  " + clips.mins(clips.totalDur).toUpperCase() + "  ·  " + clips.size(clips.totalSize)) }
                        Row {
                            spacing: 14
                            // red and breathing while the last seconds are kept
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18; height: 18; radius: Theme.sq ? 0 : 9
                                color: clips.replay.running ? "#ff5c5c" : Theme.alpha(Theme.inkPrimaryC, 0.35)
                                SequentialAnimation on opacity {
                                    running: clips.replay.running && home.visible; loops: Animation.Infinite
                                    NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                                    alwaysRunToEnd: true
                                }
                            }
                            T { role: "display"; font.pixelSize: 40; color: Theme.inkPrimaryC
                                text: clips.replay.running ? "Keeping the last " + clips.replay.secs + " s" : "The buffer is off" }
                        }
                        T { color: Theme.inkPrimaryC; opacity: 0.85
                            text: clips.replay.running ? "Press " + clips.key + " in a game and they become a clip"
                                  : (clips.replay.mode === "gaming" ? "It runs while gaming mode is on" : clips.replay.mode === "always" ? "It starts in a moment" : "Turn it on, then press " + clips.key + " in a game") }
                        Item { width: 1; height: 4 }
                        Row {
                            spacing: 10
                            Btn { visible: clips.replay.running; kind: "filled"; icon: "history"; text: "Save a clip"; onClicked: clips.bin(["rice-replay", "save"]) }
                            Btn { visible: clips.replay.mode === "manual"; kind: clips.replay.running ? "tonal" : "filled"
                                  icon: clips.replay.running ? "stop" : "radio_button_checked"; text: clips.replay.running ? "Turn off" : "Turn on"
                                  onClicked: clips.buffer(!clips.replay.running) }
                            Btn { visible: clips.items.length > 0; kind: "tonal"; icon: "play_arrow"; text: "Latest"; onClicked: clips.play(clips.items[0]) }
                            Btn { kind: "text"; icon: "tune"; text: "Settings"; onClicked: clips.bin(["rice-settings", "5"]) }   // 5: the Recorder page
                        }
                    }
                    // the latest clips, in shapes
                    Item {
                        visible: hero.width > 760
                        anchors.right: parent.right; anchors.rightMargin: 26
                        anchors.verticalCenter: parent.verticalCenter
                        width: 330; height: 220
                        Repeater {
                            model: Math.min(3, clips.items.filter(function(x) { return !!x.thumb }).length)
                            ShapePic {
                                required property int index
                                readonly property var spot: [{ x: 120, y: 10, s: 200, k: "cookie" }, { x: 10, y: 96, s: 120, k: "flower" }, { x: 34, y: 0, s: 86, k: "clover" }][index]
                                x: spot.x; y: spot.y; width: spot.s; height: spot.s
                                kind: spot.k
                                source: Theme.url(clips.items.filter(function(x) { return !!x.thumb })[index].thumb)
                                res: 400
                                fill: Theme.secondaryContainer
                                RotationAnimator on rotation { from: index % 2 ? 360 : 0; to: index % 2 ? 0 : 360; duration: 50000 + index * 9000; loops: Animation.Infinite; running: home.visible }
                            }
                        }
                    }
                }

                // ---------------- Recent
                Head { text: "Recent"; list: recentL; visible: clips.items.length > 0 }
                ListView {
                    id: recentL
                    visible: clips.items.length > 0
                    width: parent.width; height: Math.round(300 * 9 / 16) + 64
                    orientation: ListView.Horizontal
                    spacing: 10
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: clips.items.slice(0, 16)
                    Behavior on contentX { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                    delegate: Tile { required property var modelData; c: modelData; w: 300 }
                }

                // ---------------- Favorites
                Head { text: "Favorites"; list: favL; visible: favL.count > 0 }
                ListView {
                    id: favL
                    visible: count > 0
                    width: parent.width; height: Math.round(240 * 9 / 16) + 64
                    orientation: ListView.Horizontal
                    spacing: 10
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: clips.items.filter(function(x) { return clips.favs.indexOf(x.path) >= 0 })
                    Behavior on contentX { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                    delegate: Tile { required property var modelData; c: modelData; w: 240 }
                }

                // ---------------- nothing yet
                Column {
                    visible: !clips.loading && clips.items.length === 0
                    width: parent.width
                    topPadding: 40
                    spacing: 10
                    Shape { anchors.horizontalCenter: parent.horizontalCenter; width: 96; height: 96; kind: "cookie"; color: Theme.secondaryContainer
                        Ic { anchors.centerIn: parent; name: "video_library"; size: 40; color: Theme.inkSecondaryC } }
                    T { anchors.horizontalCenter: parent.horizontalCenter; role: "title"; text: "No clips yet" }
                    T { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.inkVar; text: "Your best moments land here, newest first" }
                }
            }
        }
        VScroll { flick: home; visible: home.visible && ratio < 0.999; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom }

        // ================================================================ All clips / Favorites, by day
        Item {
            id: head
            visible: clips.view !== "home"
            width: parent.width; height: 96
            Column {
                x: 28
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                T { role: "display"; font.pixelSize: 30; text: clips.view === "favs" ? "Favorites" : "All clips" }
                T { color: Theme.inkVar; role: "label"; font.weight: 400
                    text: clips.loading ? "Looking for your clips …" : clips.shown.length + (clips.shown.length === 1 ? " clip" : " clips") }
            }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Search { width: 240; height: 48; hint: "Search clips"; text: clips.query; onTextChanged: clips.query = text; onEscaped: clips.query = "" }
                IconBtn { anchors.verticalCenter: parent.verticalCenter; icon: "refresh"; tip: "Look again (F5)"; onClicked: clips.load() }
                IconBtn { anchors.verticalCenter: parent.verticalCenter; icon: "folder_open"; tip: "Open the folder in Files"; onClicked: Sys.app("files", [clips.dir]) }
            }
        }
        ListView {
            id: days
            anchors.top: head.bottom
            anchors.left: parent.left; anchors.leftMargin: 16
            anchors.right: parent.right; anchors.rightMargin: 16
            anchors.bottom: parent.bottom
            visible: clips.view !== "home"
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            bottomMargin: 24
            readonly property int cols: Math.max(1, Math.floor((width + 12) / 292))
            readonly property real cw: (width - (cols - 1) * 12) / cols
            // day headings and rows of `cols` clips
            model: {
                const out = [], now = new Date(), t0 = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
                let day = -1, row = null
                clips.shown.forEach(function(x) {
                    const d = new Date(x.t), k = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
                    if (k !== day) {
                        day = k; row = null
                        out.push({ k: "h", text: k === t0 ? "Today" : (k === t0 - 86400000 ? "Yesterday" : Qt.formatDate(d, d.getFullYear() === now.getFullYear() ? "dddd, d MMMM" : "d MMMM yyyy")) })
                    }
                    if (!row || row.items.length >= days.cols) { row = { k: "r", items: [] }; out.push(row) }
                    row.items.push(x)
                })
                return out
            }
            delegate: Item {
                id: rowD
                required property var modelData
                width: days.width
                height: modelData.k === "h" ? 52 : Math.round(days.cw * 9 / 16) + 64 + 12
                T { visible: rowD.modelData.k === "h"; y: 18; x: 4; text: rowD.modelData.text || ""; role: "title"; font.weight: 600 }
                Row {
                    visible: rowD.modelData.k === "r"
                    spacing: 12
                    Repeater {
                        model: rowD.modelData.k === "r" ? rowD.modelData.items : []
                        Tile { required property var modelData; c: modelData; w: days.cw }
                    }
                }
            }
        }
        VScroll { flick: days; visible: days.visible && ratio < 0.999; anchors.right: parent.right; anchors.top: days.top; anchors.bottom: days.bottom }
        Column {
            anchors.centerIn: parent
            spacing: 10
            visible: clips.view !== "home" && !clips.loading && clips.shown.length === 0
            Shape { anchors.horizontalCenter: parent.horizontalCenter; width: 96; height: 96; kind: clips.view === "favs" ? "heart" : "cookie"; color: Theme.secondaryContainer
                Ic { anchors.centerIn: parent; name: clips.view === "favs" ? "favorite" : "video_library"; size: 40; color: Theme.inkSecondaryC } }
            T { anchors.horizontalCenter: parent.horizontalCenter; role: "title"
                text: clips.query !== "" ? "Nothing found" : (clips.view === "favs" ? "No favorites yet" : "No clips yet") }
            T { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.inkVar
                text: clips.query !== "" ? "Try another name" : (clips.view === "favs" ? "The heart on a clip puts it here" : "Press " + clips.key + " in a game") }
        }
    }

    // ================================================================ one clip
    Rectangle {
        anchors.fill: parent
        color: "black"
        visible: clips.tab === "video"
        VideoStage { id: stage; pl: clips; anchors.fill: parent }
    }
}
