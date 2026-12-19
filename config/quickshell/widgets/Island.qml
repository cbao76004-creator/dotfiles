// Dynamic island giữa mép trên màn hình.
//  - Bình thường: giờ + thời tiết. Có nhạc: ảnh bìa, tên bài, sóng nhạc.
//  - Chuột trái: mở rộng 2 trang. Trang 1: trình phát (nhạc/video).
//    Kéo sang trái -> trang 2: bên trái nút quay + bật/tắt OBS, bên phải 3 cài đặt (độ phân giải, fps, mic).
//    OBS chưa bật mà bấm quay: chỉ hiện thông báo.
//    Kéo tiếp -> trang 3: Google Drive (DrivePanel.qml, cỡ 426x341 = thẻ System). Kéo file vào island: mở trang 3.
//  - Đang quay: chấm đỏ nhấp nháy ở island thu gọn.
//  - Đổi bài: tự bung ra 3 giây.
//  - Chuột trái: bung/thu · Chuột phải: dashboard Caelestia · Chuột giữa: mở Claude CLI.
import QtQuick
import QtQuick.Layouts
import QtQml.Models as QM   // ObjectModel của Qt (Quickshell cũng có kiểu tên ObjectModel)
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Widgets

Variants {
    id: island
    required property var s
    model: Quickshell.screens

    Scope {
    id: scope
    required property var modelData

    // Dải trong suốt chỉ để giữ chỗ: đẩy cửa sổ xuống vừa đủ cho island thu gọn
    PanelWindow {
        screen: scope.modelData
        WlrLayershell.namespace: "dynamic-island-spacer"
        WlrLayershell.layer: WlrLayer.Top
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 36                      // 36 + 6 (khe hở) = cửa sổ bắt đầu ngay dưới island (đáy island ở y=38)
        anchors { top: true; left: true; right: true }
        implicitHeight: 1
        color: "transparent"
        mask: Region {}
    }

    PanelWindow {
        id: win
        screen: scope.modelData

        WlrLayershell.namespace: "dynamic-island"
        // Có cửa sổ: tầng Top (bị cửa sổ toàn màn hình như game, video che).
        // Workspace trống: Caelestia nới vùng nhận chuột của lớp "drawers" (cũng ở Top, nằm trên island)
        // ra sát mép để kéo mở dashboard -> nuốt mất click. Khi đó đưa island lên Overlay.
        // Trạng thái workspace hỏi thẳng Hyprland (hyprctl activeworkspace) mỗi khi có sự kiện liên quan.
        // Không dùng danh sách toplevel của Quickshell vì nó có thể cập nhật chậm -> island nằm Overlay đè lên game.
        property bool emptyWs: false
        property bool fullscreenWs: false           // workspace có cửa sổ toàn màn hình (game, video): ẩn island
        Process {
            id: wsQuery
            command: ["hyprctl", "activeworkspace", "-j"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const j = JSON.parse(text);
                        win.emptyWs = j.windows === 0;
                        win.fullscreenWs = !!j.hasfullscreen;
                    } catch (e) {}
                }
            }
        }
        Timer {
            id: wsRequery
            interval: 60                            // gom nhiều sự kiện liền nhau thành 1 lần hỏi
            onTriggered: if (wsQuery.running) restart(); else wsQuery.running = true
        }
        Connections {
            target: Hyprland
            function onRawEvent(ev) {
                if (["workspace", "workspacev2", "fullscreen", "openwindow", "closewindow", "movewindow", "movewindowv2",
                     "focusedmon", "focusedmonv2", "activespecial", "activespecialv2"].includes(ev.name))
                    wsRequery.restart();
            }
        }
        Component.onCompleted: wsRequery.start()
        // Đang tìm kiếm (overview mở): cũng lên Overlay, nằm trên lưới workspace
        WlrLayershell.layer: (emptyWs && !fullscreenWs) || searching ? WlrLayer.Overlay : WlrLayer.Top
        // Trang Drive cần bàn phím cho ô tìm kiếm
        // Super+Tab (Overview.qml): island biến thành ô tìm kiếm, giữ bàn phím
        readonly property bool searching: island.s.overviewOpen
        WlrLayershell.keyboardFocus: searching ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore        // nằm đè lên viền trên của Caelestia
        color: "transparent"

        anchors.top: true
        margins.top: 4
        implicitWidth: 680                         // phải rộng hơn island lúc mở rộng (600), không thì bị cắt mất góc bo
        implicitHeight: 370                        // đủ cho trang Drive (341)

        // Chỉ vùng island nhận chuột, phần trong suốt còn lại bấm xuyên qua
        mask: Region { item: pill }

        // ---------- Trạng thái ----------
        SystemClock { id: clock; precision: SystemClock.Seconds }

        property MprisPlayer player: null
        readonly property bool hasMedia: player !== null
        readonly property bool playing: player?.isPlaying ?? false

        function pickPlayer() {
            const ps = Mpris.players.values.filter(p => p.trackTitle);
            player = ps.find(p => p.isPlaying) ?? (ps.includes(player) ? player : ps[0] ?? null);
        }

        Timer {
            interval: 1000; running: true; repeat: true; triggeredOnStart: true
            onTriggered: {
                win.pickPlayer();
                if (win.playing) win.player.positionChanged();   // MPRIS không tự cập nhật vị trí
            }
        }

        // Bấm chuột trái: bung ra / thu lại. Đưa chuột ra khỏi island 0.8 giây thì tự thu lại.
        property bool hovered: false
        property bool clickOpen: false
        // Ở trang Drive (trang 3) thì KHÔNG tự thu lại; đóng bằng nút thu gọn trên trang Drive
        readonly property bool onDrive: false   // trang Drive đã tắt
        Timer { id: closeDelay; interval: 800; onTriggered: if (!win.onDrive) win.clickOpen = false }
        onHoveredChanged: {
            if (hovered) closeDelay.stop();
            else if (clickOpen && !onDrive) closeDelay.restart();
        }
        // Rời trang Drive khi chuột đã ở ngoài island: tính giờ thu lại như bình thường
        onOnDriveChanged: if (!onDrive && !hovered && clickOpen) closeDelay.restart()

        // Bung ra tạm thời (chỉ dùng cho lệnh ipc bên dưới, đổi bài thì KHÔNG tự bung)
        property bool peek: false
        Timer { id: peekTimer; interval: 3000; onTriggered: win.peek = false }

        // Dashboard của Caelestia: bấm island để mở, ẩn island khi dashboard đang mở
        property bool dashOpen: false
        function toggleDashboard() {
            Quickshell.execDetached(["qs", "-c", "caelestia", "ipc", "call", "drawers", "toggle", "dashboard"]);
            dashOpen = true;
            clickOpen = false;
            dashPoll.restart();
        }
        Timer {
            id: dashPoll
            interval: 500; repeat: true
            onTriggered: if (!dashCheck.running) dashCheck.running = true
        }
        Process {
            id: dashCheck
            command: ["qs", "-c", "caelestia", "ipc", "call", "drawers", "isOpen", "dashboard"]
            stdout: StdioCollector {
                onStreamFinished: if (text.trim() !== "1") { win.dashOpen = false; dashPoll.stop() }
            }
        }

        // Lệnh: qs -c widgets ipc call island peek   (bung island ra 3 giây)
        IpcHandler {
            target: "island"
            function peek(): void { win.peek = true; peekTimer.restart() }
            // qs -c widgets ipc call island page 1   (bung island ra 3 giây ở trang 2: OBS)
            function page(n: int): void { win.peek = true; peekTimer.restart(); pages.currentIndex = n }
        }

        readonly property bool expanded: (clickOpen || peek) && !dashOpen && !searching

        // ---------- Quay video (OBS) ----------
        readonly property string recCmd: Quickshell.env("HOME") + "/.local/bin/island-record"
        property bool obsOn: false            // OBS đang chạy
        property bool powerBusy: false        // vừa bấm bật/tắt OBS, đang chờ
        property bool recording: false
        property bool recBusy: false          // vừa bấm quay, đang chờ OBS phản hồi
        property real recSince: 0             // ms, thời điểm bắt đầu quay (tính từ thời lượng OBS báo về)
        // OBS chưa bật: script chỉ hiện thông báo, không đổi trạng thái
        function toggleRec() {
            if (recBusy || powerBusy) return;
            if (obsOn) { recBusy = true; recBusyTimeout.restart(); }
            Quickshell.execDetached([recCmd, "toggle"]);
        }
        function togglePower() {
            if (powerBusy) return;
            powerBusy = true;
            powerBusyTimeout.restart();
            Quickshell.execDetached([recCmd, "power"]);
        }
        Timer { id: recBusyTimeout; interval: 10000; onTriggered: win.recBusy = false }

        // Cài đặt OBS (trang 2, bên phải): độ phân giải quay, fps, mic
        property int obsRes: 0                // chiều cao output: 1440 / 1080 / 720
        property int obsFps: 0
        property int obsMic: 1                // 1 = mic bật
        function setObs(key, val) {
            if (key === "res") obsRes = parseInt(val);
            else if (key === "fps") obsFps = parseInt(val);
            else obsMic = parseInt(val);
            Quickshell.execDetached([recCmd, "set", key, val]);
            settingsRefresh.restart();        // đọc lại giá trị thật (đổi thất bại thì trả về như cũ)
        }
        Timer { id: settingsRefresh; interval: 1200; onTriggered: if (!settingsCheck.running) settingsCheck.running = true }
        Timer {
            interval: 4000; repeat: true; triggeredOnStart: true
            running: win.expanded
            onTriggered: if (!settingsCheck.running) settingsCheck.running = true
        }
        Process {
            id: settingsCheck
            command: [win.recCmd, "settings"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const p = text.trim().split(/\s+/);
                    if (p.length < 3) return;
                    win.obsRes = parseInt(p[0]) || 0;
                    win.obsFps = parseInt(p[1]) || 0;
                    win.obsMic = parseInt(p[2]);
                }
            }
        }
        Timer { id: powerBusyTimeout; interval: 20000; onTriggered: win.powerBusy = false }
        Timer {
            interval: 1000; repeat: true
            running: win.expanded || win.recording || win.recBusy || win.powerBusy
            triggeredOnStart: true
            onTriggered: if (!recCheck.running) recCheck.running = true
        }
        // island-record status in ra: "<obs chạy 0|1> <đang quay 0|1> <số giây đã quay>"
        Process {
            id: recCheck
            command: [win.recCmd, "status"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const parts = text.trim().split(/\s+/);
                    const obs = parts[0] === "1";
                    const on = parts[1] === "1";
                    const secs = parseFloat(parts[2] ?? "0") || 0;
                    if (obs !== win.obsOn) { win.obsOn = obs; win.powerBusy = false; }
                    if (on) win.recSince = Date.now() - secs * 1000;
                    if (on !== win.recording) { win.recording = on; win.recBusy = false; }
                }
            }
        }

        function fmt(sec) {
            if (!isFinite(sec) || sec < 0) return "0:00";
            sec = Math.floor(sec);
            const m = Math.floor(sec / 60), r = sec % 60;
            return m + ":" + (r < 10 ? "0" : "") + r;
        }

        // ---------- Island ----------
        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            y: 0
            visible: !win.dashOpen && (!win.fullscreenWs || win.searching)   // game/video toàn màn hình: ẩn (trừ khi đang Super+Tab)
            clip: true

            readonly property real collapsedW: idleRow.implicitWidth + 90   // thu gọn: luôn chỉ giờ + thời tiết (cộng thêm khoảng trống 2 bên)
            readonly property bool drivePage: false
            width: win.searching ? 560 : win.expanded ? (drivePage ? 426 : 600) : collapsedW
            height: win.searching ? 48 : win.expanded ? (drivePage ? 341 : 176) : 34
            radius: win.expanded ? 30 : height / 2   // ô tìm kiếm cao 48 -> bo tròn hẳn
            color: Qt.alpha("#000000", 0.5)      // kính mờ: Hyprland làm mờ phía sau (layer rule trong hypr-user.lua)
            border.width: 1
            border.color: Qt.alpha(island.s.accent, win.expanded ? 0.25 : 0.12)

            // Đường cong Material 3 Expressive (default spatial) giống Caelestia: nảy nhẹ rồi dừng êm
            Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.38, 1.21, 0.22, 1.0, 1, 1] } }
            Behavior on height { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.38, 1.21, 0.22, 1.0, 1, 1] } }
            Behavior on radius { NumberAnimation { duration: 300 } }
            Behavior on border.color { ColorAnimation { duration: 300 } }

            HoverHandler { onHoveredChanged: win.hovered = hovered }
            // Trái: bung ra / thu lại · Phải: mở dashboard của Caelestia · Giữa: mở Claude CLI
            MouseArea {
                anchors.fill: parent
                enabled: !win.searching            // đang tìm kiếm: để click đi vào ô gõ chữ
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: m => {
                    if (m.button === Qt.RightButton) win.toggleDashboard();
                    else if (m.button === Qt.MiddleButton) Quickshell.execDetached(["/home/USER/.local/bin/island-claude"]);
                    else win.clickOpen = !win.clickOpen;
                }
            }

            // ===== Thu gọn: không nhạc =====
            RowLayout {
                id: idleRow
                anchors.centerIn: parent
                spacing: 10
                opacity: !win.expanded && !win.searching ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 200 } }

                // Đang quay: chấm đỏ nhấp nháy
                Rectangle {
                    visible: win.recording
                    implicitWidth: 10; implicitHeight: 10; radius: 5
                    color: "#ff4d4f"
                    SequentialAnimation on opacity {
                        running: win.recording; loops: Animation.Infinite
                        NumberAnimation { to: 0.25; duration: 700 }
                        NumberAnimation { to: 1; duration: 700 }
                    }
                }
                Text {
                    text: Qt.formatTime(clock.date, "HH:mm")
                    font { family: "Rubik"; pixelSize: 15; weight: Font.Medium }
                    color: island.s.fg
                }
                Rectangle { implicitWidth: 4; implicitHeight: 4; radius: 2; color: island.s.fgDim; visible: island.s.cur !== null }
                Text {
                    visible: island.s.cur !== null
                    text: island.s.cur ? island.s.info(island.s.cur.weather_code, island.s.cur.is_day === 1)[0] : ""
                    font.family: "Material Symbols Rounded"; font.pixelSize: 18
                    color: island.s.accent
                }
                Text {
                    visible: island.s.cur !== null
                    text: island.s.cur ? Math.round(island.s.cur.temperature_2m) + "°" : ""
                    font { family: "Rubik"; pixelSize: 15 }
                    color: island.s.fg
                }
            }

            // ===== Ô tìm kiếm (Super+Tab) =====
            Item {
                anchors.fill: parent
                opacity: win.searching ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 200 } }

                Text {
                    id: searchIcon
                    anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                    text: "search"
                    font { family: "Material Symbols Rounded"; pixelSize: 24 }
                    color: island.s.fgDim
                }
                TextInput {
                    id: searchInput
                    anchors { left: searchIcon.right; leftMargin: 10; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                    font { family: "Rubik"; pixelSize: 16 }
                    color: island.s.fg
                    selectionColor: Qt.alpha(island.s.accent, 0.4)
                    clip: true
                    onTextChanged: island.s.ovQuery = text

                    Text {
                        visible: searchInput.text === ""
                        text: "Tìm app, cửa sổ, tính toán hoặc chạy lệnh"
                        font: searchInput.font
                        color: Qt.alpha(island.s.fgDim, 0.7)
                    }

                    Keys.onEscapePressed: island.s.overview?.close()
                    Keys.onReturnPressed: island.s.overview?.activateSel()
                    Keys.onEnterPressed: island.s.overview?.activateSel()
                    Keys.onDownPressed: island.s.overview?.move(1)
                    Keys.onUpPressed: island.s.overview?.move(-1)
                }
                Connections {
                    target: win
                    function onSearchingChanged() {
                        searchInput.text = "";
                        if (win.searching) searchInput.forceActiveFocus();
                    }
                }
            }

            // ===== Thu gọn: có nhạc =====
            RowLayout {
                anchors { fill: parent; leftMargin: 6; rightMargin: 14 }
                spacing: 10
                opacity: 0   // (bỏ) thu gọn không hiện nhạc nữa
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 200 } }

                Art { size: 24; r: 12 }
                Text {
                    Layout.fillWidth: true
                    text: win.player?.trackTitle ?? ""
                    elide: Text.ElideRight
                    font { family: "Rubik"; pixelSize: 13 }
                    color: island.s.fg
                }
                Bars { barH: 16 }
            }

            // ===== Mở rộng: 2 trang, kéo ngang để chuyển =====
            //  Trang 1: video/nhạc đang phát · Trang 2 (kéo sang trái): OBS — quay video + bật/tắt OBS
            Item {
                anchors.fill: parent
                opacity: win.expanded ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 250 } }

                ListView {
                    id: pages
                    // Rộng cố định 600 và canh giữa: island co lại 426 ở trang Drive mà các trang không bị lệch
                    width: 600
                    anchors { top: parent.top; bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                    clip: true
                    orientation: ListView.Horizontal
                    snapMode: ListView.SnapOneItem
                    highlightRangeMode: ListView.StrictlyEnforceRange
                    boundsBehavior: Flickable.StopAtBounds
                    highlightMoveDuration: 300
                    // Thu island lại thì lần sau mở ra luôn về trang video
                    Connections {
                        target: win
                        function onExpandedChanged() { if (!win.expanded) pages.positionViewAtIndex(0, ListView.Beginning) }
                    }

                    model: QM.ObjectModel {
                        // ---------- Trang 1: video/nhạc ----------
                        Item {
                            width: pages.width; height: pages.height
                            // Bấm vào chỗ trống: thu island lại (như trước)
                            MouseArea { anchors.fill: parent; onClicked: win.clickOpen = false }
                            Item {
                                anchors { fill: parent; margins: 18; bottomMargin: 22 }
                                Item {
                                    anchors.fill: parent

                                    ColumnLayout {
                                        anchors.fill: parent
                                        spacing: 10
                                        visible: win.hasMedia

                                        RowLayout {
                                            spacing: 14
                                            Art { size: 64; r: 14 }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: win.player?.trackTitle ?? ""
                                                    elide: Text.ElideRight
                                                    font { family: "Rubik"; pixelSize: 17; weight: Font.Medium }
                                                    color: island.s.fg
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: win.player?.trackArtist || win.player?.identity || ""
                                                    elide: Text.ElideRight
                                                    font { family: "Rubik"; pixelSize: 13 }
                                                    color: island.s.fgDim
                                                }
                                            }
                                            Bars { barH: 26; Layout.alignment: Qt.AlignTop }
                                        }

                                        // Thanh tiến trình
                                        RowLayout {
                                            spacing: 10
                                            visible: (win.player?.lengthSupported ?? false) && (win.player?.length ?? 0) > 0
                                            Text {
                                                text: win.fmt(win.player?.position ?? 0)
                                                font { family: "Rubik"; pixelSize: 11 }
                                                color: island.s.fgDim
                                            }
                                            Rectangle {
                                                Layout.fillWidth: true
                                                implicitHeight: 4; radius: 2
                                                color: Qt.alpha(island.s.fgDim, 0.25)
                                                Rectangle {
                                                    height: parent.height; radius: 2
                                                    color: island.s.accent
                                                    width: parent.width * Math.min(1, Math.max(0, (win.player?.position ?? 0) / Math.max(1, win.player?.length ?? 1)))
                                                    Behavior on width { NumberAnimation { duration: 900 } }
                                                }
                                            }
                                            Text {
                                                text: win.fmt(win.player?.length ?? 0)
                                                font { family: "Rubik"; pixelSize: 11 }
                                                color: island.s.fgDim
                                            }
                                        }

                                        // Nút điều khiển
                                        RowLayout {
                                            Layout.alignment: Qt.AlignHCenter
                                            spacing: 26
                                            Btn { icon: "skip_previous"; enabled: win.player?.canGoPrevious ?? false; onClicked: win.player.previous() }
                                            Btn { icon: win.playing ? "pause" : "play_arrow"; big: true; enabled: win.player?.canTogglePlaying ?? false; onClicked: win.player.togglePlaying() }
                                            Btn { icon: "skip_next"; enabled: win.player?.canGoNext ?? false; onClicked: win.player.next() }
                                        }
                                    }

                                    // Không có gì đang phát
                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        visible: !win.hasMedia
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "music_off"
                                            font.family: "Material Symbols Rounded"; font.pixelSize: 40
                                            color: island.s.fgDim
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "Nothing playing"
                                            font { family: "Rubik"; pixelSize: 14 }
                                            color: island.s.fgDim
                                        }
                                    }
                                }
                            }
                        }

                        // ---------- Trang 2: OBS ----------
                        Item {
                            width: pages.width; height: pages.height
                            MouseArea { anchors.fill: parent; onClicked: win.clickOpen = false }
                            RowLayout {
                                anchors { fill: parent; leftMargin: 22; rightMargin: 22; topMargin: 14; bottomMargin: 22 }
                                spacing: 14
                                ColumnLayout {
                                    Layout.preferredWidth: 78
                                    Layout.fillHeight: true
                                    spacing: 8

                                    Item { Layout.fillHeight: true }
                                    Rectangle {
                                        id: recBtn
                                        Layout.alignment: Qt.AlignHCenter
                                        implicitWidth: 60; implicitHeight: 60; radius: 30
                                        color: win.recording ? "#ff4d4f" : Qt.alpha(island.s.accent, recMa.containsMouse ? 0.28 : 0.16)
                                        border.width: 1
                                        border.color: win.recording ? "#ff7875" : Qt.alpha(island.s.accent, 0.35)
                                        opacity: win.recBusy ? 0.7 : (win.obsOn ? 1 : 0.85)   // OBS tắt chỉ hơi mờ, chấm đỏ vẫn rõ trên nền xanh
                                        Behavior on color { ColorAnimation { duration: 200 } }
                                        Behavior on opacity { NumberAnimation { duration: 200 } }

                                        // Chưa quay: chấm tròn đỏ đặc (vẽ bằng Rectangle, font icon tô đặc bị vỡ nét)
                                        Rectangle {
                                            anchors.centerIn: parent
                                            visible: !win.recording
                                            width: 24; height: 24; radius: 12
                                            color: "#ff2d2d"
                                        }
                                        Text {
                                            anchors.centerIn: parent
                                            visible: win.recording
                                            text: "stop"
                                            font.family: "Material Symbols Rounded"; font.pixelSize: 32
                                            color: "#ffffff"
                                        }
                                        MouseArea {
                                            id: recMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.toggleRec()
                                        }
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: win.recBusy ? (win.recording ? "Stopping…" : "Starting…")
                                            : win.recording ? "REC " + win.fmt((clock.date.getTime() - win.recSince) / 1000)
                                            : "Record"
                                        font { family: "Rubik"; pixelSize: 14; weight: Font.Medium }
                                        color: win.recording ? "#ff7875" : island.s.fg
                                    }
                                    Item { Layout.fillHeight: true }
                                }
                                ColumnLayout {
                                    Layout.preferredWidth: 78
                                    Layout.fillHeight: true
                                    spacing: 8

                                    Item { Layout.fillHeight: true }
                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        implicitWidth: 56; implicitHeight: 56; radius: 28
                                        color: win.obsOn ? Qt.alpha(island.s.accent, powerMa.containsMouse ? 0.45 : 0.32)
                                                         : Qt.alpha(island.s.fgDim, powerMa.containsMouse ? 0.22 : 0.12)
                                        border.width: 1
                                        border.color: win.obsOn ? Qt.alpha(island.s.accent, 0.6) : Qt.alpha(island.s.fgDim, 0.3)
                                        opacity: win.powerBusy ? 0.55 : 1
                                        Behavior on color { ColorAnimation { duration: 200 } }
                                        Behavior on opacity { NumberAnimation { duration: 200 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "power_settings_new"
                                            font.family: "Material Symbols Rounded"; font.pixelSize: 30
                                            color: win.obsOn ? island.s.accent : island.s.fgDim
                                        }
                                        MouseArea {
                                            id: powerMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.togglePower()
                                        }
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: win.powerBusy ? (win.obsOn ? "Closing…" : "Opening…") : (win.obsOn ? "OBS On" : "OBS Off")
                                        font { family: "Rubik"; pixelSize: 14; weight: Font.Medium }
                                        color: win.obsOn ? island.s.fg : island.s.fgDim
                                    }
                                    Item { Layout.fillHeight: true }
                                }

                                Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(island.s.fgDim, 0.2) }

                                // --- Cài đặt OBS: 3 mục ---
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 9
                                    SettingRow {
                                        label: "Resolution"; key: "res"; current: String(win.obsRes); locked: win.recording
                                        options: [["1440", "1440p"], ["1080", "1080p"], ["720", "720p"]]
                                    }
                                    SettingRow {
                                        label: "FPS"; key: "fps"; current: String(win.obsFps); locked: win.recording
                                        options: [["30", "30"], ["60", "60"], ["120", "120"]]
                                    }
                                    SettingRow {
                                        label: "Mic"; key: "mic"; current: String(win.obsMic)
                                        options: [["1", "On"], ["0", "Off"]]
                                    }
                                }
                            }
                        }

                        // Trang 3 (Google Drive, DrivePanel.qml) đã tắt. Bản còn Drive: Island.qml.bak-nodrive

                        // ---------- Trang 3: bật/tắt kéo thả widget ----------
                        Item {
                            width: pages.width; height: pages.height
                            MouseArea { anchors.fill: parent; onClicked: win.clickOpen = false }
                            Column {
                                anchors { centerIn: parent; verticalCenterOffset: -6 }
                                spacing: 8
                                // Nút trong suốt: chỉ có viền + icon
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    implicitWidth: 64; implicitHeight: 64; radius: 32
                                    color: moveMa.containsMouse ? Qt.alpha(island.s.fg, 0.08) : "transparent"
                                    border.width: 2
                                    border.color: island.s.widgetsMovable ? island.s.accent : Qt.alpha(island.s.fgDim, 0.5)
                                    Behavior on border.color { ColorAnimation { duration: 200 } }
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Text {
                                        anchors.centerIn: parent
                                        text: island.s.widgetsMovable ? "open_with" : "lock"
                                        font.family: "Material Symbols Rounded"; font.pixelSize: 30
                                        color: island.s.widgetsMovable ? island.s.accent : island.s.fgDim
                                    }
                                    MouseArea {
                                        id: moveMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: island.s.setMovable(!island.s.widgetsMovable)
                                    }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: island.s.widgetsMovable ? "Di chuyển widget: Bật" : "Di chuyển widget: Tắt"
                                    font { family: "Rubik"; pixelSize: 14; weight: Font.Medium }
                                    color: island.s.widgetsMovable ? island.s.fg : island.s.fgDim
                                }
                            }
                        }
                    }
                }

                // Chấm chỉ trang (bấm để chuyển trang)
                Row {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 9 }
                    spacing: 6
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            width: pages.currentIndex === index ? 16 : 6; height: 6; radius: 3
                            color: pages.currentIndex === index ? island.s.accent : Qt.alpha(island.s.fgDim, 0.45)
                            Behavior on width { NumberAnimation { duration: 200 } }
                            MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: pages.currentIndex = index }
                        }
                    }
                }
            }
        }

        // ---------- Thành phần nhỏ ----------
        component Art: ClippingRectangle {
            id: art
            property real size: 24
            property real r: 12
            implicitWidth: size; implicitHeight: size
            radius: r
            color: Qt.alpha(island.s.accent, 0.2)
            Text {
                anchors.centerIn: parent
                visible: cover.status !== Image.Ready
                text: "music_note"
                font.family: "Material Symbols Rounded"; font.pixelSize: art.size * 0.6
                color: island.s.accent
            }
            Image {
                id: cover
                anchors.fill: parent
                source: win.player?.trackArtUrl ?? ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 128; sourceSize.height: 128
            }
        }

        component Bars: Row {
            property real barH: 16
            spacing: 3
            id: bars
            Repeater {
                model: 4
                Rectangle {
                    id: bar
                    required property int index
                    width: 3; radius: 1.5
                    anchors.verticalCenter: parent.verticalCenter
                    color: island.s.accent
                    height: win.playing ? h : 3
                    property real h: 3
                    Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
                    Timer {
                        running: win.playing && bars.visible; repeat: true   // bars.visible: tính cả cha (hàng nhạc thu gọn luôn ẩn)
                        interval: 170 + index * 40
                        onTriggered: bar.h = 3 + Math.random() * (bars.barH - 3)
                    }
                }
            }
        }

        // 1 dòng cài đặt: nhãn + các lựa chọn dạng nút bo tròn. locked: đang quay thì không đổi được
        component SettingRow: RowLayout {
            id: row
            property string label
            property string key
            property string current
            property var options: []
            property bool locked: false
            spacing: 8
            opacity: locked ? 0.45 : 1
            Text {
                Layout.preferredWidth: 78
                text: row.label
                font { family: "Rubik"; pixelSize: 13 }
                color: island.s.fgDim
            }
            Repeater {
                model: row.options
                Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool sel: modelData[0] === row.current
                    implicitWidth: chipText.implicitWidth + 22; implicitHeight: 28; radius: 14
                    color: sel ? island.s.accent : Qt.alpha(island.s.fgDim, chipMa.containsMouse ? 0.22 : 0.12)
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Text {
                        id: chipText
                        anchors.centerIn: parent
                        text: chip.modelData[1]
                        font { family: "Rubik"; pixelSize: 13; weight: chip.sel ? Font.Medium : Font.Normal }
                        color: chip.sel ? island.s.onAccent : island.s.fg
                    }
                    MouseArea {
                        id: chipMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: row.locked ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                        onClicked: if (!row.locked && !chip.sel) win.setObs(row.key, chip.modelData[0])
                    }
                }
            }
            Item { Layout.fillWidth: true }
        }

        component Btn: Text {
            property string icon
            property bool big: false
            signal clicked
            text: icon
            font.family: "Material Symbols Rounded"
            font.pixelSize: big ? 38 : 30
            color: enabled ? island.s.fg : Qt.alpha(island.s.fgDim, 0.4)
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                enabled: parent.enabled
                onClicked: parent.clicked()
            }
        }
    }
    }
}
