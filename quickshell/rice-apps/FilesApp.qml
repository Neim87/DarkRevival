import Quickshell
import Quickshell.Io
import QtQuick
import Qt.labs.folderlistmodel

// Files: our file manager. Folders through FolderListModel (it follows changes on its own); copying, moving,
// the trash, archives and searching through rice-apps-helper.
Item {
    id: files
    objectName: "app"
    focus: true
    readonly property string title: "Files — " + (pick !== "" ? pickHead : placeName) + (adminHere ? " (as administrator)" : "")
    // Open as administrator: everything done in admin:// folders is done as root
    // admin:///… addresses: listed and changed by the helper through gvfs (the system asks for the password once)
    readonly property bool adminHere: cur.indexOf("admin://") === 0
    function openAdmin(p) {
        go("admin://" + String(p).split("/").map(encodeURIComponent).join("/"))
        Ui.snack("As administrator: what you change here changes the system")
    }
    function loadAdmin() {
        const c = cur
        loading = true
        Sys.run(["alist", c], function(r) {
            if (files.cur !== c) return
            files.loading = false
            if (!r || !r.ok) { Ui.snack(r && r.error ? r.error : "It could not be opened"); files.fill([]); return }
            files.fill(r.items)
        })
    }

    // ---------------------------------------------------------------- pick mode
    // Files as the file chooser of other apps (rice-filechooser, the FileChooser portal). RICE_PICK: open, save,
    // folder; the paths picked go to RICE_PICK_OUT, one a line, and the window closes. Closed without: cancelled.
    readonly property string pick: ["open", "save", "folder"].indexOf(Quickshell.env("RICE_PICK")) >= 0 ? Quickshell.env("RICE_PICK") : ""
    readonly property bool pickMulti: Quickshell.env("RICE_PICK_MULTI") === "1"
    readonly property string pickHead: Quickshell.env("RICE_PICK_TITLE") || (pick === "save" ? "Save" : (pick === "folder" ? "Choose a folder" : (pickMulti ? "Choose files" : "Choose a file")))
    readonly property string pickLabel: Quickshell.env("RICE_PICK_LABEL") || (pick === "save" ? "Save" : (pick === "folder" ? "Choose this folder" : "Open"))
    Process { id: pickW; onExited: Qt.quit() }
    function choose(paths) {
        if (paths.length === 0) return
        pickW.command = ["bash", "-c", 'printf "%s\\n" "${@:2}" > "$1"', "_", Quickshell.env("RICE_PICK_OUT")].concat(paths)
        pickW.running = true
    }
    function pickOk() {
        const l = selected()
        if (pick === "open") {
            const fs = l.filter(function(e) { return !e.dir })
            if (fs.length === 0) { if (l.length === 1) go(l[0].path); return }
            choose(pickMulti ? fs.map(function(e) { return e.path }) : [fs[0].path])
        } else if (pick === "folder") {
            choose([l.length === 1 && l[0].dir ? l[0].path : cur])
        } else {
            const n = pickField.text.trim()
            if (n === "" || n.indexOf("/") >= 0 || n === "." || n === "..") { Ui.snack("That name cannot be used"); return }
            const p = (cur === "/" ? "" : cur) + "/" + n
            Sys.run(["stat", p], function(r) {
                if (!r || r.length === 0) { files.choose([p]); return }
                if (r[0].fileIsDir) { files.go(p); return }
                Ui.ask({ icon: "warning", danger: true, title: "Replace “" + n + "”?", text: "A file with this name is already in this folder.",
                         ok: "Replace", onOk: function() { files.choose([p]) } })
            })
        }
    }
    readonly property string placeName: mode === "trash" ? "Trash" : (mode === "recent" ? "Recent" : (mode === "starred" ? "Starred"
                                        : (mode === "search" ? "Search" : (cur === Theme.home ? "Home" : (cur === "/" ? "Computer"
                                        : (cur === "admin:///" ? "Computer" : decodeURIComponent(cur.replace(/^.*\//, ""))))))))

    // ---------------------------------------------------------------- state
    property string cur: Theme.home
    property string mode: "folder"            // folder, trash, recent, starred, search
    property var hist: []
    property var fwd: []
    property var places: ({ dirs: [], bookmarks: [], drives: [], trash: 0, trashPath: "" })
    property string view: "grid"
    property string sortBy: "name"
    property bool rev: false
    property bool hidden: false
    property int zoom: 112
    property bool details: false
    property var starred: []
    property string query: ""
    property string searchFor: ""
    property bool loading: false
    property var sel: ({})
    property int selN: 0
    property int anchorIdx: -1
    property var cutSet: ({})
    property var thumbs: ({})
    property string pendingSelect: ""
    property real mx: 0
    property real my: 0
    property bool prefsLoaded: false
    readonly property bool rail: width < 880
    readonly property var model: mode === "folder" && query === "" && !treeOn && !adminHere ? fm : lm
    readonly property int count: model === fm ? fm.count : lm.count

    function start(args) {
        const a = args && args.length > 0 ? args[0] : ""
        Sys.run(["prefs", "files", "get"], function(j) {
            j = j || {}
            if (j.view) view = j.view
            if (j.sort) sortBy = j.sort
            rev = j.rev === true
            hidden = j.hidden === true
            if (j.zoom) zoom = Math.max(72, Math.min(220, j.zoom))
            details = j.details === true
            starred = j.starred || []
            prefsLoaded = true
        })
        if (a !== "") {
            Sys.run(["stat", a], function(r) {
                if (!r || r.length === 0) return
                if (r[0].fileIsDir) go(r[0].filePath, true)
                else { pendingSelect = r[0].filePath; go(r[0].filePath.replace(/\/[^\/]*$/, "") || "/", true) }
            })
        }
        loadPlaces()
        view_.forceActiveFocus()
        // saving: the name is ready to type over (without its extension)
        if (pick === "save") Qt.callLater(function() { pickField.forceActiveFocus(); const d = pickField.text.lastIndexOf("."); pickField.select(0, d > 0 ? d : pickField.text.length) })
    }
    function savePrefs() { if (prefsLoaded) saveT.restart() }
    Timer { id: saveT; interval: 700; onTriggered: Sys.savePrefs("files", { view: files.view, sort: files.sortBy, rev: files.rev, hidden: files.hidden, zoom: files.zoom, details: files.details, starred: files.starred }) }
    onViewChanged: savePrefs()
    onSortByChanged: { savePrefs(); if (treeOn) buildTree(); else if (model === lm) fill(listNow()) }
    onRevChanged: { savePrefs(); if (treeOn) buildTree(); else if (model === lm) fill(listNow()) }
    onHiddenChanged: { savePrefs(); if (treeOn) buildTree() }
    onZoomChanged: savePrefs()
    onDetailsChanged: savePrefs()

    function loadPlaces() {
        Sys.run(["places"], function(j) { if (j) files.places = j })
        Sys.run(["templates"], function(j) { if (j) files.tpls = j.items || [] })
    }
    // your Templates folder: New > a copy of one of them
    property var tpls: []
    function tplItems() {
        return tpls.map(function(t) { return { icon: "description", text: "New " + t.name, act: function() { files.newFrom(t.path) } } })
    }
    function newFrom(tpl) {
        Sys.run(["new-from", tpl, cur], function(r) { if (files.done(r)) { files.pendingSelect = r.path; files.pushUndo({ kind: "new", path: r.path }) } })
    }
    function setExec(p, on) { Sys.run(["exec", p, on ? "on" : "off"], function(r) { if (files.done(r, on ? "It can run as a program now" : "It no longer runs as a program")) det.reload() }) }
    Timer { interval: 15000; running: true; repeat: true; onTriggered: files.loadPlaces() }

    // ---------------------------------------------------------------- models
    FolderListModel {
        id: fm
        folder: files.mode === "folder" && !files.adminHere ? Theme.url(files.cur) : ""
        showDirsFirst: true
        showDotAndDotDot: false
        showHidden: files.hidden
        showOnlyReadable: false
        sortCaseSensitive: false
        caseSensitive: false
        sortReversed: files.rev
        sortField: files.sortBy === "date" ? FolderListModel.Time : (files.sortBy === "size" ? FolderListModel.Size : (files.sortBy === "type" ? FolderListModel.Type : FolderListModel.Name))
        onStatusChanged: if (status === FolderListModel.Ready) files.afterLoad()
        onCountChanged: { if (files.query !== "" && files.mode === "folder") filterT.restart(); if (files.treeOn) treeT.restart(); files.afterLoad() }
    }
    ListModel { id: lm }
    function row(o) {
        return { fileName: o.fileName || "", filePath: o.filePath || "", fileIsDir: !!o.fileIsDir, fileSize: o.fileSize || 0,
                 fileModified: o.fileModified || 0, fileSuffix: o.fileSuffix || "", orig: o.orig || "", trashName: o.trashName || "" }
    }
    // the same order as the folder (folders first, then by the chosen field)
    function cmp(a, b) {
        if (!!a.fileIsDir !== !!b.fileIsDir) return a.fileIsDir ? -1 : 1
        let r = 0
        if (sortBy === "date") r = (a.fileModified || 0) - (b.fileModified || 0)
        else if (sortBy === "size") r = (a.fileSize || 0) - (b.fileSize || 0)
        else r = String(a.fileName).localeCompare(String(b.fileName), undefined, { numeric: true, sensitivity: "base" })
        return rev ? -r : r
    }
    function fill(list) {
        lm.clear()
        const l = (list || []).slice()
        if (mode !== "recent" && mode !== "trash") l.sort(cmp)
        for (let i = 0; i < l.length; i++) lm.append(row(l[i]))
        afterLoad()
    }
    // ---------------------------------------------------------------- folders opened inside the list (a tree)
    // path -> its items, for the folders whose arrow is open; the list is then made from these, level by level.
    // shortcut: an opened folder is read when it opens (F5 reads it again), it does not follow changes by itself
    property var open: ({})
    readonly property bool treeOn: view === "list" && mode === "folder" && query === "" && Object.keys(open).length > 0
    function isOpen(p) { return open[p] !== undefined }
    function toggleOpen(p) {
        if (isOpen(p)) {
            const o = {}
            for (const k in open) if (k !== p && k.indexOf(p + "/") !== 0) o[k] = open[k]
            open = o
            buildTree()
            return
        }
        Sys.run(["list", p], function(r) {
            if (!r || !r.ok) { Ui.snack(r && r.error ? r.error : "It could not be opened"); return }
            const o = Object.assign({}, files.open); o[p] = r.items
            files.open = o
            files.buildTree()
        })
    }
    function buildTree() {
        if (!treeOn) { lm.clear(); return }
        const top = []
        for (let i = 0; i < fm.count; i++)
            top.push({ fileName: fm.get(i, "fileName"), filePath: fm.get(i, "filePath"), fileIsDir: fm.get(i, "fileIsDir"), fileSize: fm.get(i, "fileSize"),
                       fileModified: fm.get(i, "fileModified").getTime ? fm.get(i, "fileModified").getTime() : 0 })
        const rows = []
        const add = function(list) {
            list.slice().sort(files.cmp).forEach(function(x) {
                if (!files.hidden && String(x.fileName).charAt(0) === ".") return
                rows.push(x)
                if (x.fileIsDir && files.open[x.filePath]) add(files.open[x.filePath])
            })
        }
        add(top)
        lm.clear()
        for (let i = 0; i < rows.length; i++) lm.append(row(rows[i]))
    }
    onTreeOnChanged: if (treeOn) buildTree()

    // typing filters the folder at once
    Timer { id: filterT; interval: 60; onTriggered: files.filterNow() }
    Timer { id: treeT; interval: 80; onTriggered: files.buildTree() }
    function filterNow() {
        if (mode !== "folder" || query === "") return
        const q = query.toLowerCase(), l = []
        for (let i = 0; i < fm.count; i++) {
            const n = fm.get(i, "fileName")
            if (String(n).toLowerCase().indexOf(q) >= 0)
                l.push({ fileName: n, filePath: fm.get(i, "filePath"), fileIsDir: fm.get(i, "fileIsDir"), fileSize: fm.get(i, "fileSize"),
                         fileModified: fm.get(i, "fileModified").getTime ? fm.get(i, "fileModified").getTime() : 0 })
        }
        fill(l)
    }
    onQueryChanged: { clearSel(); if (query !== "") filterT.restart() }
    function at(i) {
        if (i < 0 || i >= count) return null
        if (model === fm) return { name: fm.get(i, "fileName"), path: fm.get(i, "filePath"), dir: fm.get(i, "fileIsDir"), size: fm.get(i, "fileSize"), mod: fm.get(i, "fileModified"), trashName: "", orig: "" }
        const o = lm.get(i)
        return { name: o.fileName, path: o.filePath, dir: o.fileIsDir, size: o.fileSize, mod: o.fileModified, trashName: o.trashName, orig: o.orig }
    }
    function indexOf(path) {
        for (let i = 0; i < count; i++) { const e = at(i); if (e && e.path === path) return i }
        return -1
    }
    // later, not in the models' signal: `count` (a binding) still says the old folder's number there
    function afterLoad() { if (pendingSelect !== "") Qt.callLater(selectPending) }
    function selectPending() {
        if (pendingSelect === "") return
        const i = indexOf(pendingSelect)
        if (i < 0) return
        pendingSelect = ""
        selectOnly(i)
        Qt.callLater(function() { view_.cur.positionViewAtIndex(i, GridView.Contain) })
    }

    // ---------------------------------------------------------------- going places
    function go(p, keep) {
        if (!p) return
        if (mode === "folder" && p === cur && query === "") return
        if (!keep) { hist = hist.concat([{ mode: mode, cur: cur }]).slice(-60); fwd = [] }
        query = ""; searchFor = ""; bar.closeSearch()
        open = ({})
        mode = "folder"; cur = p
        if (adminHere) { lm.clear(); loadAdmin() }
        clearSel()
        view_.cur.contentY = view_.cur.originY
        view_.forceActiveFocus()
    }
    function goMode(m, keep) {
        if (mode === m && m !== "search") { reloadList(); return }
        if (!keep) { hist = hist.concat([{ mode: mode, cur: cur }]).slice(-60); fwd = [] }
        if (m !== "search") { query = ""; bar.closeSearch() }
        mode = m
        clearSel()
        reloadList()
    }
    function reloadList() {
        if (mode === "folder" && adminHere) { loadAdmin(); return }
        lm.clear()
        if (mode === "trash") { loading = true; Sys.run(["trash-list"], function(r) { loading = false; if (files.mode === "trash") files.fill(r) }) }
        else if (mode === "recent") { loading = true; Sys.run(["recent"], function(r) { loading = false; if (files.mode === "recent") files.fill(r) }) }
        else if (mode === "starred") { loading = true; Sys.run(["stat"].concat(starred), function(r) { loading = false; if (files.mode === "starred") files.fill(r) }) }
        else if (mode === "search") { loading = true; const q = searchFor; Sys.run(["search", cur, q], function(r) { loading = false; if (files.mode === "search" && files.searchFor === q) files.fill(r) }) }
    }
    function goBack() {
        if (hist.length === 0) return
        const h = hist[hist.length - 1]
        fwd = fwd.concat([{ mode: mode, cur: cur }]); hist = hist.slice(0, -1)
        restore(h)
    }
    function goFwd() {
        if (fwd.length === 0) return
        const h = fwd[fwd.length - 1]
        hist = hist.concat([{ mode: mode, cur: cur }]); fwd = fwd.slice(0, -1)
        restore(h)
    }
    function restore(h) {
        const before = cur
        if (h.mode === "folder") go(h.cur, true)
        else { cur = h.cur; goMode(h.mode, true) }
        // back into the folder you came from: the one you were in is chosen again
        if (h.mode === "folder" && before.indexOf(h.cur + "/") === 0) pendingSelect = h.cur.replace(/\/$/, "") + "/" + before.substring(h.cur.length + (h.cur === "/" ? 0 : 1)).split("/")[0]
    }
    function up() {
        if (mode !== "folder" || cur === "/") { if (mode !== "folder") go(cur); return }
        if (cur === "admin:///") return
        let p = cur.replace(/\/[^\/]*$/, "") || "/"
        if (p === "admin://") p = "admin:///"
        const was = cur
        go(p)
        pendingSelect = was
    }
    function search(text) {
        searchFor = text
        goMode("search")
    }

    // ---------------------------------------------------------------- selection
    function clearSel() { sel = ({}); selN = 0; anchorIdx = -1 }
    function isSel(path) { return sel[path] === true }
    function selectOnly(i) {
        const e = at(i); if (!e) return
        const s = {}; s[e.path] = true
        sel = s; selN = 1; anchorIdx = i
        view_.cur.currentIndex = i
    }
    function toggle(i) {
        const e = at(i); if (!e) return
        const s = Object.assign({}, sel)
        if (s[e.path]) delete s[e.path]; else s[e.path] = true
        sel = s; selN = Object.keys(s).length; anchorIdx = i
        view_.cur.currentIndex = i
    }
    function range(i, add) {
        if (anchorIdx < 0) { selectOnly(i); return }
        const s = add ? Object.assign({}, sel) : {}
        const a = Math.min(anchorIdx, i), b = Math.max(anchorIdx, i)
        for (let k = a; k <= b; k++) { const e = at(k); if (e) s[e.path] = true }
        sel = s; selN = Object.keys(s).length
        view_.cur.currentIndex = i
    }
    function selectRange(a, b, add, base) {
        const s = add ? Object.assign({}, base) : {}
        for (let k = Math.max(0, a); k <= Math.min(count - 1, b); k++) { const e = at(k); if (e) s[e.path] = true }
        sel = s; selN = Object.keys(s).length
    }
    function selectSet(idx, add, base) {
        const s = add ? Object.assign({}, base) : {}
        for (let k = 0; k < idx.length; k++) { const e = at(idx[k]); if (e) s[e.path] = true }
        sel = s; selN = Object.keys(s).length
    }
    function selectAll() {
        const s = {}
        for (let i = 0; i < count; i++) { const e = at(i); if (e) s[e.path] = true }
        sel = s; selN = Object.keys(s).length
    }
    function selected() {
        const l = []
        for (let i = 0; i < count && l.length < selN; i++) { const e = at(i); if (e && sel[e.path]) l.push(e) }
        return l
    }
    // the symbol on a folder of yours (Downloads, Music ...)
    readonly property var symbols: {
        const m = {}
        const d = places.dirs || []
        for (let i = 0; i < d.length; i++) m[d[i].path] = d[i].icon
        return m
    }
    function selPaths() { return selected().map(function(e) { return e.path }) }
    // what the details pane and Quick look show: the one you clicked last
    readonly property var focusE: { const _ = sel; const r = selN; return selN === 1 ? (selected()[0] || null) : null }
    function selSize() { let t = 0; const l = selected(); for (let i = 0; i < l.length; i++) if (!l[i].dir) t += Number(l[i].size) || 0; return t }

    // ---------------------------------------------------------------- doing things
    function openE(e, newWin) {
        if (!e) return
        if (e.dir) { if (newWin) Sys.app("files", [e.path]); else if (mode === "trash") return; else go(e.path); return }
        if (pick === "open") { choose([e.path]); return }
        if (pick === "save") { pickField.text = e.name; return }
        if (pick !== "") return
        if (mode === "trash") { quick.show(e); return }
        Sys.open(e.path)
    }
    function openSel() {
        const l = selected()
        if (l.length === 1) { openE(l[0]); return }
        const dirs = l.filter(function(e) { return e.dir })
        if (dirs.length === l.length && dirs.length > 0) { go(dirs[0].path); for (let i = 1; i < dirs.length && i < 8; i++) Sys.app("files", [dirs[i].path]); return }
        const files = l.filter(function(e) { return !e.dir })
        const pics = files.filter(function(e) { return Theme.kind(e.name) === "image" })
        if (pics.length === files.length && pics.length > 1) { Sys.app("photos", [pics[0].path]); return }
        const media = files.filter(function(e) { const k = Theme.kind(e.name); return k === "audio" || k === "video" })
        if (media.length === files.length && media.length > 1) { Sys.app("player", media.map(function(e) { return e.path })); return }
        for (let i = 0; i < files.length && i < 12; i++) Sys.open(files[i].path)
    }
    function busy(text) { Ui.progress(text, -1) }
    function done(r, okText) {
        Ui.progress("", 1)
        if (adminHere) Qt.callLater(loadAdmin)      // no folder watcher there: listed again after a change
        if (!r) { Ui.snack("Something went wrong"); return false }
        if (r.error && r.error !== "") { Ui.snack(r.error); return false }
        if (okText) Ui.snack(okText)
        return true
    }
    function plural(n, one, many) { return n + " " + (n === 1 ? one : many) }
    function trashSel() {
        const ps = selPaths(); if (ps.length === 0) return
        if (mode === "trash" || adminHere) { deleteSel(); return }      // no trash as administrator
        Sys.run(["trash"].concat(ps), function(r) {
            if (!r) return
            if ((r.names || []).length > 0) files.pushUndo({ kind: "trash", names: r.names })
            if (r.error) Ui.snack(r.error)
            else Ui.snack(plural(r.n, "item", "items") + " moved to the trash", "Undo", files.undo)
            files.loadPlaces()
        })
        clearSel()
    }

    // ---------------------------------------------------------------- tabs (Ctrl+T, Ctrl+W, Ctrl+Tab)
    // One view; each tab keeps its place (folder or Trash, Recent ...) and its Back / Forward. The strip shows from two.
    property var tabs: []
    property int tabIdx: 0
    function tabState() { return { cur: cur, mode: mode, hist: hist, fwd: fwd, searchFor: searchFor } }
    function tabName(t) {
        if (!t) return ""
        const m = t.mode
        return m === "trash" ? "Trash" : (m === "recent" ? "Recent" : (m === "starred" ? "Starred" : (m === "search" ? "Search"
               : (t.cur === Theme.home ? "Home" : (t.cur === "/" ? "Computer" : t.cur.replace(/^.*\//, ""))))))
    }
    function saveTab() {
        const l = tabs.length ? tabs.slice() : [tabState()]
        l[tabIdx] = tabState()
        tabs = l
    }
    function loadTab(t) {
        clearSel()
        if (t.mode === "folder") { cur = ""; go(t.cur, true) }      // go() skips the folder it is in
        else { cur = t.cur; searchFor = t.searchFor || ""; goMode(t.mode, true) }
        hist = t.hist || []; fwd = t.fwd || []
    }
    function newTab(path) {
        saveTab()
        tabs = tabs.concat([{ cur: path || cur, mode: "folder", hist: [], fwd: [] }])
        tabIdx = tabs.length - 1
        loadTab(tabs[tabIdx])
    }
    function switchTab(i) {
        if (tabs.length < 2 || i === tabIdx) return
        saveTab()
        tabIdx = (i + tabs.length) % tabs.length
        loadTab(tabs[tabIdx])
    }
    function closeTab(i) {
        if (tabs.length < 2) { Qt.quit(); return }
        saveTab()
        const l = tabs.slice(); l.splice(i, 1)
        const was = tabIdx
        tabs = l
        tabIdx = Math.min(i < was ? was - 1 : was, l.length - 1)
        if (i === was || tabIdx !== was) loadTab(tabs[tabIdx])
        if (tabs.length === 1) tabs = []
    }

    // ---------------------------------------------------------------- undo / redo (Ctrl+Z, Ctrl+Shift+Z)
    // Each record says how to go back: renames and moves are moved back (never over a file that is there), copies and
    // new files go to the trash (so even an undo loses nothing), the trash gives back. A replaced file cannot come back.
    property var undoStack: []
    property var redoStack: []
    function pushUndo(rec) {
        if (!rec || (rec.pairs && rec.pairs.length === 0) || adminHere) return       // undo works on plain folders only
        undoStack = undoStack.concat([rec]).slice(-50)
        redoStack = []
    }
    function flip(pairs) { return pairs.map(function(p) { return [p[1], p[0]] }) }
    function refresh() { loadPlaces(); if (model !== fm) reloadList() }
    function undo() { step(true) }
    function redo() { step(false) }
    function step(back) {
        const from = back ? undoStack : redoStack
        if (from.length === 0) { Ui.snack(back ? "Nothing to undo" : "Nothing to redo"); return }
        const rec = from[from.length - 1]
        if (back) undoStack = undoStack.slice(0, -1); else redoStack = redoStack.slice(0, -1)
        const keep = function(r2) {
            if (back) redoStack = redoStack.concat([r2]).slice(-50); else undoStack = undoStack.concat([r2]).slice(-50)
            files.refresh()
        }
        const word = back ? "Undone" : "Done again"
        if (rec.kind === "renames" || rec.kind === "move") {
            const ps = back ? flip(rec.pairs) : rec.pairs
            Sys.run(["move-pairs", JSON.stringify(ps)], function(r) {
                if (files.done(r, word + ": " + (rec.kind === "move" ? "moved" : "renamed") + " " + files.plural(ps.length, "item", "items")) || (r && r.pairs && r.pairs.length))
                    keep(rec)
            })
        } else if (rec.kind === "copy" || rec.kind === "new") {
            if (back) {
                const made = rec.kind === "new" ? [rec.path] : rec.pairs.map(function(p) { return p[1] })
                Sys.run(["trash"].concat(made), function(r) {
                    if (files.done(r, word + ": the " + (rec.kind === "new" ? "new item" : "copy") + " is in the trash")) keep(Object.assign({}, rec, { names: r.names || [] }))
                })
            } else {
                Sys.run(["restore"].concat(rec.names || []), function(r) { if (files.done(r, word)) keep(rec) })
            }
        } else if (rec.kind === "trash") {
            if (back) Sys.run(["restore"].concat(rec.names), function(r) { if (files.done(r, word + ": " + files.plural(r.n, "item", "items") + " put back")) keep(Object.assign({}, rec, { paths: r.paths || [] })) })
            else Sys.run(["trash"].concat(rec.paths || []), function(r) { if (files.done(r, word + ": in the trash again")) keep({ kind: "trash", names: r.names || [] }) })
        }
    }
    function deleteSel() {
        const l = selected(); if (l.length === 0) return
        Ui.ask({ icon: "delete_forever", danger: true, title: l.length === 1 ? "Delete “" + l[0].name + "” forever?" : "Delete " + l.length + " items forever?",
                 text: "They do not go to the trash: you cannot get them back.", ok: "Delete",
                 onOk: function() { Sys.run(["delete"].concat(l.map(function(e) { return e.path })), function(r) { files.done(r); files.loadPlaces(); if (files.mode === "trash") files.reloadList() }) } })
    }
    function restoreSel() {
        const l = selected(); if (l.length === 0) return
        Sys.run(["restore"].concat(l.map(function(e) { return e.trashName })), function(r) { if (files.done(r, plural(r ? r.n : 0, "item", "items") + " put back")) { files.reloadList(); files.loadPlaces() } })
    }
    function emptyTrash() {
        Ui.ask({ icon: "delete_forever", danger: true, title: "Empty the trash?", text: "Everything in it is deleted forever.", ok: "Empty",
                 onOk: function() { Sys.run(["empty-trash"], function(r) { files.done(r, "The trash is empty"); files.loadPlaces(); if (files.mode === "trash") files.reloadList() }) } })
    }
    function clip(op) {
        const ps = selPaths(); if (ps.length === 0) return
        Sys.run(["clip", op].concat(ps), function(r) {
            if (!r) return
            const s = {}; if (op === "cut") for (let i = 0; i < ps.length; i++) s[ps[i]] = true
            files.cutSet = s
            Ui.snack(plural(ps.length, "item", "items") + (op === "cut" ? " cut: paste them where they should go" : " copied"))
        })
    }
    // what is there already with the same names: Replace, Keep both (a "name (2)") or Skip; then run(policy)
    function withConflicts(ask, run) {
        Sys.run(ask, function(r) {
            const n = r && r.names ? r.names : []
            if (n.length === 0) { run("keep"); return }
            Ui.ask({ icon: "content_copy", danger: true,
                     title: n.length === 1 ? "“" + n[0] + "” is already here" : n.length + " items with these names are already here",
                     text: n.length === 1 ? "Replace it with the new one, keep both, or skip it?" : "Replace them with the new ones, keep both, or skip them?",
                     ok: "Replace", onOk: function() { run("replace") },
                     alts: [{ text: "Keep both", fn: function() { run("keep") } }, { text: "Skip", fn: function() { run("skip") } }] })
        })
    }
    // a copy or a move with its progress, and Cancel (the item being copied is taken away again)
    // ---------------------------------------------------------------- operations (the card at the bottom)
    // Several run at once, each with its progress, Pause (the process is stopped, SIGSTOP) and Cancel.
    property var ops: []            // [{ id, text, p, paused, stopping, job }]
    property int opSeq: 0
    function setOp(id, f) { ops = ops.map(function(o) { return o.id === id ? Object.assign({}, o, f) : o }) }
    function opOf(id) { for (let i = 0; i < ops.length; i++) if (ops[i].id === id) return ops[i]; return null }
    function pauseOp(o) {
        if (!o.job || !o.job.processId) return
        Quickshell.execDetached(["kill", o.paused ? "-CONT" : "-STOP", String(o.job.processId)])
        setOp(o.id, { paused: !o.paused })
    }
    function cancelOp(o) {
        if (!o.job) return
        setOp(o.id, { stopping: true })
        if (o.paused && o.job.processId) Quickshell.execDetached(["kill", "-CONT", String(o.job.processId)])   // a stopped process cannot end
        o.job.running = false
    }
    function runJob(args, text, after, env) {
        const id = ++opSeq
        const job = Sys.run(args, function(r) {
            const o = files.opOf(id)
            files.ops = files.ops.filter(function(x) { return x.id !== id })
            // stopped: its last answer can be lost with the process, it still was a cancel
            if ((r && r.cancelled) || (!r && o && o.stopping)) { Ui.snack("Cancelled: nothing half-made was left"); if (after) after(r); return }
            files.done(r)
            if (r && r.pairs && r.pairs.length > 0) files.pushUndo({ kind: r.op === "move" ? "move" : "copy", pairs: r.pairs })
            if (r && r.picture) { files.pushUndo({ kind: "new", path: r.picture }); Ui.snack("The picture from the clipboard is saved here") }
            if (r && r.replaced && r.ok) Ui.snack("Done. A replaced file cannot be undone")
            if (after) after(r)
        }, function(p) { files.setOp(id, { p: p }) }, env)
        ops = ops.concat([{ id: id, text: text, p: -1, paused: false, stopping: false, job: job }])
    }
    function paste(dest) {
        if (mode !== "folder" && !dest) return
        const d = dest || cur
        withConflicts(["paste-conflicts", d], function(pol) {
            runJob(["paste", "--on-conflict=" + pol, d], "Pasting …", function(r) {
                if (r && r.made && r.made.length > 0) { files.cutSet = ({}); if (d === files.cur) files.pendingSelect = r.made[0] }
            })
        })
    }
    function dropInto(dest, drop) {
        if (!drop.hasUrls) return
        const ps = []
        for (let i = 0; i < drop.urls.length; i++) {
            const u = String(drop.urls[i])
            if (u.indexOf("file://") === 0) ps.push(decodeURIComponent(u.substring(7)))
        }
        if (ps.length === 0) return
        drop.acceptProposedAction()
        if (dest === places.trashPath) { Sys.run(["trash"].concat(ps), function(r) { files.done(r); files.loadPlaces() }); return }
        // Ctrl copies, Shift moves; else on the same drive it moves and onto another one it copies (as Nautilus does)
        const forced = (drop.keys & Qt.ControlModifier) ? "copy" : ((drop.keys & Qt.ShiftModifier) ? "move" : "")
        const go = function(op) {
            withConflicts(["conflicts", dest].concat(ps), function(pol) {
                runJob([op, "--on-conflict=" + pol, dest].concat(ps), op === "copy" ? "Copying …" : "Moving …")
            })
        }
        if (forced) go(forced)
        else Sys.run(["drop-op", dest].concat(ps), function(r) { go(r && r.op === "move" ? "move" : "copy") })
    }
    function newFolder() {
        if (mode !== "folder") return
        Ui.ask({ title: "New folder", field: "New folder", ok: "Make",
                 onOk: function(v) { Sys.run(["mkdir", files.cur, v.trim()], function(r) { if (files.done(r)) { files.pendingSelect = r.path; files.pushUndo({ kind: "new", path: r.path }) } }) } })
    }
    function newFile() {
        if (mode !== "folder") return
        Ui.ask({ title: "New file", field: "New file.txt", select: [0, 8], ok: "Make",
                 onOk: function(v) { Sys.run(["newfile", files.cur, v.trim()], function(r) { if (files.done(r)) { files.pendingSelect = r.path; files.pushUndo({ kind: "new", path: r.path }) } }) } })
    }
    function renameSel() {
        const l = selected(); if (l.length === 0 || mode === "trash") return
        if (l.length > 1) { renameMany(l); return }
        const e = l[0]
        const dot = e.dir ? -1 : e.name.lastIndexOf(".")
        Ui.ask({ title: "Rename", field: e.name, select: [0, dot > 0 ? dot : e.name.length], ok: "Rename",
                 onOk: function(v) { if (v === e.name) return; Sys.run(["rename", e.path, v.trim()], function(r) {
                     if (files.done(r)) { files.pendingSelect = r.path; files.pushUndo({ kind: "renames", pairs: [[e.path, r.path]] }) } }) } })
    }
    // several at once: "Photo #" numbers them (each keeps its extension), "old -> new" replaces in every name
    function renameMany(l) {
        Ui.ask({ title: "Rename " + l.length + " items", field: "File #", select: [0, 4], ok: "Rename",
                 text: "“Photo #” numbers them in the order shown and keeps each extension. “old -> new” replaces that part of every name.",
                 onOk: function(v) {
                     Sys.run(["rename-many", v].concat(l.map(function(e) { return e.path })), function(r) {
                         if (files.done(r, r && r.n ? files.plural(r.n, "item", "items") + " renamed" : "")) files.pushUndo({ kind: "renames", pairs: r.pairs || [] })
                     })
                 } })
    }
    function compressSel() {
        const l = selected(); if (l.length === 0) return
        const base = l.length === 1 ? l[0].name.replace(/\.[^.\/]*$/, "") : "Archive"
        const paths = l.map(function(e) { return e.path })
        const run = function(name, pw) {
            const out = files.cur.replace(/\/$/, "") + "/" + name.trim()
            files.runJob(["compress", out].concat(paths), "Compressing " + name.trim(), function(r) { if (r && r.ok) files.pendingSelect = r.path },
                         pw ? { RICE_ARCHIVE_PW: pw } : undefined)
        }
        Ui.ask({ title: "Compress", text: plural(l.length, "item", "items") + " into one file. The ending picks the kind: .zip, .7z, .tar.gz, .tar.xz, .tar.zst",
                 field: base + ".zip", select: [0, base.length], ok: "Compress", onOk: function(v) { run(v) },
                 alts: [{ text: "With a password …", fn: function() {
                     // the name typed so far is kept; only .zip and .7z can be locked
                     const v = Ui.lastField()
                     if (!/\.(zip|7z)$/i.test(v.trim())) { Ui.snack("Only .zip and .7z can have a password"); return }
                     Ui.ask({ icon: "lock", title: "Password for " + v.trim(), text: ".7z also hides the names inside. Keep the password: without it nothing comes out.",
                              field: "", secret: true, ok: "Compress", onOk: function(pw) { run(v, pw) } })
                 } }] })
    }
    function extractE(e) {
        runJob(["extract", e.path], "Extracting " + e.name, function(r) { if (r && r.ok) files.pendingSelect = r.path })
    }
    function star(e, on) {
        const l = starred.filter(function(p) { return p !== e.path })
        if (on) l.unshift(e.path)
        starred = l
        savePrefs()
        if (mode === "starred") reloadList()
        Ui.snack(on ? "Starred: it is in Starred on the left" : "Not starred any more")
    }
    function mark(p) {
        Sys.sh('f="$HOME/.config/gtk-3.0/bookmarks"; mkdir -p "$(dirname "$f")"; u="file://$(python3 -c "import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))" "$1")"; grep -qxF "$u" "$f" 2>/dev/null || echo "$u" >> "$f"', [p])
        Ui.snack("Bookmarked: it is on the left now")
        bmT.restart()
    }
    function unmark(p) {
        Sys.sh('f="$HOME/.config/gtk-3.0/bookmarks"; u="file://$(python3 -c "import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))" "$1")"; [ -f "$f" ] && grep -vF -e "$u" "$f" > "$f.tmp"; mv -f "$f.tmp" "$f"', [p])
        bmT.restart()
    }
    Timer { id: bmT; interval: 400; onTriggered: files.loadPlaces() }
    // a drive that is not mounted yet (a USB stick, a phone): mounted through gvfs, then opened
    function mountDev(d) {
        if (d.mounted) { go(d.path); return }
        busy("Opening " + d.name + " …")
        Sys.run(["mount-dev", d.key], function(r) { if (files.done(r)) { files.loadPlaces(); files.go(r.path) } })
    }
    // a network folder: smb://, sftp://, ftp://, dav://. One that asks for a password opens a terminal for it
    function connectServer() {
        Ui.ask({ icon: "lan", title: "Connect to a server", text: "smb://computer/share, sftp://user@host/folder, ftp://, dav:// ...",
                 field: "smb://", ok: "Connect", onOk: function(v) {
            const u = v.trim()
            busy("Connecting …")
            Sys.run(["connect", u], function(r) {
                Ui.progress("", 1)
                if (r && r.ok) { files.loadPlaces(); if (r.path) files.go(r.path); return }
                if (r && r.password) {
                    Ui.snack("It wants a password: type it in the terminal, then it shows up under Devices")
                    Sys.sh('exec "$HOME/.local/bin/rice-term" -e gio mount "$1"', [u])
                    bmT.restart()
                    return
                }
                Ui.snack(r && r.error ? r.error : "It could not be opened")
            })
        } })
    }
    // Safely remove: unmounted, then the drive powered off (a disk image is let go)
    function ejectDrive(p) {
        if (cur.indexOf(p) === 0) go(Theme.home)
        busy("Getting it ready to unplug …")
        Sys.run(["eject", p], function(r) { if (files.done(r, "It can be unplugged now")) files.loadPlaces(); else files.loadPlaces() })
    }
    // an .iso or .img opened as a drive (read only); Safely remove lets it go
    function mountImage(e) {
        busy("Opening " + e.name + " …")
        Sys.run(["mount-image", e.path], function(r) { if (files.done(r)) { files.loadPlaces(); files.go(r.path) } })
    }
    function unmount(p) {
        Sys.sh('d="$(findmnt -no SOURCE --target "$1")"; udisksctl unmount -b "$d" >/dev/null 2>&1 || gio mount -u "$1" >/dev/null 2>&1 || notify-send "Files" "It could not be unmounted (is something still using it?)"', [p])
        if (cur.indexOf(p) === 0) go(Theme.home)
        bmT.restart()
    }
    function wallpaper(e) {
        Sys.sh('exec bash "$HOME/.config/quickshell/hyprquickpaper/commands.sh" "$1"', [e.path])
        Ui.snack("Wallpaper set: the colors follow it")
    }
    function terminalHere(p) { Sys.sh('cd "$1" && exec "$HOME/.local/bin/rice-term"', [p || cur]) }
    function copyPaths() { const ps = selPaths(); Quickshell.execDetached(["wl-copy", ps.length > 0 ? ps.join("\n") : cur]); Ui.snack(ps.length > 1 ? "Paths copied" : "Path copied") }
    function openWith(e) {
        Sys.run(["apps", e.path], function(r) {
            if (!r) return
            const items = (r.apps || []).map(function(a) {
                return { icon: a.default ? "check_circle" : "apps", text: a.name, act: function() { Sys.run(["launch", a.file, e.path]) } }
            })
            if (items.length === 0) items.push({ icon: "block", text: "No app opens " + r.mime, enabled: false })
            items.push({ sep: true })
            items.push({ icon: "star", text: "Choose the default …", enabled: (r.apps || []).length > 0, act: function() {
                Ui.menu((r.apps || []).map(function(a) { return { icon: a.default ? "check_circle" : "radio_button_unchecked", text: a.name,
                    act: function() { Sys.run(["default", a.id, e.path], function(x) { if (files.done(x)) Ui.snack(a.name + " opens " + x.mime + " now") }) } } }), null, files.mx, files.my)
            } })
            Ui.menu(items, null, files.mx, files.my)
        })
    }

    // the menu of a file (or of the selection), or of the folder itself
    function itemMenu(e) {
        const l = selected(), one = l.length === 1, k = Theme.kind(e.name, e.dir)
        if (mode === "trash") return [
            { icon: "restore_from_trash", text: "Put back", act: restoreSel },
            { icon: "visibility", text: "Quick look", key: "Space", enabled: one && !e.dir, act: function() { quick.show(e) } },
            { sep: true },
            { icon: "delete_forever", text: "Delete forever", danger: true, act: deleteSel }]
        const isStar = starred.indexOf(e.path) >= 0
        return [
            { icon: "open_in_new", text: one && e.dir ? "Open" : "Open", key: "Enter", act: openSel },
            one && e.dir ? { icon: "tab", text: "Open in a new tab", key: "Middle click", act: function() { files.newTab(e.path) } } : null,
            one && e.dir ? { icon: "open_in_new", text: "Open in a new window", act: function() { Sys.app("files", [e.path]) } } : null,
            one && e.dir && !adminHere ? { icon: "admin_panel_settings", text: "Open as administrator", act: function() { files.openAdmin(e.path) } } : null,
            one && !e.dir ? { icon: "apps", text: "Open with …", act: function() { files.openWith(e) } } : null,
            one && k === "image" ? { icon: "photo_library", text: "Open in Photos", act: function() { Sys.app("photos", [e.path]) } } : null,
            (k === "audio" || k === "video") ? { icon: "play_circle", text: "Play in Player", act: function() { Sys.app("player", l.map(function(x) { return x.path })) } } : null,
            one && !e.dir ? { icon: "visibility", text: "Quick look", key: "Space", act: function() { quick.show(e) } } : null,
            { sep: true },
            { icon: "content_cut", text: "Cut", key: "Ctrl+X", act: function() { files.clip("cut") } },
            { icon: "content_copy", text: "Copy", key: "Ctrl+C", act: function() { files.clip("copy") } },
            one && e.dir ? { icon: "content_paste", text: "Paste into it", act: function() { files.paste(e.path) } } : null,
            { icon: "edit", text: one ? "Rename" : "Rename them …", key: "F2", act: renameSel },
            { sep: true },
            one && /\.(iso|img)$/i.test(e.name) ? { icon: "album", text: "Open as a drive", act: function() { files.mountImage(e) } } : null,
            one && k === "archive" ? { icon: "unarchive", text: "Extract here", act: function() { files.extractE(e) } } : null,
            { icon: "folder_zip", text: "Compress …", act: compressSel },
            one && k === "image" ? { icon: "wallpaper", text: "Set as wallpaper", act: function() { files.wallpaper(e) } } : null,
            one ? { icon: isStar ? "star_rate" : "star", text: isStar ? "Not starred" : "Star", act: function() { files.star(e, !isStar) } } : null,
            one && e.dir ? { icon: "bookmark_add", text: "Bookmark", act: function() { files.mark(e.path) } } : null,
            one && e.dir ? { icon: "terminal", text: "Open a terminal here", act: function() { files.terminalHere(e.path) } } : null,
            { icon: "link", text: l.length > 1 ? "Copy the paths" : "Copy the path", act: copyPaths },
            { sep: true },
            { icon: "info", text: "Details", act: function() { files.details = true } },
            { icon: "delete", text: "Move to the trash", key: "Delete", danger: true, act: trashSel }]
    }
    // the Menu key (or Shift + F10): the menu of the chosen file, next to it
    function keyMenu() {
        const v = view_.cur, it = v.currentItem
        if (it) { const p = it.mapToItem(files, it.width / 2, it.height / 2); mx = p.x; my = p.y } else { mx = width / 2; my = height / 3 }
        Ui.menu(focusE ? itemMenu(focusE) : folderMenu(), null, mx, my)
    }
    function folderMenu() {
        if (mode === "trash") return [{ icon: "delete_forever", text: "Empty the trash", danger: true, enabled: places.trash > 0, act: emptyTrash }]
        if (mode !== "folder") return [{ icon: "select_all", text: "Select all", key: "Ctrl+A", act: selectAll }]
        return [
            { icon: "create_new_folder", text: "New folder", key: "Ctrl+Shift+N", act: newFolder },
            { icon: "note_add", text: "New file", act: newFile }].concat(tplItems()).concat([
            { icon: "content_paste", text: "Paste", key: "Ctrl+V", act: function() { files.paste() } },
            { sep: true },
            { icon: "select_all", text: "Select all", key: "Ctrl+A", act: selectAll },
            { icon: hidden ? "visibility_off" : "visibility", text: hidden ? "Hide hidden files" : "Show hidden files", key: "Ctrl+H", act: function() { files.hidden = !files.hidden } },
            { icon: "terminal", text: "Open a terminal here", act: function() { files.terminalHere() } },
            adminHere ? null : { icon: "admin_panel_settings", text: "Open as administrator", act: function() { files.openAdmin(files.cur) } },
            { icon: "bookmark_add", text: "Bookmark this folder", act: function() { files.mark(files.cur) } },
            { icon: "link", text: "Copy the path", act: function() { Quickshell.execDetached(["wl-copy", files.cur]); Ui.snack("Path copied") } }])
    }
    function sortMenu(src) {
        function it(k, icon, text) { return { icon: files.sortBy === k ? "check" : icon, text: text, act: function() { files.sortBy = k } } }
        Ui.menu([it("name", "sort_by_alpha", "Name"), it("date", "schedule", "Modified"), it("size", "straighten", "Size"), it("type", "category", "Type"),
                 { sep: true },
                 { icon: files.rev ? "arrow_upward" : "arrow_downward", text: files.rev ? "Reversed" : "In order", act: function() { files.rev = !files.rev } },
                 { icon: files.hidden ? "check_box" : "check_box_outline_blank", text: "Hidden files", key: "Ctrl+H", act: function() { files.hidden = !files.hidden } }], src, 0, src.height)
    }
    function listNow() { const l = []; for (let i = 0; i < lm.count; i++) l.push(lm.get(i)); return l }

    // ---------------------------------------------------------------- the keyboard
    Keys.onPressed: function(k) { keys(k) }
    function keys(k) {
        if (Ui.busy() || quick.open) return
        const ctrl = k.modifiers & Qt.ControlModifier, shift = k.modifiers & Qt.ShiftModifier, alt = k.modifiers & Qt.AltModifier
        const v = view_.cur
        const cols = view === "grid" ? Math.max(1, view_.cols) : 1
        function move(d) {
            if (count === 0) return
            let i = v.currentIndex < 0 ? 0 : Math.max(0, Math.min(count - 1, v.currentIndex + d))
            if (shift) range(i, false); else selectOnly(i)
            v.positionViewAtIndex(i, GridView.Contain)
        }
        if (alt && k.key === Qt.Key_Left) { goBack(); k.accepted = true }
        else if (alt && k.key === Qt.Key_Right) { goFwd(); k.accepted = true }
        else if ((alt && k.key === Qt.Key_Up) || k.key === Qt.Key_Backspace) { up(); k.accepted = true }
        else if (alt && k.key === Qt.Key_Return) { details = !details; k.accepted = true }
        else if (k.key === Qt.Key_Left) { move(-1); k.accepted = true }
        else if (k.key === Qt.Key_Right) { move(1); k.accepted = true }
        else if (k.key === Qt.Key_Up) { move(-cols); k.accepted = true }
        else if (k.key === Qt.Key_Down) { move(cols); k.accepted = true }
        else if (k.key === Qt.Key_Home) { move(-count); k.accepted = true }
        else if (k.key === Qt.Key_End) { move(count); k.accepted = true }
        else if (k.key === Qt.Key_Return || k.key === Qt.Key_Enter) { openSel(); k.accepted = true }
        else if (k.key === Qt.Key_Space && selN === 1) { quick.show(focusE); k.accepted = true }
        else if (k.key === Qt.Key_Delete) { if (shift) deleteSel(); else trashSel(); k.accepted = true }
        else if (k.key === Qt.Key_F2) { renameSel(); k.accepted = true }
        else if (k.key === Qt.Key_Menu || (shift && k.key === Qt.Key_F10)) { keyMenu(); k.accepted = true }
        else if (k.key === Qt.Key_F5) { if (model === fm) { const c = cur; cur = ""; cur = c } else reloadList(); loadPlaces(); k.accepted = true }
        else if (k.key === Qt.Key_Escape) { if (query !== "" || bar.searching) bar.closeSearch(); else clearSel(); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_T) { newTab(mode === "folder" ? cur : Theme.home); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_W) { closeTab(tabIdx); k.accepted = true }
        else if (ctrl && (k.key === Qt.Key_Tab || k.key === Qt.Key_PageDown)) { switchTab(tabIdx + 1); k.accepted = true }
        else if (ctrl && (k.key === Qt.Key_Backtab || k.key === Qt.Key_PageUp)) { switchTab(tabIdx - 1); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_Z) { if (shift) redo(); else undo(); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_Y) { redo(); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_A) { selectAll(); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_C) { clip("copy"); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_X) { clip("cut"); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_V) { paste(); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_H) { hidden = !hidden; k.accepted = true }
        else if (ctrl && k.key === Qt.Key_L) { bar.editPath(); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_F) { bar.openSearch(""); k.accepted = true }
        else if (ctrl && shift && k.key === Qt.Key_N) { newFolder(); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_N) { Sys.app("files", [cur]); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_1) { view = "grid"; k.accepted = true }
        else if (ctrl && k.key === Qt.Key_2) { view = "list"; k.accepted = true }
        else if (ctrl && (k.key === Qt.Key_Plus || k.key === Qt.Key_Equal)) { zoom = Math.min(220, zoom + 16); k.accepted = true }
        else if (ctrl && k.key === Qt.Key_Minus) { zoom = Math.max(72, zoom - 16); k.accepted = true }
        else if (!ctrl && !alt && k.text !== "" && k.text.charCodeAt(0) > 32) { bar.openSearch(k.text); k.accepted = true }
    }

    // ---------------------------------------------------------------- the window
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        onClicked: function(m) { if (m.button === Qt.BackButton) files.goBack(); else files.goFwd() }
    }
    FilesSide { id: side; fa: files; rail: files.rail; anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom }

    Rectangle {
        id: pane
        anchors.left: side.right
        anchors.right: parent.right; anchors.rightMargin: 8
        anchors.top: parent.top; anchors.topMargin: 8
        anchors.bottom: parent.bottom; anchors.bottomMargin: 8
        radius: Theme.sq ? 0 : (Theme.rXL)
        color: Theme.surfaceLow
        clip: true

        // the tabs, from two on
        Item {
            id: tabStrip
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            height: files.tabs.length > 1 ? 46 : 0
            visible: height > 0
            clip: true
            Behavior on height { NumberAnimation { duration: Theme.d(220); easing.type: Easing.OutCubic } }
            ListView {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; anchors.topMargin: 8
                orientation: ListView.Horizontal
                spacing: 6
                model: files.tabs.length
                delegate: Rectangle {
                    required property int index
                    readonly property bool on: index === files.tabIdx
                    height: 32
                    width: Math.min(220, tl.implicitWidth + 56)
                    radius: Theme.sq ? 0 : 16
                    color: on ? Theme.secondaryContainer : (tm.containsMouse ? Theme.surfaceHigh : "transparent")
                    T { id: tl; x: 14; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 46; role: "label"
                        text: parent.on ? files.tabName(files.tabState()) : files.tabName(files.tabs[parent.index])
                        color: parent.on ? Theme.inkSecondaryC : Theme.inkVar }
                    MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: function(m) { if (m.button === Qt.MiddleButton) files.closeTab(parent.index); else files.switchTab(parent.index) } }
                    Ic { name: "close"; size: 16; color: parent.on ? Theme.inkSecondaryC : Theme.inkVar
                         anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                         MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: files.closeTab(parent.parent.index) } }
                }
            }
        }
        FilesBar { id: bar; fa: files; anchors.left: parent.left; anchors.right: parent.right; anchors.top: tabStrip.bottom }
        // as administrator: a red line under the toolbar, so it is never forgotten
        Rectangle { visible: files.adminHere; anchors.left: parent.left; anchors.right: parent.right; anchors.top: bar.bottom; height: 3; color: Theme.error; z: 4 }

        Item {
            id: body
            anchors.top: bar.bottom
            anchors.left: parent.left
            anchors.right: det.left
            anchors.bottom: status.top
            FilesView { id: view_; fa: files; anchors.fill: parent }
            // nothing here
            Column {
                anchors.centerIn: parent
                spacing: 12
                visible: files.count === 0 && !files.loading && (files.mode !== "folder" || fm.status === FolderListModel.Ready)
                opacity: visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 300 } }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 112; height: 112; radius: Theme.sq ? 0 : (40)
                    color: Theme.surfaceC
                    rotation: 8
                    Ic { anchors.centerIn: parent; rotation: -8; size: 52; color: Theme.primary
                         name: files.mode === "trash" ? "delete" : (files.mode === "search" || files.query !== "" ? "search_off" : (files.mode === "recent" ? "schedule" : (files.mode === "starred" ? "star" : "folder_open"))) }
                }
                T { anchors.horizontalCenter: parent.horizontalCenter; role: "title"
                    text: files.mode === "trash" ? "The trash is empty" : (files.mode === "search" || files.query !== "" ? "Nothing found" : (files.mode === "recent" ? "Nothing opened lately"
                          : (files.mode === "starred" ? "Nothing starred yet" : "This folder is empty"))) }
                T { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.inkVar
                    text: files.mode === "starred" ? "Right click a file or a folder > Star" : (files.mode === "search" || files.query !== "" ? "Try other words" : (files.mode === "folder" ? "Drop files here, or make something new" : "")) }
            }
            // busy
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 24
                width: 44; height: 44; radius: Theme.sq ? 0 : (22)
                color: Theme.surfaceHigh
                visible: files.loading
                Ic { anchors.centerIn: parent; name: "progress_activity"; color: Theme.primary
                     RotationAnimation on rotation { running: files.loading; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
            }
            Fab {
                id: fab
                anchors.right: parent.right; anchors.rightMargin: 20
                anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                visible: files.mode === "folder"
                icon: "add"
                text: "New"
                expanded: !view_.cur.moving && view_.cur.contentY - view_.cur.originY < 40
                onClicked: Ui.menu([{ icon: "create_new_folder", text: "New folder", act: files.newFolder }, { icon: "note_add", text: "New file", act: files.newFile }]
                                   .concat(files.tplItems()).concat([{ icon: "content_paste", text: "Paste", act: function() { files.paste() } }]), fab, 0, -8)
            }
        }
        // the operations card: what runs now (copying, moving, compressing ...)
        Rectangle {
            id: opsCard
            z: 5
            anchors.right: parent.right; anchors.rightMargin: 16
            anchors.bottom: status.top; anchors.bottomMargin: 8
            width: Math.min(380, parent.width - 32)
            height: opsCol.implicitHeight + 24
            radius: Theme.sq ? 0 : Theme.rL
            color: Theme.surfaceHighest
            visible: files.ops.length > 0
            Column {
                id: opsCol
                x: 16; y: 12; width: parent.width - 32
                spacing: 10
                Repeater {
                    model: files.ops
                    Item {
                        required property var modelData
                        width: opsCol.width; height: 46
                        T { text: modelData.text + (modelData.paused ? " (paused)" : ""); role: "label"; width: parent.width - 84; elide: Text.ElideMiddle }
                        T { visible: modelData.p >= 0; x: parent.width - 84 - implicitWidth - 4; text: Math.round(modelData.p * 100) + " %"; role: "small"; color: Theme.inkVar }
                        Rectangle {
                            y: 26; width: parent.width - 84; height: 6; radius: Theme.sq ? 0 : 3
                            color: Theme.alpha(Theme.primary, 0.18); clip: true
                            Rectangle { height: parent.height; radius: parent.radius; color: modelData.paused ? Theme.outline : Theme.primary
                                width: modelData.p >= 0 ? parent.width * modelData.p : parent.width * 0.3
                                Behavior on width { NumberAnimation { duration: 200 } } }
                        }
                        IconBtn { x: parent.width - 80; y: 3; icon: modelData.paused ? "play_arrow" : "pause"; tip: modelData.paused ? "Go on" : "Pause"
                                  onClicked: files.pauseOp(modelData) }
                        IconBtn { x: parent.width - 40; y: 3; icon: "close"; tip: "Cancel"; onClicked: files.cancelOp(modelData) }
                    }
                }
            }
        }
        FilesDetails {
            id: det
            fa: files
            anchors.top: bar.bottom
            anchors.bottom: status.top
            anchors.right: parent.right
            width: files.details && pane.width > 640 ? 296 : 0
            Behavior on width { NumberAnimation { duration: Theme.d(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emph } }
        }
        // the status line
        Item {
            id: status
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: files.pick !== "" ? 64 : 40
            // pick mode: the name to save as, Cancel and Open / Save
            Row {
                visible: files.pick !== ""
                anchors.left: parent.left; anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                T { visible: files.pick !== "save"; role: "label"; color: Theme.inkVar; anchors.verticalCenter: parent.verticalCenter
                    text: files.selN > 0 ? files.plural(files.selN, "item", "items") + " selected" : files.pickHead }
                Rectangle {
                    visible: files.pick === "save"
                    width: Math.min(420, pane.width - 320); height: 44
                    radius: Theme.sq ? 0 : 22
                    color: Theme.surfaceHigh
                    border.width: pickField.activeFocus ? 2 : 0; border.color: Theme.primary
                    TextInput {
                        id: pickField
                        anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 18
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Theme.font; font.pixelSize: 15
                        color: Theme.ink
                        selectionColor: Theme.alpha(Theme.primary, 0.4)
                        selectedTextColor: Theme.ink
                        selectByMouse: true
                        clip: true
                        text: Quickshell.env("RICE_PICK_NAME") || ""
                        onAccepted: files.pickOk()
                        Keys.onEscapePressed: files.forceActiveFocus()
                    }
                }
            }
            Row {
                visible: files.pick !== ""
                anchors.right: parent.right; anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Btn { kind: "text"; text: "Cancel"; onClicked: Qt.quit() }
                Btn { kind: "filled"; text: files.pickLabel; onClicked: files.pickOk()
                      enabledBtn: files.pick !== "open" || files.selected().some(function(e) { return !e.dir }) || files.selN === 1 }
            }
            T {
                visible: files.pick === ""
                x: 20; anchors.verticalCenter: parent.verticalCenter
                role: "small"; color: Theme.inkVar
                text: files.selN > 0 ? files.plural(files.selN, "item", "items") + " selected" + (files.selSize() > 0 ? " · " + Theme.size(files.selSize()) : "")
                      : files.plural(files.count, "item", "items") + (files.mode === "folder" ? "" : "")
            }
            Row {
                visible: files.pick === ""
                anchors.right: parent.right; anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Ic { name: "photo_size_select_small"; size: 16; color: Theme.inkVar; visible: files.view === "grid"; anchors.verticalCenter: parent.verticalCenter }
                Slider {
                    visible: files.view === "grid"
                    width: 110; height: 24; trackH: 6
                    value: (files.zoom - 72) / (220 - 72)
                    onMoved: function(v) { files.zoom = Math.round(72 + v * (220 - 72)) }
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
    QuickLook { id: quick; fa: files; anchors.fill: parent }
}
