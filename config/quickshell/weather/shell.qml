// Widget thời tiết trên desktop (Hồ Chí Minh), màu theo theme Caelestia.
// Chạy: qs -c weather -d     Tắt: qs -c weather kill
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    // ---- Cấu hình ----
    readonly property string city: "Hồ Chí Minh"
    readonly property real lat: 0.0
    readonly property real lon: 0.0
    readonly property string tz: "UTC"
    readonly property int refreshMinutes: 15

    // ---- Màu lấy từ theme Caelestia ----
    property var c: ({})
    function col(name, fallback) { return c[name] ? "#" + c[name] : fallback }
    readonly property color fg: col("onSurface", "#dce8e6")
    readonly property color fgDim: col("onSurfaceVariant", "#a2adac")
    readonly property color accent: col("primary", "#9bd0cc")
    readonly property color bg: col("surfaceContainer", "#131b1a")

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/caelestia/scheme.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.c = JSON.parse(text()).colours ?? {} } catch (e) {}
        }
    }

    // ---- Dữ liệu thời tiết (open-meteo, không cần API key) ----
    property var cur: null
    property var days: []
    property string updated: ""

    function fetch() {
        const url = "https://api.open-meteo.com/v1/forecast"
            + `?latitude=${lat}&longitude=${lon}&timezone=${encodeURIComponent(tz)}`
            + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
            + "&forecast_days=5";
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status !== 200) { retry.start(); return; }
            try {
                const d = JSON.parse(xhr.responseText);
                cur = d.current;
                const out = [];
                for (let i = 0; i < d.daily.time.length; i++)
                    out.push({
                        date: new Date(d.daily.time[i] + "T00:00:00"),
                        code: d.daily.weather_code[i],
                        max: d.daily.temperature_2m_max[i],
                        min: d.daily.temperature_2m_min[i],
                        rain: d.daily.precipitation_probability_max[i]
                    });
                days = out;
                updated = Qt.formatTime(new Date(), "HH:mm");
            } catch (e) { retry.start() }
        };
        xhr.open("GET", url);
        xhr.send();
    }

    Timer { interval: root.refreshMinutes * 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.fetch() }
    Timer { id: retry; interval: 60000; onTriggered: root.fetch() }   // mất mạng lúc khởi động thì thử lại sau 1 phút

    // Mã thời tiết WMO -> [icon Material Symbols, mô tả]
    function info(code, day) {
        const d = day === undefined ? true : day;
        if (code === 0) return [d ? "clear_day" : "clear_night", "Trời quang"];
        if (code <= 2) return [d ? "partly_cloudy_day" : "partly_cloudy_night", "Ít mây"];
        if (code === 3) return ["cloud", "Nhiều mây"];
        if (code <= 48) return ["foggy", "Sương mù"];
        if (code <= 57) return ["rainy_light", "Mưa phùn"];
        if (code <= 65) return ["rainy", code >= 65 ? "Mưa to" : "Mưa"];
        if (code <= 67) return ["rainy_snow", "Mưa lạnh"];
        if (code <= 77) return ["weather_snowy", "Tuyết"];
        if (code <= 82) return ["rainy_heavy", "Mưa rào"];
        if (code <= 86) return ["weather_snowy", "Mưa tuyết"];
        return ["thunderstorm", "Dông"];
    }
    readonly property var dayNames: ["CN", "T2", "T3", "T4", "T5", "T6", "T7"]

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData

            WlrLayershell.namespace: "weather-widget"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors { top: true; right: true }
            margins { top: 40; right: 40 }

            implicitWidth: card.implicitWidth
            implicitHeight: card.implicitHeight
            visible: root.cur !== null

            Rectangle {
                id: card
                anchors.fill: parent
                implicitWidth: body.implicitWidth + 48
                implicitHeight: body.implicitHeight + 40
                radius: 24
                color: Qt.alpha(root.bg, 0.55)
                border.width: 1
                border.color: Qt.alpha(root.accent, 0.15)

                ColumnLayout {
                    id: body
                    anchors.centerIn: parent
                    spacing: 14

                    // Hiện tại
                    RowLayout {
                        spacing: 16
                        Text {
                            text: root.cur ? root.info(root.cur.weather_code, root.cur.is_day === 1)[0] : ""
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 72
                            color: root.accent
                        }
                        ColumnLayout {
                            spacing: 0
                            Text {
                                text: root.cur ? Math.round(root.cur.temperature_2m) + "°C" : ""
                                font { family: "Rubik"; pixelSize: 48; weight: Font.Medium }
                                color: root.fg
                            }
                            Text {
                                text: root.cur ? root.info(root.cur.weather_code, root.cur.is_day === 1)[1] : ""
                                font { family: "Rubik"; pixelSize: 17 }
                                color: root.fg
                            }
                        }
                        Item { Layout.fillWidth: true; Layout.minimumWidth: 12 }
                        ColumnLayout {
                            spacing: 3
                            Layout.alignment: Qt.AlignTop
                            Text {
                                Layout.alignment: Qt.AlignRight
                                text: root.city
                                font { family: "Rubik"; pixelSize: 17; weight: Font.Medium }
                                color: root.accent
                            }
                            Text {
                                Layout.alignment: Qt.AlignRight
                                text: root.cur ? "Cảm giác " + Math.round(root.cur.apparent_temperature) + "°" : ""
                                font { family: "Rubik"; pixelSize: 14 }
                                color: root.fgDim
                            }
                            Text {
                                Layout.alignment: Qt.AlignRight
                                text: root.cur ? "Ẩm " + root.cur.relative_humidity_2m + "% · Gió " + Math.round(root.cur.wind_speed_10m) + " km/h" : ""
                                font { family: "Rubik"; pixelSize: 14 }
                                color: root.fgDim
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.alpha(root.fgDim, 0.2) }

                    // Dự báo 5 ngày
                    RowLayout {
                        spacing: 22
                        Repeater {
                            model: root.days
                            ColumnLayout {
                                required property var modelData
                                required property int index
                                spacing: 2
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: index === 0 ? "Nay" : root.dayNames[modelData.date.getDay()]
                                    font { family: "Rubik"; pixelSize: 14; weight: Font.Medium }
                                    color: index === 0 ? root.accent : root.fg
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.info(modelData.code)[0]
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 28
                                    color: root.accent
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Math.round(modelData.max) + "° / " + Math.round(modelData.min) + "°"
                                    font { family: "Rubik"; pixelSize: 13 }
                                    color: root.fg
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "☂ " + (modelData.rain ?? 0) + "%"
                                    font { family: "Rubik"; pixelSize: 12 }
                                    color: root.fgDim
                                }
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: "Cập nhật " + root.updated
                        font { family: "Rubik"; pixelSize: 11 }
                        color: Qt.alpha(root.fgDim, 0.7)
                    }
                }
            }
        }
    }
}
