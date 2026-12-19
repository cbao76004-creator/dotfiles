// Thẻ thời tiết góc trên bên phải. Dữ liệu và màu lấy từ shell.qml (s).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

Variants {
    id: wc
    required property var s
    model: Quickshell.screens

    MovableWindow {
        required property var modelData
        screen: modelData
        s: wc.s
        key: "weather"
        defTop: 40
        cardW: card.implicitWidth
        cardH: card.implicitHeight

        WlrLayershell.namespace: "weather-widget"
        visible: wc.s.cur !== null

        Rectangle {
            id: card
            anchors.fill: parent
            implicitWidth: 426   // rộng bằng thẻ hệ thống (SysCard)
            implicitHeight: body.implicitHeight + 40
            radius: 24
            color: Qt.alpha(s.bg, 0.55)
            border.width: 1
            border.color: Qt.alpha(s.accent, 0.15)

            ColumnLayout {
                id: body
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 24; rightMargin: 24 }
                spacing: 14

                // Hiện tại
                RowLayout {
                    spacing: 16
                    Text {
                        text: s.cur ? s.info(s.cur.weather_code, s.cur.is_day === 1)[0] : ""
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 72
                        color: s.accent
                    }
                    ColumnLayout {
                        spacing: 0
                        Text {
                            text: s.cur ? Math.round(s.cur.temperature_2m) + "°C" : ""
                            font { family: "Rubik"; pixelSize: 48; weight: Font.Medium }
                            color: s.fg
                        }
                        Text {
                            text: s.cur ? s.info(s.cur.weather_code, s.cur.is_day === 1)[1] : ""
                            font { family: "Rubik"; pixelSize: 17 }
                            color: s.fg
                        }
                    }
                    Item { Layout.fillWidth: true; Layout.minimumWidth: 12 }
                    ColumnLayout {
                        spacing: 3
                        Layout.alignment: Qt.AlignTop
                        Text {
                            Layout.alignment: Qt.AlignRight
                            text: s.city
                            font { family: "Rubik"; pixelSize: 17; weight: Font.Medium }
                            color: s.accent
                        }
                        Text {
                            Layout.alignment: Qt.AlignRight
                            text: s.cur ? "Feels like " + Math.round(s.cur.apparent_temperature) + "°" : ""
                            font { family: "Rubik"; pixelSize: 14 }
                            color: s.fgDim
                        }
                        Text {
                            Layout.alignment: Qt.AlignRight
                            text: s.cur ? "Humidity " + s.cur.relative_humidity_2m + "%" : ""
                            font { family: "Rubik"; pixelSize: 14 }
                            color: s.fgDim
                        }
                        Text {
                            Layout.alignment: Qt.AlignRight
                            text: s.cur ? "Wind " + Math.round(s.cur.wind_speed_10m) + " km/h" : ""
                            font { family: "Rubik"; pixelSize: 14 }
                            color: s.fgDim
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.alpha(s.fgDim, 0.2) }

                // Dự báo 5 ngày
                RowLayout {
                    spacing: 22
                    Repeater {
                        model: s.days
                        ColumnLayout {
                            required property var modelData
                            required property int index
                            spacing: 2
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: index === 0 ? "Today" : s.dayNames[modelData.date.getDay()]
                                font { family: "Rubik"; pixelSize: 14; weight: Font.Medium }
                                color: index === 0 ? s.accent : s.fg
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: s.info(modelData.code)[0]
                                font.family: "Material Symbols Rounded"
                                font.pixelSize: 28
                                color: s.accent
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: Math.round(modelData.max) + "° / " + Math.round(modelData.min) + "°"
                                font { family: "Rubik"; pixelSize: 13 }
                                color: s.fg
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "☂ " + (modelData.rain ?? 0) + "%"
                                font { family: "Rubik"; pixelSize: 12 }
                                color: s.fgDim
                            }
                        }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: "Updated " + s.updated
                    font { family: "Rubik"; pixelSize: 11 }
                    color: Qt.alpha(s.fgDim, 0.7)
                }
            }
        }
    }
}
