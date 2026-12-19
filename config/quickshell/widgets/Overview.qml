// Overview (Super+Tab): lưới 10 workspace của nhóm hiện tại (2 hàng x 5) ngay dưới dynamic island.
// Island biến thành ô tìm kiếm (Island.qml gọi s.overview.*). Không làm mờ / tối nền.
//  - Click ô workspace: chuyển tới workspace đó. Click cửa sổ: chuyển tới cửa sổ đó.
//  - Kéo cửa sổ sang ô khác: chuyển cửa sổ sang workspace đó (không đi theo).
//  - Gõ chữ: tìm app / cửa sổ đang mở / tính toán (vd 12*3+4) / chạy lệnh. Lên/Xuống chọn, Enter chạy.
//  - Esc, click ra ngoài hoặc Super+Tab lần nữa: đóng.
//  - Chữ gõ nằm ở s.ovQuery (TextInput trong island), kết quả + phím xử lý ở đây.
// Lệnh: qs -c widgets ipc call overview toggle
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: ov
    required property var s
    property bool open: false
    property bool alive: false            // cửa sổ còn tồn tại (giữ thêm lúc chạy animation đóng)
    onOpenChanged: {
        s.overviewOpen = open;
        if (open) { closeTimer.stop(); alive = true; }
        else { s.ovQuery = ""; closeTimer.restart(); }
    }
    Timer { id: closeTimer; interval: 260; onTriggered: ov.alive = false }

    // Đường cong Material 3 Expressive (giống Caelestia): spatial = có nảy nhẹ, effects = mờ dần
    readonly property var curveSpatial: [0.38, 1.21, 0.22, 1.0, 1, 1]       // 500 ms
    readonly property var curveFastSpatial: [0.42, 1.67, 0.21, 0.9, 1, 1]   // 350 ms
    readonly property var curveEffects: [0.34, 0.8, 0.34, 1.0, 1, 1]        // 200 ms
    readonly property var curveExit: [0.3, 0.0, 0.8, 0.15, 1, 1]            // emphasized accelerate (đóng)
    Component.onCompleted: s.overview = ov

    function close() { open = false }
    function focusWin(t) { Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${t.address}" })`); close(); }

    // ---------- Tìm kiếm (chữ gõ từ island) ----------
    readonly property string q: s.ovQuery.trim()
    property int sel: 0
    onQChanged: sel = 0
    function move(d) { sel = Math.max(0, Math.min(results.length - 1, sel + d)) }
    function activateSel() { activate(results[sel]) }

    readonly property var results: {
        const q = ov.q.toLowerCase();
        if (q === "") return [];
        const out = [];

        // Máy tính: chỉ số và phép toán
        if (/^[0-9+\-*/().%^\s]+$/.test(q) && /[0-9]/.test(q) && /[+\-*/%^]/.test(q)) {
            try {
                const v = Function('"use strict"; return (' + q.replace(/\^/g, "**") + ")")();
                if (typeof v === "number" && isFinite(v))
                    out.push({ kind: "calc", title: String(+v.toFixed(10)), sub: "Enter: copy kết quả", icon: "calculate" });
            } catch (e) {}
        }

        // Cửa sổ đang mở
        for (const t of Hyprland.toplevels.values) {
            const cls = t.lastIpcObject?.class ?? "";
            if ((t.title + " " + cls).toLowerCase().includes(q))
                out.push({ kind: "win", t: t, title: t.title || cls, sub: `Cửa sổ · workspace ${t.workspace?.id ?? "?"}`, icon: "select_window" });
            if (out.length >= 4) break;
        }

        // Ứng dụng
        const apps = [];
        for (const a of DesktopEntries.applications.values) {
            if (a.noDisplay) continue;
            const n = (a.name ?? "").toLowerCase();
            let score = n.startsWith(q) ? 3 : n.includes(q) ? 2 : 0;
            if (!score && [a.genericName, a.comment, (a.keywords ?? []).join(" "), a.id].join(" ").toLowerCase().includes(q)) score = 1;
            if (score) apps.push({ score: score, a: a });
        }
        apps.sort((x, y) => y.score - x.score || x.a.name.localeCompare(y.a.name));
        for (const x of apps.slice(0, 8))
            out.push({ kind: "app", app: x.a, title: x.a.name, sub: x.a.genericName || x.a.comment || "", iconPath: Quickshell.iconPath(x.a.icon, true) });

        out.push({ kind: "run", title: "Chạy lệnh: " + ov.q, sub: "sh -c", icon: "terminal" });
        return out;
    }

    function activate(r) {
        if (!r) return;
        if (r.kind === "app") r.app.execute();
        else if (r.kind === "win") { focusWin(r.t); return; }
        else if (r.kind === "calc") Quickshell.execDetached(["wl-copy", r.title]);
        else if (r.kind === "run") Quickshell.execDetached(["sh", "-c", ov.q]);
        close();
    }

    IpcHandler {
        target: "overview"
        function toggle(): void { ov.open = !ov.open }
        function open(): void { ov.open = true }
        function close(): void { ov.open = false }
    }

    LazyLoader {
        active: ov.alive

        PanelWindow {
            id: win
            readonly property HyprlandMonitor mon: Hyprland.focusedMonitor
            screen: Quickshell.screens.find(sc => sc.name === mon?.name) ?? Quickshell.screens[0]

            WlrLayershell.namespace: "overview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None     // bàn phím do ô tìm kiếm trong island giữ
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            margins.top: 72                                        // chừa chỗ island (ô tìm kiếm cao 48, cách mép 4) + khe 20
            color: "transparent"

            readonly property int activeWs: mon?.activeWorkspace?.id ?? 1
            readonly property int base: Math.floor((Math.max(1, activeWs) - 1) / 10) * 10
            readonly property int cellW: 300
            readonly property real sc: cellW / screen.width
            readonly property int cellH: Math.round(screen.height * sc)

            function close() { ov.close() }
            function dispatch(req) { Hyprland.dispatch(req) }
            function focusWs(id) { dispatch(`hl.dsp.focus({ workspace = "${id}" })`); close(); }
            function focusWin(t) { ov.focusWin(t) }
            function moveWin(t, id) {
                dispatch(`hl.dsp.window.move({ window = "address:0x${t.address}", workspace = "${id}", follow = false })`);
                refreshLater.restart();
            }

            // Vị trí/kích thước cửa sổ (lastIpcObject) chỉ cập nhật khi refresh
            Timer { id: refreshLater; interval: 250; onTriggered: Hyprland.refreshToplevels() }
            // ready = false lúc vừa tạo -> true ngay sau đó, để animation mở có điểm bắt đầu
            property bool ready: false
            readonly property bool shown: ready && ov.open
            Component.onCompleted: { Hyprland.refreshToplevels(); Qt.callLater(() => ready = true); }

            // Nền trong suốt (không tối, không mờ), click ra ngoài để đóng
            MouseArea { anchors.fill: parent; onClicked: win.close() }

            Item {
                id: stage
                anchors.fill: parent
                transformOrigin: Item.Top
                opacity: win.shown ? 1 : 0
                scale: win.shown ? 1 : 0.88
                transform: Translate { y: win.shown ? 0 : -36; Behavior on y { NumberAnimation { duration: win.shown ? 500 : 240; easing.type: Easing.BezierSpline; easing.bezierCurve: win.shown ? ov.curveSpatial : ov.curveExit } } }
                Behavior on scale { NumberAnimation { duration: win.shown ? 500 : 240; easing.type: Easing.BezierSpline; easing.bezierCurve: win.shown ? ov.curveSpatial : ov.curveExit } }
                Behavior on opacity { NumberAnimation { duration: win.shown ? 200 : 200; easing.type: Easing.BezierSpline; easing.bezierCurve: ov.curveEffects } }

                // ---------- Kết quả tìm kiếm ----------
                Rectangle {
                    readonly property bool on: ov.q !== ""
                    opacity: on ? 1 : 0
                    scale: on ? 1 : 0.96
                    visible: opacity > 0
                    transformOrigin: Item.Top
                    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: ov.curveEffects } }
                    Behavior on scale { NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: ov.curveFastSpatial } }
                    Behavior on height { NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: ov.curveFastSpatial } }
                    anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
                    clip: true
                    width: 560
                    height: resCol.implicitHeight + 16
                    radius: 24
                    color: Qt.alpha(ov.s.bg, 0.55)        // kính mờ (blur do Hyprland: layer rule namespace overview)
                    border.width: 1
                    border.color: Qt.alpha(ov.s.accent, 0.15)
                    MouseArea { anchors.fill: parent }   // nuốt click, không đóng overview

                    Column {
                        id: resCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                        Repeater {
                            model: ov.results
                            Rectangle {
                                id: row
                                required property var modelData
                                required property int index
                                readonly property bool cur: index === ov.sel
                                width: resCol.width; height: 52; radius: 16
                                color: cur ? Qt.alpha(ov.s.accent, 0.2) : rowMa.containsMouse ? Qt.alpha(ov.s.fgDim, 0.1) : "transparent"
                                Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: ov.curveEffects } }

                                Item {
                                    id: ico
                                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                    width: 32; height: 32
                                    IconImage {
                                        anchors.fill: parent
                                        visible: (row.modelData.iconPath ?? "") !== ""
                                        source: row.modelData.iconPath ?? ""
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: (row.modelData.iconPath ?? "") === ""
                                        text: row.modelData.icon ?? "apps"
                                        font { family: "Material Symbols Rounded"; pixelSize: 26 }
                                        color: ov.s.accent
                                    }
                                }
                                Column {
                                    anchors { left: ico.right; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    Text {
                                        width: parent.width
                                        text: row.modelData.title
                                        elide: Text.ElideRight
                                        font { family: "Rubik"; pixelSize: 15; weight: Font.Medium }
                                        color: ov.s.fg
                                    }
                                    Text {
                                        width: parent.width
                                        visible: text !== ""
                                        text: row.modelData.sub ?? ""
                                        elide: Text.ElideRight
                                        font { family: "Rubik"; pixelSize: 12 }
                                        color: ov.s.fgDim
                                    }
                                }
                                MouseArea {
                                    id: rowMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ov.activate(row.modelData)
                                }
                            }
                        }
                    }
                }

                // ---------- Lưới workspace ----------
                Rectangle {
                    readonly property bool on: ov.q === ""
                    opacity: on ? 1 : 0
                    scale: on ? 1 : 0.96
                    visible: opacity > 0
                    transformOrigin: Item.Top
                    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: ov.curveEffects } }
                    Behavior on scale { NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: ov.curveFastSpatial } }
                    anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
                    width: grid.width + 24
                    height: grid.height + 24
                    radius: 24
                    color: Qt.alpha(ov.s.bg, 0.55)        // kính mờ (blur do Hyprland: layer rule namespace overview)
                    border.width: 1
                    border.color: Qt.alpha(ov.s.accent, 0.15)
                    MouseArea { anchors.fill: parent }   // click vào khe giữa các ô: không đóng

                    Grid {
                        id: grid
                        anchors.centerIn: parent
                        columns: 5
                        spacing: 6

                        Repeater {
                            model: 10
                            Rectangle {
                                id: cell
                                required property int index
                                readonly property int wsId: win.base + index + 1
                                readonly property bool active: wsId === win.activeWs
                                property bool holding: false
                                z: holding ? 100 : 0
                                width: win.cellW; height: win.cellH
                                radius: 12
                                color: Qt.alpha(ov.s.fgDim, drop.containsDrag ? 0.22 : cellMa.containsMouse ? 0.13 : 0.08)
                                Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: ov.curveEffects } }
                                border.width: active ? 2 : 0
                                border.color: ov.s.accent

                                Text {
                                    anchors.centerIn: parent
                                    text: cell.wsId
                                    font { family: "Rubik"; pixelSize: 48; weight: Font.Medium }
                                    color: Qt.alpha(ov.s.fgDim, 0.35)
                                }
                                MouseArea {
                                    id: cellMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: win.focusWs(cell.wsId)
                                }
                                DropArea {
                                    id: drop
                                    anchors.fill: parent
                                    readonly property int wsId: cell.wsId
                                }

                                Repeater {
                                    // Cửa sổ nổi vẽ sau cùng (nằm trên)
                                    model: Hyprland.toplevels.values
                                        .filter(t => t.workspace?.id === cell.wsId)
                                        .sort((a, b) => (a.lastIpcObject?.floating ? 1 : 0) - (b.lastIpcObject?.floating ? 1 : 0))

                                    Item {
                                        id: wp
                                        required property var modelData
                                        readonly property var ipc: modelData.lastIpcObject
                                        readonly property real ox: ((ipc?.at?.[0] ?? 0) - (win.mon?.x ?? 0)) * win.sc
                                        readonly property real oy: ((ipc?.at?.[1] ?? 0) - (win.mon?.y ?? 0)) * win.sc
                                        visible: ipc?.size !== undefined
                                        x: ox; y: oy
                                        width: Math.max(12, (ipc?.size?.[0] ?? 0) * win.sc)
                                        height: Math.max(12, (ipc?.size?.[1] ?? 0) * win.sc)

                                        Drag.active: wpMa.drag.active
                                        Drag.hotSpot.x: width / 2
                                        Drag.hotSpot.y: height / 2

                                        ClippingRectangle {
                                            anchors.fill: parent
                                            radius: 6
                                            color: Qt.alpha(ov.s.bg, 0.7)
                                            border.width: 1
                                            border.color: wpMa.containsMouse ? ov.s.accent : Qt.alpha(ov.s.fg, 0.15)

                                            ScreencopyView {
                                                anchors.fill: parent
                                                captureSource: wp.modelData.wayland ?? null
                                                live: false            // chụp 1 lần lúc mở overview
                                            }
                                            IconImage {
                                                readonly property string path: Quickshell.iconPath(DesktopEntries.heuristicLookup(wp.ipc?.class ?? "")?.icon ?? "", true)
                                                visible: path !== ""
                                                source: path
                                                anchors.centerIn: parent
                                                implicitSize: Math.min(36, parent.height * 0.45)
                                            }
                                        }

                                        MouseArea {
                                            id: wpMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                            drag.target: wp
                                            property bool moved: false
                                            property var target: null

                                            onPressed: { moved = false; target = null; cell.holding = true; }
                                            onPositionChanged: if (drag.active) { moved = true; target = wp.Drag.target; }
                                            onReleased: {
                                                cell.holding = false;
                                                if (!moved) { win.focusWin(wp.modelData); return; }
                                                if (target && target.wsId !== cell.wsId) win.moveWin(wp.modelData, target.wsId);
                                                // Trả cửa sổ về chỗ cũ (kéo làm mất binding x/y)
                                                wp.x = Qt.binding(() => wp.ox);
                                                wp.y = Qt.binding(() => wp.oy);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
