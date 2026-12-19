// Thẻ ngày tháng năm (kính mờ), cỡ bằng thẻ thời tiết (426x272).
//  Trái: ngày lớn + thứ + tháng/năm. Phải: lịch tháng (tuần bắt đầu từ thứ Hai).
//  - Giữ chuột trái để kéo, nhấp đúp để về chỗ mặc định (MovableWindow).
//  - Lăn chuột: xem tháng trước / sau. Chuột phải: về tháng hiện tại.
// Kính mờ: layer rule namespace "date-widget" trong ~/.config/caelestia/hypr-user.lua
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

Variants {
    id: dc
    required property var s
    model: Quickshell.screens

    MovableWindow {
        id: win
        required property var modelData
        screen: modelData
        s: dc.s
        key: "date"
        alignLeft: true
        defLeft: 440
        defTop: 40
        cardW: card.width
        cardH: card.height

        WlrLayershell.namespace: "date-widget"

        SystemClock { id: clock; precision: SystemClock.Minutes }
        readonly property date today: clock.date
        property int monthOffset: 0                 // 0 = tháng hiện tại
        readonly property date shown: new Date(today.getFullYear(), today.getMonth() + monthOffset, 1)
        readonly property var loc: Qt.locale("en_GB")

        // 42 ô (6 tuần), tuần bắt đầu từ thứ Hai
        readonly property var days: {
            const y = shown.getFullYear(), m = shown.getMonth();
            const lead = (new Date(y, m, 1).getDay() + 6) % 7;
            const out = [];
            for (let i = 0; i < 42; i++) {
                const d = new Date(y, m, 1 - lead + i);
                out.push({
                    n: d.getDate(),
                    inMonth: d.getMonth() === m,
                    isToday: d.toDateString() === today.toDateString(),
                    weekend: d.getDay() === 0 || d.getDay() === 6
                });
            }
            return out;
        }

        Rectangle {
            id: card
            width: 426                                  // = thẻ thời tiết / hệ thống
            height: 272
            radius: 24
            color: Qt.alpha(dc.s.bg, 0.55)
            border.width: 1
            border.color: Qt.alpha(dc.s.accent, 0.15)

            RowLayout {
                anchors { fill: parent; margins: 20; leftMargin: 24 }
                spacing: 18

                // ---- Hôm nay ----
                ColumnLayout {
                    Layout.preferredWidth: 120
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2
                    Text {
                        text: win.today.getDate()
                        font { family: "Rubik"; pixelSize: 80; weight: Font.Medium }
                        color: dc.s.accent
                    }
                    Text {
                        text: win.loc.toString(win.today, "dddd")
                        font { family: "Rubik"; pixelSize: 20; weight: Font.Medium }
                        color: dc.s.fg
                    }
                    Text {
                        text: win.loc.toString(win.today, "MMMM")
                        font { family: "Rubik"; pixelSize: 15 }
                        color: dc.s.fgDim
                    }
                    Text {
                        text: win.today.getFullYear()
                        font { family: "Rubik"; pixelSize: 15 }
                        color: dc.s.fgDim
                    }
                }

                Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(dc.s.fgDim, 0.2) }

                // ---- Lịch tháng ----
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: win.loc.toString(win.shown, "MMMM yyyy")
                        font { family: "Rubik"; pixelSize: 14; weight: Font.Medium }
                        color: win.monthOffset === 0 ? dc.s.fg : dc.s.accent
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 7
                        rowSpacing: 0
                        columnSpacing: 0

                        Repeater {
                            model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                            Text {
                                required property string modelData
                                required property int index
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData
                                font { family: "Rubik"; pixelSize: 11; weight: Font.Medium }
                                color: index >= 5 ? Qt.alpha(dc.s.accent, 0.8) : dc.s.fgDim
                            }
                        }
                        Repeater {
                            model: win.days
                            Item {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 24; height: 24; radius: 12
                                    visible: modelData.isToday
                                    color: dc.s.accent
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.n
                                    font { family: "Rubik"; pixelSize: 12; weight: modelData.isToday ? Font.Bold : Font.Normal }
                                    color: modelData.isToday ? dc.s.onAccent
                                         : !modelData.inMonth ? Qt.alpha(dc.s.fgDim, 0.35)
                                         : modelData.weekend ? Qt.alpha(dc.s.accent, 0.85) : dc.s.fg
                                }
                            }
                        }
                    }
                }
            }

            // Chuột phải: về tháng hiện tại. Chuột trái vẫn đi xuống MovableWindow để kéo.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: win.monthOffset = 0
            }
            WheelHandler {
                onWheel: e => win.monthOffset += e.angleDelta.y > 0 ? -1 : 1
            }
        }
    }
}
