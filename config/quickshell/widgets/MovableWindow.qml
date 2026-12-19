// Cửa sổ widget trên desktop kéo thả được bằng chuột.
//  - Giữ chuột trái để kéo. Thả ra thì vị trí được lưu (positions.json).
//  - Nhấp đúp để đưa về chỗ mặc định.
// Khi đang kéo, cửa sổ tạm phủ toàn màn hình (trong suốt, nằm dưới mọi cửa sổ)
// để toạ độ chuột ổn định, thẻ được vẽ tại (dragX, dragY).
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: w

    required property var s
    required property string key
    property real defTop: 40
    property real defRight: 40
    property bool alignLeft: false        // true: chỗ mặc định tính từ mép trái (defLeft) thay vì mép phải
    property real defLeft: 40
    property real cardW: 0
    property real cardH: 0
    // Chiều cao cửa sổ dành sẵn (>= cardH). Thẻ co giãn bên trong mà cửa sổ không phải
    // đổi kích thước mỗi khung hình (giống Caelestia) -> animation mượt. Phần thừa
    // trong suốt và không nhận chuột (mask bên dưới).
    property real reserveH: 0
    property bool movable: s?.widgetsMovable ?? true          // false: khoá vị trí, không kéo/nhấp đúp được
    default property alias content: holder.data

    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    readonly property var saved: s.positions[key] ?? null
    property bool dragging: false
    property real dragX: 0
    property real dragY: 0
    // Chỉ vẽ thẻ ở (dragX, dragY) khi cửa sổ đã thật sự phủ toàn màn hình
    readonly property bool full: dragging && width >= screen.width - 1

    anchors {
        top: true
        bottom: dragging
        left: dragging || saved !== null || alignLeft
        right: dragging || (saved === null && !alignLeft)
    }
    margins {
        top: dragging ? 0 : (saved ? Math.max(0, Math.min(saved.y, screen.height - cardH)) : defTop)
        left: dragging ? 0 : (saved ? Math.max(0, Math.min(saved.x, screen.width - cardW)) : (alignLeft ? defLeft : 0))
        right: dragging || saved ? 0 : defRight
    }
    implicitWidth: cardW
    implicitHeight: Math.max(cardH, reserveH)
    mask: Region { item: holder }

    Item {
        id: holder
        x: w.full ? w.dragX : 0
        y: w.full ? w.dragY : 0
        width: w.cardW
        height: w.cardH

        MouseArea {
            id: drag
            anchors.fill: parent
            enabled: w.movable
            hoverEnabled: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            property real px
            property real py

            onPressed: m => {
                px = m.x;
                py = m.y;
                w.dragX = w.saved ? w.saved.x : (w.alignLeft ? w.defLeft : w.screen.width - w.cardW - w.defRight);
                w.dragY = w.saved ? w.saved.y : w.defTop;
                w.dragging = true;
            }
            onPositionChanged: m => {
                if (!pressed || !w.full)
                    return;
                // m.x tính theo chính thẻ, nên chỉ cần cộng phần chênh lệch
                w.dragX = Math.max(0, Math.min(w.screen.width - w.cardW, w.dragX + m.x - px));
                w.dragY = Math.max(0, Math.min(w.screen.height - w.cardH, w.dragY + m.y - py));
            }
            onReleased: {
                w.s.setPos(w.key, w.dragX, w.dragY);
                w.dragging = false;
            }
            onDoubleClicked: w.s.clearPos(w.key)
        }
    }
}
