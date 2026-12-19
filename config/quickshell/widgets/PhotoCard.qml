// Khung ảnh trên desktop, mặc định ở góc dưới bên trái.
//  - Chuột phải: chọn ảnh (zenity). Hỗ trợ png/jpg/webp/bmp và gif động.
//  - Lăn chuột: phóng to / thu nhỏ (lưu lại).
//  - Giữ chuột trái để kéo, nhấp đúp để về chỗ mặc định (MovableWindow).
// Ảnh và kích thước lưu ở ~/.local/state/quickshell-widgets/photo.json
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Scope {
    id: pc
    required property var s

    readonly property int minSize: 120
    readonly property int maxSize: 1200
    readonly property int step: 20

    property string path: ""
    property int size: 320               // chiều rộng khung (px)

    FileView {
        id: cfg
        path: pc.s.stateDir + "/photo.json"
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(text());
                pc.path = j.path ?? "";
                pc.size = Math.max(pc.minSize, Math.min(pc.maxSize, j.size ?? 320));
            } catch (e) {}
        }
    }
    function save() { cfg.setText(JSON.stringify({ path: pc.path, size: pc.size }, null, 2)) }
    Timer { id: saveDelay; interval: 400; onTriggered: pc.save() }   // lăn chuột liên tục: chỉ ghi file 1 lần

    Process {
        id: picker
        command: ["zenity", "--file-selection", "--title=Choose an image",
            "--file-filter=Images | *.png *.jpg *.jpeg *.webp *.bmp *.gif *.PNG *.JPG *.JPEG *.WEBP *.GIF"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim();
                if (f !== "") { pc.path = f; pc.save(); }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        MovableWindow {
            id: win
            required property var modelData
            screen: modelData
            s: pc.s
            key: "photo"
            alignLeft: true
            defLeft: 90                                  // chừa thanh bar Caelestia bên trái
            defTop: screen.height - cardH - 40           // mặc định: góc dưới bên trái
            cardW: frame.width
            cardH: frame.height

            ClippingRectangle {
                id: frame
                readonly property bool hasImg: loader.item !== null && loader.item.status === Image.Ready
                // implicitWidth/Height = kích thước ảnh thật sau khi giải mã (sourceSize chỉ là giá trị mình đặt, height = 0)
                readonly property real ratio: hasImg && loader.item.implicitWidth > 0
                    ? loader.item.implicitHeight / loader.item.implicitWidth : 0.75
                width: pc.size
                height: Math.round(pc.size * ratio)
                radius: 24
                color: Qt.alpha(pc.s.bg, 0.55)
                border.width: 1
                border.color: Qt.alpha(pc.s.accent, 0.15)

                Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                Loader {
                    id: loader
                    anchors.fill: parent
                    active: pc.path !== ""
                    sourceComponent: /\.gif$/i.test(pc.path) ? gifComp : imgComp
                }
                Component {
                    id: imgComp
                    Image {
                        source: "file://" + pc.path
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true; mipmap: true
                        sourceSize.width: 1600                  // giới hạn độ phân giải giải mã cho đỡ tốn RAM
                    }
                }
                Component {
                    id: gifComp
                    AnimatedImage {
                        source: "file://" + pc.path
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        playing: true
                    }
                }

                // Chưa có ảnh / ảnh lỗi
                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    visible: !frame.hasImg
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "add_photo_alternate"
                        font { family: "Material Symbols Rounded"; pixelSize: 48 }
                        color: pc.s.fgDim
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Right-click to choose an image"
                        font { family: "Rubik"; pixelSize: 14 }
                        color: pc.s.fgDim
                    }
                }

                // Chuột phải: chọn ảnh. Chuột trái vẫn đi xuống MovableWindow để kéo.
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: if (!picker.running) picker.running = true
                }
                WheelHandler {
                    onWheel: e => {
                        const d = e.angleDelta.y > 0 ? pc.step : -pc.step;
                        pc.size = Math.max(pc.minSize, Math.min(pc.maxSize, pc.size + d));
                        saveDelay.restart();
                    }
                }
            }
        }
    }
}
