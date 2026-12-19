// Widget desktop riêng (chạy cạnh Caelestia): thẻ thời tiết + dynamic island.
// Chạy: qs -c widgets -n -d     Tắt: qs -c widgets kill
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    // ---- Cấu hình ----
    readonly property string city: "Your City"
    readonly property real lat: 0.0
    readonly property real lon: 0.0
    readonly property string tz: "UTC"
    readonly property int refreshMinutes: 15

    // ---- Màu lấy từ theme Caelestia (tự đổi theo hình nền) ----
    property var c: ({})
    function col(name, fallback) { return c[name] ? "#" + c[name] : fallback }
    readonly property color fg: col("onSurface", "#dce8e6")
    readonly property color fgDim: col("onSurfaceVariant", "#a2adac")
    readonly property color accent: col("primary", "#9bd0cc")
    readonly property color onAccent: col("onPrimary", "#0d4845")
    readonly property color bg: col("surfaceContainer", "#131b1a")

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/caelestia/scheme.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.c = JSON.parse(text()).colours ?? {} } catch (e) {}
        }
    }

    // ---- Vị trí các thẻ đã kéo thả (MovableWindow) ----
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/quickshell-widgets"
    property var positions: ({})
    property bool overviewOpen: false     // Overview.qml đang mở: island biến thành ô tìm kiếm
    property string ovQuery: ""           // chữ gõ trong ô tìm kiếm của island
    property var overview: null           // Overview.qml tự gán: island gọi move/activateSel/close
    FileView {
        id: posFile
        path: root.stateDir + "/positions.json"
        printErrors: false
        onLoaded: {
            try { root.positions = JSON.parse(text()) ?? {} } catch (e) {}
        }
    }
    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", stateDir])

    // ---- Bật/tắt kéo thả widget (nút ở trang 3 của island), lưu qua lần khởi động ----
    property bool widgetsMovable: true
    FileView {
        id: moveFile
        path: root.stateDir + "/movable"
        printErrors: false
        onLoaded: root.widgetsMovable = text().trim() !== "0"
    }
    function setMovable(v) {
        widgetsMovable = v;
        moveFile.setText(v ? "1" : "0");
    }
    function setPos(key, x, y) {
        const p = Object.assign({}, positions);
        p[key] = { x: Math.round(x), y: Math.round(y) };
        positions = p;
        posFile.setText(JSON.stringify(positions, null, 2));
    }
    function clearPos(key) {
        const p = Object.assign({}, positions);
        delete p[key];
        positions = p;
        posFile.setText(JSON.stringify(positions, null, 2));
    }

    // ---- Thời tiết (open-meteo, không cần API key) ----
    property var cur: null
    property var days: []
    property string updated: ""

    property int fails: 0
    property int reqId: 0
    property var xhrCur: null

    function fail() {
        fails++;
        retry.interval = Math.min(5000 * fails, 60000);   // 5s, 10s, 15s... tối đa 60s
        retry.restart();
    }

    function fetch() {
        const id = ++reqId;
        const url = "https://api.open-meteo.com/v1/forecast"
            + `?latitude=${lat}&longitude=${lon}&timezone=${encodeURIComponent(tz)}`
            + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
            + "&forecast_days=5";
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || id !== reqId) return;
            watchdog.stop();
            if (xhr.status !== 200) { fail(); return; }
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
                fails = 0;
            } catch (e) { fail() }
        };
        xhrCur = xhr;
        xhr.open("GET", url);
        xhr.send();
        watchdog.restart();
    }

    Timer { interval: root.refreshMinutes * 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.fetch() }
    Timer { id: retry; interval: 5000; onTriggered: root.fetch() }   // mất mạng lúc khởi động: thử lại nhanh, giãn dần
    // request treo (DNS/mạng chưa lên) thì hủy sau 10s rồi thử lại
    Timer { id: watchdog; interval: 10000; onTriggered: { root.reqId++; if (root.xhrCur) root.xhrCur.abort(); root.fail(); } }

    // Mã thời tiết WMO -> [icon Material Symbols, mô tả]
    function info(code, day) {
        const d = day === undefined ? true : day;
        if (code === 0) return [d ? "clear_day" : "clear_night", "Clear sky"];
        if (code <= 2) return [d ? "partly_cloudy_day" : "partly_cloudy_night", "Partly cloudy"];
        if (code === 3) return ["cloud", "Overcast"];
        if (code <= 48) return ["foggy", "Fog"];
        if (code <= 57) return ["rainy_light", "Drizzle"];
        if (code <= 65) return ["rainy", code >= 65 ? "Heavy rain" : "Rain"];
        if (code <= 67) return ["rainy_snow", "Freezing rain"];
        if (code <= 77) return ["weather_snowy", "Snow"];
        if (code <= 82) return ["rainy_heavy", "Rain showers"];
        if (code <= 86) return ["weather_snowy", "Snow showers"];
        return ["thunderstorm", "Thunderstorm"];
    }
    readonly property var dayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    WeatherCard { s: root }
    SysCard { s: root }
    Island { s: root }
    KuruCard { s: root }
    PhotoCard { s: root }
    Overview { s: root }
    DateCard { s: root }
}
