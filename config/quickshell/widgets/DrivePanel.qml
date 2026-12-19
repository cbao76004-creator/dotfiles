// Google Drive (trang 3 của dynamic island, cỡ 426x341 = thẻ System). Island.qml nhúng nó.
// Backend: rclone, remote "gdrive:" (nút Connect tạo nó: rclone config create gdrive drive scope=drive).
//  - Danh sách lưu cache (drive-cache.json): mở là hiện ngay, rclone cập nhật ngầm phía sau.
//  - Nhấp thư mục: mở. Nhấp file: mở trên trình duyệt. Chuột phải: menu (mở bằng app, tải về,
//    link chia sẻ, đổi tên, cắt/dán, chuyển vào thùng rác...).
//  - Kéo thả file/thư mục vào island để upload vào thư mục đang xem.
//  - Ô tìm kiếm: gõ để lọc thư mục hiện tại, Enter để tìm trong cả Drive, Esc để xoá.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

Item {
    id: dg
    required property var s
    implicitWidth: 426                       // = thẻ System
    implicitHeight: 341
    signal closeRequested                    // nút thu gọn (Island.qml đóng island)

    readonly property string remote: "gdrive"
    readonly property string account: "you@example.com"
    readonly property string dlDir: Quickshell.env("HOME") + "/Downloads"
    readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/quickshell-widgets/drive"

    // ---------- Trạng thái ----------
    property string st: "checking"    // checking | norclone | disconnected | connecting | ready
    property string view: "drive"         // drive | starred | shared | trash
    property string path: ""              // thư mục đang xem (tương đối trong view)
    property var items: []
    property bool loading: false
    property string error: ""
    property string query: ""
    property bool searchMode: false       // đang hiện kết quả tìm trong cả Drive
    property int jobs: 0
    property string jobText: ""
    property string tip: ""
    property var quota: null
    property var cut: null               // item đã "Cắt", chờ dán
    property int listId: 0

    // ---------- Cache danh sách (view|path -> items), lưu ra đĩa ----------
    property var cache: ({})
    function ck(v, p) { return v + "|" + p }
    function revive(arr) { return arr.map(x => Object.assign({}, x, { time: x.time ? new Date(x.time) : null })) }
    FileView {
        id: cacheFile
        path: dg.s.stateDir + "/drive-cache.json"
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(text());
                const c = {};
                for (const k in j) c[k] = dg.revive(j[k]);
                dg.cache = Object.assign(c, dg.cache);
                if (dg.items.length === 0 && dg.cache[dg.ck(dg.view, dg.path)]) dg.items = dg.cache[dg.ck(dg.view, dg.path)];
            } catch (e) {}
        }
    }
    Timer { id: cacheSave; interval: 2000; onTriggered: cacheFile.setText(JSON.stringify(dg.cache)) }
    function store(v, p, arr) {
        const c = Object.assign({}, cache);
        c[ck(v, p)] = arr;
        cache = c;
        cacheSave.restart();
    }
    // Hiện ngay bản cache của thư mục (nếu có), sau đó tải mới
    function show(v, p) {
        view = v;
        path = p;
        query = "";
        searchMode = false;
        error = "";
        items = cache[ck(v, p)] ?? [];
        refresh();
    }

    readonly property var views: [
        { key: "drive", label: "My Drive", icon: "home_storage" },
        { key: "starred", label: "Starred", icon: "star" },
        { key: "shared", label: "Shared", icon: "folder_shared" },
        { key: "trash", label: "Trash", icon: "delete" }
    ]
    readonly property var shown: {
        const q = query.trim().toLowerCase();
        return (searchMode || q === "") ? items : items.filter(i => i.name.toLowerCase().includes(q));
    }

    // ---------- Chạy lệnh ----------
    // cb(exitCode, stdout, stderr) gọi khi tiến trình thoát và đã đọc hết stdout/stderr
    Component {
        id: procComp
        Process {
            id: pr
            property var cb: null
            property int code: -1
            property int pending: 3
            function step() {
                if (--pending > 0) return;
                if (cb) cb(code, out.text, err.text);
                pr.destroy();
            }
            stdout: StdioCollector { id: out; onStreamFinished: pr.step() }
            stderr: StdioCollector { id: err; onStreamFinished: pr.step() }
            onExited: c => { pr.code = c; pr.step(); }
        }
    }
    function run(cmd, cb) {
        const p = procComp.createObject(dg, { command: cmd, cb: cb ?? null });
        p.running = true;
    }
    function notify(title, body, urgent) {
        Quickshell.execDetached(["notify-send", "-a", "Google Drive", "-i", "folder-remote"]
            .concat(urgent ? ["-u", "critical"] : []).concat([title, body ?? ""]));
    }
    function lastLine(t) {
        const l = (t ?? "").trim().split("\n").filter(x => x !== "");
        return l.length ? l[l.length - 1].replace(/^.*?(ERROR|NOTICE)\s*:\s*/, "") : "";
    }
    // Lệnh dài (upload/download...): đếm số việc đang chạy, báo khi xong
    function job(label, cmd, okMsg, after) {
        jobs++;
        jobText = label;
        run(cmd, (code, o, e) => {
            jobs--;
            if (code === 0) { if (okMsg) notify(okMsg[0], okMsg[1]); if (after) after(o); }
            else notify(label + " failed", lastLine(e) || ("exit " + code), true);
            refresh();
        });
    }
    function ask(title, text, initial, cb) {
        run(["zenity", "--entry", "--title=" + title, "--text=" + text, "--entry-text=" + (initial ?? "")],
            (code, o) => { const v = o.trim(); if (code === 0 && v !== "") cb(v); });
    }
    function confirm(text, cb) {
        run(["zenity", "--question", "--title=Google Drive", "--text=" + text], code => { if (code === 0) cb(); });
    }

    // ---------- rclone ----------
    function rp(p) { return remote + ":" + p }
    function join(a, b) { return a ? a + "/" + b : b }
    function parentOf(p) { const i = p.lastIndexOf("/"); return i < 0 ? "" : p.slice(0, i) }
    function flags(v) {
        return v === "starred" ? ["--drive-starred-only"]
            : v === "shared" ? ["--drive-shared-with-me"]
            : v === "trash" ? ["--drive-trashed-only"] : [];
    }

    function check() {
        st = "checking";
        run(["sh", "-c", "command -v rclone >/dev/null || exit 127; rclone listremotes"], (code, o) => {
            if (code === 127) { st = "norclone"; return; }
            if (o.split("\n").map(x => x.trim()).includes(remote + ":")) {
                st = "ready";
                refresh();
                loadQuota();
            } else st = "disconnected";
        });
    }
    function connect() {
        st = "connecting";
        notify("Google Drive", "Đăng nhập bằng " + account + " trong trình duyệt vừa mở");
        run(["rclone", "config", "create", remote, "drive", "scope=drive"], (code, o, e) => {
            if (code === 0) { st = "ready"; show("drive", ""); loadQuota(); }
            else { st = "disconnected"; notify("Connect failed", lastLine(e), true); }
        });
    }
    function loadQuota() {
        run(["rclone", "about", rp(""), "--json"], (code, o) => {
            if (code !== 0) return;
            try { quota = JSON.parse(o) } catch (e) {}
        });
    }

    function parse(o, base) {
        const arr = JSON.parse(o);
        return arr.map(x => ({
            name: x.Name,
            full: join(base, x.Path),
            dir: x.IsDir,
            size: x.Size,
            mime: x.MimeType ?? "",
            time: x.ModTime ? new Date(x.ModTime) : null,
            id: x.ID ?? ""
        })).sort((a, b) => (b.dir - a.dir) || a.name.localeCompare(b.name));
    }
    function refresh() {
        if (st !== "ready") return;
        if (searchMode) { search(); return; }
        const id = ++listId;
        loading = true;
        error = "";
        const base = path, v = view;
        run(["rclone", "lsjson", rp(base)].concat(flags(v)), (code, o, e) => {
            if (id !== listId) return;
            loading = false;
            if (code !== 0) { if (items.length === 0) error = lastLine(e) || "rclone exit " + code; return; }
            try { items = parse(o, base); store(v, base, items); } catch (x) { if (items.length === 0) error = "Bad response"; }
        });
    }
    function search() {
        const term = query.trim().replace(/[\\*?\[\]{}]/g, "");
        if (term === "") { searchMode = false; refresh(); return; }
        const id = ++listId;
        searchMode = true;
        loading = true;
        error = "";
        const base = path;
        run(["rclone", "lsjson", "-R", "--fast-list", "--ignore-case", "--include", "*" + term + "*", rp(base)]
            .concat(flags(view)), (code, o, e) => {
            if (id !== listId) return;
            loading = false;
            if (code !== 0) { error = lastLine(e) || "rclone exit " + code; items = []; return; }
            try { items = parse(o, base) } catch (x) { error = "Bad response"; items = []; }
        });
    }
    function go(v, p) { show(v, p) }

    function webUrl(it) {
        if (view === "trash") return "https://drive.google.com/drive/trash";
        if (!it.id) return "https://drive.google.com/drive/my-drive";
        return it.dir ? "https://drive.google.com/drive/folders/" + it.id : "https://drive.google.com/open?id=" + it.id;
    }
    function openWeb(it) { Quickshell.execDetached(["xdg-open", webUrl(it)]) }
    function activate(it) {
        if (it.dir) show(view, it.full);
        else openWeb(it);
    }

    function openLocal(it) {
        const dest = cacheDir + "/" + it.name;
        job("Opening " + it.name, ["rclone", "copyto", rp(it.full), dest].concat(flags(view)), null,
            () => Quickshell.execDetached(["xdg-open", dest]));
    }
    function download(it) {
        const cmd = it.dir ? ["rclone", "copy", rp(it.full), dlDir + "/" + it.name]
                           : ["rclone", "copy", rp(it.full), dlDir];
        job("Downloading " + it.name, cmd.concat(flags(view)), ["Downloaded", it.name + " → ~/Downloads"]);
    }
    function shareLink(it) {
        job("Creating link", ["rclone", "link", rp(it.full)].concat(flags(view)), null, o => {
            const url = o.trim();
            Quickshell.execDetached(["wl-copy", url]);
            notify("Link copied", url);
        });
    }
    function rename(it) {
        ask("Rename", "New name:", it.name, n => {
            if (n === it.name || n.includes("/")) return;
            job("Renaming", ["rclone", "moveto", rp(it.full), rp(join(parentOf(it.full), n))].concat(flags(view)));
        });
    }
    function trash(it) {
        if (it.dir)
            confirm("Move folder \"" + it.name + "\" and everything in it to Trash?",
                () => job("Trashing " + it.name, ["rclone", "purge", rp(it.full)], ["Moved to Trash", it.name]));
        else
            job("Trashing " + it.name, ["rclone", "deletefile", rp(it.full)], ["Moved to Trash", it.name]);
    }
    function paste() {
        if (!cut) return;
        const c = cut;
        cut = null;
        job("Moving " + c.name, ["rclone", "moveto", rp(c.full), rp(join(path, c.name))], ["Moved", c.name]);
    }
    function newFolder() {
        ask("New folder", "Folder name:", "", n => {
            if (n.includes("/")) return;
            job("Creating folder", ["rclone", "mkdir", rp(join(path, n))].concat(flags(view)));
        });
    }
    // Upload: file vào thư mục đang xem, thư mục thì giữ nguyên tên
    function upload(files) {
        if (!files.length || view === "trash") return;
        // $1 = thư mục đích, $2 = cờ view (rỗng hoặc 1 cờ không dấu cách, nên để $fl không ngoặc kép), còn lại là file
        const sh = 'd="$1"; fl="$2"; shift 2; st=0; for f; do '
            + 'if [ -d "$f" ]; then rclone copy $fl "$f" "$d/$(basename "$f")" || st=1; '
            + 'else rclone copy $fl "$f" "$d" || st=1; fi; done; exit $st';
        job("Uploading " + files.length + " item(s)", ["sh", "-c", sh, "sh", rp(path), flags(view).join(" ")].concat(files),
            ["Uploaded", files.map(f => f.split("/").pop()).join(", ")]);
    }
    function dropUrls(urls) {
        const fs = [];
        for (let i = 0; i < urls.length; i++) {
            const u = urls[i].toString();
            if (u.startsWith("file://")) fs.push(decodeURIComponent(u.slice(7)));
        }
        upload(fs);
    }
    function pickUpload() {
        run(["zenity", "--file-selection", "--multiple", "--separator=\n", "--title=Upload to Google Drive"], (code, o) => {
            if (code === 0) upload(o.split("\n").filter(x => x !== ""));
        });
    }
    function emptyTrash() {
        confirm("Permanently delete everything in Google Drive Trash?",
            () => job("Emptying trash", ["rclone", "cleanup", rp("")], ["Trash emptied", ""]));
    }
    function restoreAll() {
        confirm("Restore every trashed item inside \"" + (path || "My Drive") + "\"?",
            () => job("Restoring", ["rclone", "backend", "untrash", rp(path)], ["Restored", path || "My Drive"]));
    }

    // ---------- Hiển thị ----------
    function iconFor(it) {
        const m = it.mime;
        if (it.dir) return view === "shared" ? "folder_shared" : "folder";
        if (/wordprocessing|msword|vnd\.google-apps\.document|opendocument\.text/.test(m)) return "description";
        if (/spreadsheet|ms-excel|csv/.test(m)) return "table_chart";
        if (/presentation|powerpoint/.test(m)) return "slideshow";
        if (m === "application/pdf") return "picture_as_pdf";
        if (m.startsWith("image/")) return "image";
        if (m.startsWith("video/")) return "movie";
        if (m.startsWith("audio/")) return "music_note";
        if (/zip|rar|7z|tar|gzip|compressed/.test(m)) return "folder_zip";
        if (m.startsWith("text/")) return "article";
        return "draft";
    }
    function human(b) {
        if (b < 0) return "";
        const u = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (b >= 1024 && i < u.length - 1) { b /= 1024; i++; }
        return (i ? b.toFixed(b < 10 ? 1 : 0) : b) + " " + u[i];
    }
    function fmtTime(t) {
        if (!t) return "";
        const now = new Date();
        return t.toDateString() === now.toDateString() ? Qt.formatTime(t, "HH:mm")
            : t.getFullYear() === now.getFullYear() ? Qt.formatDate(t, "dd MMM") : Qt.formatDate(t, "dd/MM/yy");
    }
    readonly property string crumb: {
        const v = views.find(x => x.key === view);
        return (v ? v.label : "") + (path ? " / " + path.split("/").join(" / ") : "");
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", cacheDir]);
        check();
    }
    Timer { interval: 300000; running: dg.st === "ready"; repeat: true; onTriggered: { dg.refresh(); dg.loadQuota(); } }

    // ---------- Giao diện ----------
    Item {
        id: card
        anchors.fill: parent

                DropArea {
                    id: dropArea
                    anchors.fill: parent
                    enabled: dg.st === "ready" && dg.view !== "trash"
                    onEntered: d => d.accept(Qt.CopyAction)
                    onDropped: d => dg.dropUrls(d.urls)
                }
                Rectangle {
                    anchors.fill: parent
                    radius: 24
                    color: "transparent"
                    border.width: 2
                    border.color: Qt.alpha(dg.s.accent, 0.8)
                    visible: dropArea.containsDrag
                }


                ColumnLayout {
                    anchors { fill: parent; topMargin: 16; bottomMargin: 24; leftMargin: 20; rightMargin: 20 }   // chừa chỗ chấm chỉ trang của island
                    spacing: 8

                    // Tiêu đề + nút
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: "add_to_drive"
                            font.family: "Material Symbols Rounded"; font.pixelSize: 20
                            color: dg.s.accent
                        }
                        ColumnLayout {
                            spacing: -2
                            Layout.leftMargin: 4
                            Text {
                                text: "Drive"
                                font { family: "Rubik"; pixelSize: 16; weight: Font.Medium }
                                color: dg.s.fg
                            }
                            Text {
                                visible: dg.quota !== null
                                text: dg.quota ? dg.human(dg.quota.used) + (dg.quota.total ? " / " + dg.human(dg.quota.total) : "") : ""
                                font { family: "Rubik"; pixelSize: 10 }
                                color: dg.s.fgDim
                            }
                        }
                        Item { Layout.fillWidth: true }
                        BusyDot { visible: dg.loading || dg.jobs > 0 }
                        IconBtn { icon: "content_paste"; tip: "Paste " + (dg.cut ? dg.cut.name : "") + " here"; visible: dg.cut !== null && dg.view === "drive"; onClicked: dg.paste() }
                        IconBtn { icon: "upload"; tip: "Upload files"; active: dg.st === "ready" && dg.view !== "trash"; onClicked: dg.pickUpload() }
                        IconBtn { icon: "create_new_folder"; tip: "New folder"; active: dg.st === "ready" && dg.view !== "trash"; onClicked: dg.newFolder() }
                        IconBtn { icon: "refresh"; tip: "Refresh"; onClicked: dg.st === "ready" ? (dg.refresh(), dg.loadQuota()) : dg.check() }
                        IconBtn { icon: "open_in_new"; tip: "Open drive.google.com"; onClicked: Quickshell.execDetached(["xdg-open", "https://drive.google.com/drive/u/0/my-drive?authuser=" + dg.account]) }
                        IconBtn { icon: "expand_less"; tip: "Close"; onClicked: dg.closeRequested() }
                    }

                    // Tab
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        visible: dg.st === "ready"
                        Repeater {
                            model: dg.views
                            Rectangle {
                                required property var modelData
                                readonly property bool sel: dg.view === modelData.key
                                Layout.fillWidth: true
                                implicitHeight: 26
                                radius: 13
                                color: sel ? dg.s.accent : tabMa.containsMouse ? Qt.alpha(dg.s.accent, 0.15) : Qt.alpha(dg.s.fgDim, 0.08)
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.icon
                                        font.family: "Material Symbols Rounded"; font.pixelSize: 14
                                        color: sel ? dg.s.onAccent : dg.s.accent
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label
                                        font { family: "Rubik"; pixelSize: 11; weight: Font.Medium }
                                        color: sel ? dg.s.onAccent : dg.s.fg
                                    }
                                }
                                MouseArea {
                                    id: tabMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: dg.go(modelData.key, "")
                                }
                            }
                        }
                    }

                    // Đường dẫn + tìm kiếm
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        visible: dg.st === "ready"
                        IconBtn {
                            icon: "arrow_back"; tip: "Back"
                            active: dg.path !== "" || dg.searchMode
                            onClicked: {
                                if (dg.searchMode) { dg.query = ""; dg.searchMode = false; dg.refresh(); }
                                else dg.show(dg.view, dg.parentOf(dg.path));
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: dg.searchMode ? "Search: " + dg.query : dg.crumb
                            elide: Text.ElideLeft
                            font { family: "Rubik"; pixelSize: 12 }
                            color: dg.s.fg
                        }
                        Rectangle {
                            implicitWidth: 140
                            implicitHeight: 26
                            radius: 13
                            color: Qt.alpha(dg.s.fgDim, input.activeFocus ? 0.18 : 0.08)
                            border.width: input.activeFocus ? 1 : 0
                            border.color: Qt.alpha(dg.s.accent, 0.5)
                            Text {
                                id: searchIcon
                                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                                text: "search"
                                font.family: "Material Symbols Rounded"; font.pixelSize: 15
                                color: dg.s.fgDim
                            }
                            TextInput {
                                id: input
                                anchors { left: searchIcon.right; right: parent.right; leftMargin: 4; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                clip: true
                                text: dg.query
                                onTextEdited: dg.query = text
                                font { family: "Rubik"; pixelSize: 12 }
                                color: dg.s.fg
                                selectionColor: Qt.alpha(dg.s.accent, 0.4)
                                selectByMouse: true
                                Keys.onReturnPressed: dg.search()
                                Keys.onEnterPressed: dg.search()
                                Keys.onEscapePressed: { dg.query = ""; if (dg.searchMode) { dg.searchMode = false; dg.refresh(); } focus = false; }
                                Text {
                                    visible: input.text === "" && !input.activeFocus
                                    text: "Search…"
                                    font: input.font
                                    color: Qt.alpha(dg.s.fgDim, 0.7)
                                }
                            }
                        }
                    }

                    // Danh sách / thông báo trạng thái
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ListView {
                            id: list
                            anchors.fill: parent
                            visible: dg.st === "ready"
                            clip: true
                            spacing: 1
                            boundsBehavior: Flickable.StopAtBounds
                            model: dg.shown
                            delegate: Rectangle {
                                id: row
                                required property var modelData
                                width: list.width
                                height: 32
                                radius: 10
                                color: rowMa.containsMouse || menu.target === modelData ? Qt.alpha(dg.s.accent, 0.12) : "transparent"
                                RowLayout {
                                    anchors { fill: parent; leftMargin: 6; rightMargin: 8 }
                                    spacing: 8
                                    Text {
                                        text: dg.iconFor(row.modelData)
                                        font.family: "Material Symbols Rounded"; font.pixelSize: 19
                                        color: row.modelData.dir ? dg.s.accent : dg.s.fgDim
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: dg.searchMode ? row.modelData.full : row.modelData.name
                                        elide: Text.ElideMiddle
                                        font { family: "Rubik"; pixelSize: 13 }
                                        color: dg.s.fg
                                    }
                                    Text {
                                        text: (row.modelData.dir ? "" : dg.human(row.modelData.size) + "  ") + dg.fmtTime(row.modelData.time)
                                        font { family: "Rubik"; pixelSize: 11 }
                                        color: dg.s.fgDim
                                    }
                                }
                                MouseArea {
                                    id: rowMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: m => {
                                        if (m.button === Qt.RightButton) {
                                            const p = row.mapToItem(card, m.x, m.y);
                                            menu.openAt(row.modelData, p.x, p.y);
                                        } else dg.activate(row.modelData);
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: dg.st === "ready" && dg.shown.length === 0
                            width: parent.width - 20
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: dg.loading ? "Loading…" : dg.error !== "" ? dg.error
                                : dg.searchMode ? "No results"
                                : dg.view === "trash" ? "Trash is empty" : "Empty folder — drop files here to upload"
                            font { family: "Rubik"; pixelSize: 12 }
                            color: dg.error !== "" ? dg.s.col("error", "#ffb4ab") : dg.s.fgDim
                        }

                        // Chưa cài rclone / chưa đăng nhập
                        ColumnLayout {
                            anchors.centerIn: parent
                            visible: dg.st !== "ready"
                            spacing: 10
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: dg.st === "connecting" ? "passkey" : "cloud_off"
                                font.family: "Material Symbols Rounded"; font.pixelSize: 44
                                color: dg.s.fgDim
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                horizontalAlignment: Text.AlignHCenter
                                text: dg.st === "checking" ? "Checking…"
                                    : dg.st === "norclone" ? "rclone is not installed\nsudo pacman -S rclone"
                                    : dg.st === "connecting" ? "Sign in as " + dg.account + "\nin the browser window…"
                                    : "Not connected to Google Drive"
                                font { family: "Rubik"; pixelSize: 13 }
                                color: dg.s.fg
                            }
                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                visible: dg.st === "disconnected" || dg.st === "norclone"
                                implicitWidth: btnTxt.implicitWidth + 32
                                implicitHeight: 32
                                radius: 16
                                color: btnMa.containsMouse ? Qt.lighter(dg.s.accent, 1.1) : dg.s.accent
                                Text {
                                    id: btnTxt
                                    anchors.centerIn: parent
                                    text: dg.st === "norclone" ? "Check again" : "Connect " + dg.account
                                    font { family: "Rubik"; pixelSize: 12; weight: Font.Medium }
                                    color: dg.s.onAccent
                                }
                                MouseArea {
                                    id: btnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: dg.st === "norclone" ? dg.check() : dg.connect()
                                }
                            }
                        }
                    }

                    // Dòng trạng thái
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: dg.tip !== "" ? dg.tip
                                : dg.jobs > 0 ? dg.jobText + "…" + (dg.jobs > 1 ? " (+" + (dg.jobs - 1) + ")" : "")
                                : dg.st === "ready" ? dg.shown.length + " items" + (dg.cut ? " · cut: " + dg.cut.name : "")
                                : ""
                            font { family: "Rubik"; pixelSize: 11 }
                            color: Qt.alpha(dg.s.fgDim, 0.85)
                        }
                        TextLink { visible: dg.view === "trash" && dg.st === "ready"; text: "Restore all"; onClicked: dg.restoreAll() }
                        TextLink { visible: dg.view === "trash" && dg.st === "ready"; text: "Empty trash"; danger: true; onClicked: dg.emptyTrash() }
                    }
                }

                // ---------- Menu chuột phải ----------
                MouseArea {
                    anchors.fill: parent
                    visible: menu.target !== null
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: menu.target = null
                }
                Rectangle {
                    id: menu
                    property var target: null
                    function openAt(t, mx, my) {
                        target = t;
                        x = Math.min(mx, card.width - width - 8);
                        y = Math.max(8, Math.min(my, card.height - height - 8));
                    }
                    readonly property var actions: {
                        const t = target;
                        if (!t) return [];
                        if (dg.view === "trash")
                            return [["open_in_new", "Open Trash in browser", () => dg.openWeb(t)]];
                        const a = [];
                        if (t.dir) a.push(["folder_open", "Open", () => dg.activate(t)]);
                        else a.push(["launch", "Open with app", () => dg.openLocal(t)]);
                        a.push(["open_in_new", "Open in browser", () => dg.openWeb(t)]);
                        a.push(["download", "Download to ~/Downloads", () => dg.download(t)]);
                        a.push(["link", "Copy public link", () => dg.shareLink(t)]);
                        a.push(["edit", "Rename", () => dg.rename(t)]);
                        if (dg.view === "drive") a.push(["content_cut", "Cut (move)", () => dg.cut = t]);
                        if (dg.view !== "shared") a.push(["delete", "Move to Trash", () => dg.trash(t)]);
                        return a;
                    }
                    visible: target !== null
                    width: 210
                    height: menuCol.implicitHeight + 12
                    radius: 14
                    color: Qt.alpha(dg.s.bg, 0.97)
                    border.width: 1
                    border.color: Qt.alpha(dg.s.accent, 0.25)
                    Column {
                        id: menuCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                        Repeater {
                            model: menu.actions
                            Rectangle {
                                required property var modelData
                                width: menuCol.width
                                height: 28
                                radius: 8
                                color: miMa.containsMouse ? Qt.alpha(dg.s.accent, 0.15) : "transparent"
                                Row {
                                    anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                                    spacing: 8
                                    Text {
                                        text: modelData[0]
                                        font.family: "Material Symbols Rounded"; font.pixelSize: 16
                                        color: modelData[0] === "delete" ? dg.s.col("error", "#ffb4ab") : dg.s.accent
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData[1]
                                        font { family: "Rubik"; pixelSize: 12 }
                                        color: dg.s.fg
                                    }
                                }
                                MouseArea {
                                    id: miMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { const f = modelData[2]; menu.target = null; f(); }
                                }
                            }
                        }
                    }
                }
            }

    // ---------- Thành phần nhỏ ----------
    component IconBtn: Rectangle {
        id: ib
        property string icon
        property string tip
        property bool active: true
        signal clicked
        implicitWidth: 28
        implicitHeight: 28
        radius: 14
        opacity: active ? 1 : 0.35
        color: ibMa.containsMouse && active ? Qt.alpha(dg.s.accent, 0.18) : "transparent"
        Text {
            anchors.centerIn: parent
            text: ib.icon
            font.family: "Material Symbols Rounded"; font.pixelSize: 18
            color: dg.s.accent
        }
        MouseArea {
            id: ibMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: ib.active
            cursorShape: Qt.PointingHandCursor
            onClicked: ib.clicked()
            onContainsMouseChanged: dg.tip = containsMouse ? ib.tip : (dg.tip === ib.tip ? "" : dg.tip)
        }
    }

    component TextLink: Text {
        id: tl
        property bool danger: false
        signal clicked
        font { family: "Rubik"; pixelSize: 11; weight: Font.Medium; underline: tlMa.containsMouse }
        color: danger ? dg.s.col("error", "#ffb4ab") : dg.s.accent
        MouseArea { id: tlMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tl.clicked() }
    }

    component BusyDot: Text {
        text: "progress_activity"
        font.family: "Material Symbols Rounded"; font.pixelSize: 18
        color: dg.s.accent
        RotationAnimation on rotation { running: visible; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
    }
}
