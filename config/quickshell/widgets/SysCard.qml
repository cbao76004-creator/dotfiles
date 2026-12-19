// Thẻ thông số phần cứng trên desktop, nằm dưới thẻ thời tiết (góc phải).
// Số liệu: sysstat.sh (CPU, RAM, mạng, nhiệt CPU, ổ đĩa) + nvidia-smi (GPU), cập nhật mỗi 2 giây.
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: sys
    required property var s

    // ---------- Số liệu ----------
    property real cpu: 0
    property real cpuTemp: 0
    property real memTotal: 0
    property real memUsed: 0
    property real diskUsed: 0
    property real diskTotal: 0
    property real rxRate: 0
    property real txRate: 0
    property bool hasGpu: false
    property real gpu: 0
    property real gpuTemp: 0
    property real vramUsed: 0
    property real vramTotal: 0
    property real gpuPower: 0
    property real gpuFan: 0

    property var last: ({})

    // Tải sẵn danh sách để cửa sổ đã đủ cao trước lần bấm đầu tiên
    Component.onCompleted: { diskProc.running = true; vramAppsProc.running = true; }

    // ---------- Chi tiết khi bấm ----------
    property bool vramOpen: false
    property bool diskOpen: false
    property var vramApps: []      // [{name, mib, n}]
    property var disks: []         // [{name, model, size, parts:[{name, label, fstype, mount, used, size}]}]

    Process {
        id: vramAppsProc
        command: [Quickshell.shellDir + "/vramapps.sh"]
        stdout: StdioCollector {
            onStreamFinished: sys.vramApps = text.trim().split("\n").filter(l => l).map(l => {
                const p = l.split(" ");
                return { mib: +p[0], name: p[1], n: +p[2] };
            })
        }
    }
    Timer {
        interval: 3000; repeat: true; triggeredOnStart: true
        running: sys.vramOpen
        onTriggered: vramAppsProc.running = true
    }

    Process {
        id: diskProc
        command: ["lsblk", "-bJ", "-o", "NAME,LABEL,MODEL,SIZE,FSTYPE,FSUSED,FSSIZE,MOUNTPOINTS,TYPE"]
        stdout: StdioCollector {
            onStreamFinished: {
                let j;
                try { j = JSON.parse(text); } catch (e) { return; }
                const out = [];
                for (const d of j.blockdevices || []) {
                    if (d.type !== "disk" || d.size === 0 || d.name.startsWith("zram")) continue;
                    const parts = [];
                    const walk = n => {
                        for (const c of n.children || []) {
                            const mp = (c.mountpoints || []).filter(m => m);
                            if (c.fstype && !parts.some(x => x.name === c.name) && c.fstype !== "LVM2_member" && c.fstype !== "swap" && c.fstype !== "crypto_LUKS")
                                parts.push({ name: c.name, label: c.label || "", fstype: c.fstype,
                                             mount: mp.length ? mp.sort((a, b) => a.length - b.length)[0] : "",
                                             used: +(c.fsused || 0), size: +(c.fssize || c.size) });
                            walk(c);
                        }
                    };
                    walk(d);
                    out.push({ name: d.name, model: (d.model || d.name).trim(), size: +d.size, parts: parts });
                }
                sys.disks = out;
            }
        }
    }
    Timer {
        interval: 10000; repeat: true; triggeredOnStart: true
        running: sys.diskOpen
        onTriggered: diskProc.running = true
    }

    function handle(line) {
        const p = line.trim().split(/\s+/);
        const now = Date.now();
        switch (p[0]) {
        case "cpu": {
            const total = +p[1], idle = +p[2];
            if (last.cpuTotal !== undefined && total > last.cpuTotal)
                cpu = 100 * (1 - (idle - last.cpuIdle) / (total - last.cpuTotal));
            last.cpuTotal = total; last.cpuIdle = idle;
            break;
        }
        case "mem": memTotal = +p[1]; memUsed = +p[2]; break;
        case "net": {
            const rx = +p[1], tx = +p[2];
            if (last.netT !== undefined) {
                const dt = (now - last.netT) / 1000;
                rxRate = Math.max(0, (rx - last.rx) / dt);
                txRate = Math.max(0, (tx - last.tx) / dt);
            }
            last.rx = rx; last.tx = tx; last.netT = now;
            break;
        }
        case "ctemp": cpuTemp = +p[1] / 1000; break;
        case "disk": diskUsed = +p[1]; diskTotal = +p[2]; break;
        }
    }

    Process {
        id: statProc
        running: true
        command: [Quickshell.shellDir + "/sysstat.sh"]
        stdout: SplitParser { onRead: line => sys.handle(line) }
        onRunningChanged: if (!running) restartStat.start()
    }
    Timer { id: restartStat; interval: 5000; onTriggered: statProc.running = true }

    Process {
        id: gpuProc
        running: true
        command: ["nvidia-smi",
            "--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw,fan.speed",
            "--format=csv,noheader,nounits", "-lms", "2000"]
        stdout: SplitParser {
            onRead: line => {
                const v = line.split(",").map(x => parseFloat(x));
                if (v.length < 6 || isNaN(v[0])) return;
                sys.hasGpu = true;
                sys.gpu = v[0]; sys.gpuTemp = v[1];
                sys.vramUsed = v[2] * 1048576; sys.vramTotal = v[3] * 1048576;
                sys.gpuPower = isNaN(v[4]) ? 0 : v[4];
                sys.gpuFan = isNaN(v[5]) ? 0 : v[5];
            }
        }
        onRunningChanged: if (!running) restartGpu.start()
    }
    Timer { id: restartGpu; interval: 10000; onTriggered: gpuProc.running = true }

    function gib(b) { return (b / 1073741824).toFixed(1) }
    function rate(b) {
        if (b >= 1048576) return (b / 1048576).toFixed(1) + " MB/s";
        if (b >= 1024) return Math.round(b / 1024) + " KB/s";
        return Math.round(b) + " B/s";
    }
    function loadColor(v) {
        return v >= 90 ? s.col("error", "#ffb4ab") : v >= 70 ? s.col("tertiary", "#d5efff") : s.accent;
    }

    // ---------- Giao diện ----------
    Variants {
        model: Quickshell.screens

        MovableWindow {
            required property var modelData
            screen: modelData
            s: sys.s
            key: "sysinfo"
            defTop: 329                         // mặc định: ngay dưới thẻ thời tiết
            cardW: card.implicitWidth
            cardH: card.implicitHeight
            // Đủ chỗ cho cả 2 danh sách cùng mở (+40 cho độ nảy của animation)
            reserveH: card.implicitHeight - vramWrap.h - diskWrap.h + vramList.implicitHeight + diskList.implicitHeight + 24 + 40

            WlrLayershell.namespace: "sysinfo-widget"

            Rectangle {
                id: card
                anchors.fill: parent
                implicitWidth: 426
                implicitHeight: body.implicitHeight + 40
                radius: 24
                color: Qt.alpha(sys.s.bg, 0.55)
                border.width: 1
                border.color: Qt.alpha(sys.s.accent, 0.15)

                ColumnLayout {
                    id: body
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20; leftMargin: 24; rightMargin: 24 }
                    spacing: 12

                    // Tiêu đề
                    RowLayout {
                        spacing: 8
                        Text {
                            text: "monitoring"
                            font.family: "Material Symbols Rounded"; font.pixelSize: 20
                            color: sys.s.accent
                        }
                        Text {
                            text: "System"
                            font { family: "Rubik"; pixelSize: 16; weight: Font.Medium }
                            color: sys.s.fg
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "↓ " + sys.rate(sys.rxRate) + "   ↑ " + sys.rate(sys.txRate)
                            font { family: "Rubik"; pixelSize: 12 }
                            color: sys.s.fgDim
                        }
                    }

                    // 3 vòng đo
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Ring { Layout.fillWidth: true; value: sys.cpu; label: "CPU"; sub: Math.round(sys.cpuTemp) + "°C" }
                        Ring { Layout.fillWidth: true; value: sys.gpu; label: "GPU"; sub: sys.hasGpu ? Math.round(sys.gpuTemp) + "°C" : "--"; visible: sys.hasGpu }
                        Ring {
                            Layout.fillWidth: true
                            value: sys.memTotal > 0 ? 100 * sys.memUsed / sys.memTotal : 0
                            label: "RAM"; sub: sys.gib(sys.memUsed) + " / " + sys.gib(sys.memTotal) + " GiB"
                        }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.alpha(sys.s.fgDim, 0.2) }

                    // Thanh chi tiết
                    Bar {
                        visible: sys.hasGpu
                        icon: "memory"; label: "VRAM"
                        value: sys.vramTotal > 0 ? sys.vramUsed / sys.vramTotal : 0
                        text: sys.gib(sys.vramUsed) + " / " + sys.gib(sys.vramTotal) + " GiB"
                        open: sys.vramOpen
                        onClicked: sys.vramOpen = !sys.vramOpen
                    }
                    // Danh sách app chiếm VRAM
                    Item {
                        id: vramWrap
                        Layout.fillWidth: true
                        Layout.leftMargin: 24
                        // Chiều cao trượt mềm theo nội dung (đóng = 0), kèm mờ dần
                        property real h: sys.hasGpu && sys.vramOpen ? vramList.implicitHeight : 0
                        Behavior on h { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.38, 1.21, 0.22, 1.0, 1, 1] } }
                        Layout.preferredHeight: h
                        visible: h > 0.5
                        clip: true
                        opacity: sys.vramOpen ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] } }
                    ColumnLayout {
                        id: vramList
                        anchors { left: parent.left; right: parent.right }
                        spacing: 4
                        Text {
                            visible: sys.vramApps.length === 0
                            text: "Đang tải…"
                            font { family: "Rubik"; pixelSize: 12 } color: sys.s.fgDim
                        }
                        Repeater {
                            model: sys.vramApps
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8
                                Text {
                                    text: modelData.name + (modelData.n > 1 ? " ×" + modelData.n : "")
                                    font { family: "Rubik"; pixelSize: 12 } color: sys.s.fg
                                    elide: Text.ElideRight; Layout.fillWidth: true
                                }
                                Rectangle {
                                    implicitWidth: 90; implicitHeight: 4; radius: 2
                                    color: Qt.alpha(sys.s.fgDim, 0.18)
                                    Rectangle {
                                        height: parent.height; radius: 2
                                        width: parent.width * Math.min(1, modelData.mib * 1048576 / Math.max(1, sys.vramTotal))
                                        color: sys.s.accent
                                    }
                                }
                                Text {
                                    text: modelData.mib + " MiB"
                                    horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 64
                                    font { family: "Rubik"; pixelSize: 12 } color: sys.s.fgDim
                                }
                            }
                        }
                    }
                    }
                    Bar {
                        icon: "hard_drive"; label: "Disk /"
                        value: sys.diskTotal > 0 ? sys.diskUsed / sys.diskTotal : 0
                        text: sys.gib(sys.diskUsed) + " / " + sys.gib(sys.diskTotal) + " GiB"
                        open: sys.diskOpen
                        onClicked: sys.diskOpen = !sys.diskOpen
                    }
                    // Danh sách ổ đĩa
                    Item {
                        id: diskWrap
                        Layout.fillWidth: true
                        Layout.leftMargin: 24
                        // Chiều cao trượt mềm theo nội dung (đóng = 0), kèm mờ dần
                        property real h: sys.diskOpen ? diskList.implicitHeight : 0
                        Behavior on h { NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.38, 1.21, 0.22, 1.0, 1, 1] } }
                        Layout.preferredHeight: h
                        visible: h > 0.5
                        clip: true
                        opacity: sys.diskOpen ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] } }
                    ColumnLayout {
                        id: diskList
                        anchors { left: parent.left; right: parent.right }
                        spacing: 8
                        Text {
                            visible: sys.disks.length === 0
                            text: "Đang tải…"
                            font { family: "Rubik"; pixelSize: 12 } color: sys.s.fgDim
                        }
                        Repeater {
                            model: sys.disks
                            ColumnLayout {
                                id: dsk
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 3
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text {
                                        text: dsk.modelData.model + "  (" + dsk.modelData.name + ")"
                                        font { family: "Rubik"; pixelSize: 12; weight: Font.Medium } color: sys.s.fg
                                        elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                    Text {
                                        text: sys.gib(dsk.modelData.size) + " GiB"
                                        font { family: "Rubik"; pixelSize: 12 } color: sys.s.fgDim
                                    }
                                }
                                Repeater {
                                    model: dsk.modelData.parts
                                    ColumnLayout {
                                        id: prt
                                        required property var modelData
                                        readonly property bool mounted: modelData.mount !== ""
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 10
                                        spacing: 2
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Text {
                                                text: (prt.modelData.label || prt.modelData.name) + " · " + prt.modelData.fstype
                                                      + (prt.mounted ? "  " + prt.modelData.mount : "  (chưa mount)")
                                                font { family: "Rubik"; pixelSize: 11 } color: sys.s.fgDim
                                                elide: Text.ElideRight; Layout.fillWidth: true
                                            }
                                            Text {
                                                text: prt.mounted ? sys.gib(prt.modelData.used) + " / " + sys.gib(prt.modelData.size) + " GiB"
                                                                  : sys.gib(prt.modelData.size) + " GiB"
                                                font { family: "Rubik"; pixelSize: 11 } color: sys.s.fgDim
                                            }
                                        }
                                        Rectangle {
                                            visible: prt.mounted
                                            Layout.fillWidth: true
                                            implicitHeight: 3; radius: 2
                                            color: Qt.alpha(sys.s.fgDim, 0.18)
                                            Rectangle {
                                                height: parent.height; radius: 2
                                                width: parent.width * Math.min(1, prt.modelData.used / Math.max(1, prt.modelData.size))
                                                color: sys.loadColor(100 * prt.modelData.used / Math.max(1, prt.modelData.size))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    }
                    RowLayout {
                        visible: sys.hasGpu
                        spacing: 8
                        Text { text: "bolt"; font.family: "Material Symbols Rounded"; font.pixelSize: 16; color: sys.s.accent }
                        Text { text: "GPU " + Math.round(sys.gpuPower) + " W"; font { family: "Rubik"; pixelSize: 13 } color: sys.s.fg }
                        Item { Layout.fillWidth: true }
                        Text { text: "mode_fan"; font.family: "Material Symbols Rounded"; font.pixelSize: 16; color: sys.s.accent }
                        Text { text: "Fan " + Math.round(sys.gpuFan) + "%"; font { family: "Rubik"; pixelSize: 13 } color: sys.s.fg }
                    }
                }
            }
        }
    }

    // Vòng đo % (270°), đổi màu khi tải cao
    component Ring: Item {
        id: ring
        property real value: 0
        property string label
        property string sub
        property real shown: value
        Behavior on shown { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
        readonly property color c: sys.loadColor(value)
        implicitHeight: 136

        Shape {
            id: arc
            width: 92; height: 92
            anchors.horizontalCenter: parent.horizontalCenter
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.alpha(sys.s.fgDim, 0.18); strokeWidth: 8
                fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 46; centerY: 46; radiusX: 40; radiusY: 40; startAngle: 135; sweepAngle: 270 }
            }
            ShapePath {
                strokeColor: ring.c; strokeWidth: 8
                fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 46; centerY: 46; radiusX: 40; radiusY: 40; startAngle: 135; sweepAngle: Math.max(0.1, 270 * Math.min(1, ring.shown / 100)) }
            }
            Text {
                anchors.centerIn: parent
                text: Math.round(ring.value) + "%"
                font { family: "Rubik"; pixelSize: 20; weight: Font.Medium }
                color: sys.s.fg
            }
        }
        Text {
            id: lbl
            anchors { top: arc.bottom; topMargin: 2; horizontalCenter: parent.horizontalCenter }
            text: ring.label
            font { family: "Rubik"; pixelSize: 14; weight: Font.Medium }
            color: ring.c
        }
        Text {
            anchors { top: lbl.bottom; horizontalCenter: parent.horizontalCenter }
            text: ring.sub
            font { family: "Rubik"; pixelSize: 12 }
            color: sys.s.fgDim
        }
    }

    // Dòng có thanh tiến độ
    component Bar: Item {
        id: bar
        property string icon
        property string label
        property string text
        property real value: 0
        property bool open: false
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: barCol.implicitHeight

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: bar.clicked()
        }
    ColumnLayout {
        id: barCol
        anchors { left: parent.left; right: parent.right }
        spacing: 5
        RowLayout {
            spacing: 8
            Text { text: bar.icon; font.family: "Material Symbols Rounded"; font.pixelSize: 16; color: sys.s.accent }
            Text { text: bar.label; font { family: "Rubik"; pixelSize: 13 } color: sys.s.fg }
            Item { Layout.fillWidth: true }
            Text { text: bar.text; font { family: "Rubik"; pixelSize: 12 } color: sys.s.fgDim }
            Text {
                text: bar.open ? "expand_less" : "expand_more"
                font.family: "Material Symbols Rounded"; font.pixelSize: 16; color: sys.s.fgDim
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 5; radius: 3
            color: Qt.alpha(sys.s.fgDim, 0.18)
            Rectangle {
                height: parent.height; radius: 3
                width: parent.width * Math.min(1, Math.max(0, bar.value))
                color: sys.loadColor(bar.value * 100)
                Behavior on width { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
            }
        }
    }
    }
}
