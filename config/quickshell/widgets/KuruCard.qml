// Ảnh động kurukuru trên desktop (nằm trên hình nền, dưới mọi cửa sổ).
//  - Giữ chuột trái để kéo, nhấp đúp để về chỗ mặc định (MovableWindow).
//  - Đổi kích thước: sửa `size`. Đổi ảnh: thay file trong assets/.
import QtQuick
import Quickshell

Variants {
    id: kc
    required property var s
    model: Quickshell.screens

    // Chiều rộng ảnh trên màn hình (px). Ảnh gốc 399x337.
    readonly property int size: 200

    MovableWindow {
        required property var modelData
        screen: modelData
        s: kc.s
        key: "kurukuru"
        defTop: 640                             // mặc định: bên phải, dưới thẻ hệ thống
        cardW: gif.width
        cardH: gif.height

        AnimatedImage {
            id: gif
            source: Qt.resolvedUrl("assets/kurukuru.gif")
            width: kc.size
            height: Math.round(kc.size * sourceSize.height / Math.max(1, sourceSize.width))
            fillMode: Image.PreserveAspectFit
            smooth: true
            playing: true
        }
    }
}
