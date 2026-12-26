pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Weather for the bar module "weather". Data from wttr.in through `curl` (no account, no key).
// Settings window > Top bar > Weather: city (empty = guessed from your IP address), units, refresh time.
// It only runs while the module is on, and asks at most every Settings.weatherMinutes.
Singleton {
    id: root

    readonly property bool wanted: Config.has("weather") || Ui.shown === "weather"

    property bool ok: false
    property bool loading: false
    property string error: ""
    property string place: ""
    property string temp: ""            // "+24°C"
    property string feels: ""
    property string condition: ""       // "Partly cloudy"
    property string humidity: ""
    property string wind: ""
    property double updated: 0

    // Nerd Font (Material) weather icons, picked from the condition text
    function iconFor(cond) {
        const c = String(cond).toLowerCase();
        const g = cp => Theme.glyph(cp);
        if (/thunder/.test(c)) return g(0xf0593);
        if (/blizzard|snow|sleet|ice|flurr/.test(c)) return g(0xf0598);
        if (/heavy rain|torrential|pouring|shower/.test(c)) return g(0xf0596);
        if (/rain|drizzle/.test(c)) return g(0xf0597);
        if (/fog|mist|haze/.test(c)) return g(0xf0591);
        if (/overcast|cloudy/.test(c) && !/partly/.test(c)) return g(0xf0590);
        if (/partly|few clouds|scattered/.test(c)) return g(0xf0595);
        if (/clear/.test(c)) { const h = new Date().getHours(); return (h >= 20 || h < 6) ? g(0xf0594) : g(0xf0599); }
        if (/sunny/.test(c)) return g(0xf0599);
        if (/wind/.test(c)) return g(0xf059d);
        return g(0xf0595);
    }
    readonly property string icon: ok ? iconFor(condition) : Theme.glyph(0xf0590)
    readonly property string label: ok ? temp.replace(/^\+/, "") : "--"

    function refresh() {
        if (proc.running) return;
        loading = true;
        error = "";
        proc.running = true;
    }

    Process {
        id: proc
        // %l place | %t temperature | %f feels like | %C condition | %h humidity | %w wind
        command: ["curl", "-fsS", "-m", "15", "-A", "marwatu-shell",
                  "https://wttr.in/" + encodeURIComponent(Settings.weatherCity.trim()) + "?format=" + encodeURIComponent("%l|%t|%f|%C|%h|%w") + "&" + Settings.weatherUnits]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                const f = text.trim().split("|");
                if (f.length >= 6 && f[1].trim() !== "" && !/unknown|sorry/i.test(text)) {
                    root.place = f[0].trim();
                    root.temp = f[1].trim();
                    root.feels = f[2].trim();
                    root.condition = f[3].trim();
                    root.humidity = f[4].trim();
                    root.wind = f[5].trim();
                    root.updated = Date.now();
                    root.ok = true;
                    root.error = "";
                } else if (text.trim() !== "") {
                    root.error = "No weather found for “" + Settings.weatherCity + "”";
                }
            }
        }
        onExited: code => {
            root.loading = false;
            if (code !== 0 && !root.ok) root.error = code === 127 ? "curl is not installed" : "No answer from wttr.in (offline?)";
        }
    }

    Timer {
        interval: Math.max(10, Settings.weatherMinutes) * 60000
        running: root.wanted
        repeat: true
        onTriggered: root.refresh()
    }
    Timer { interval: 15000; running: root.wanted && !root.ok && root.updated === 0; onTriggered: root.refresh() }    // first fetch shortly after the bar is up
    // a changed city / unit: ask again
    Connections {
        target: Settings
        function onWeatherCityChanged()  { if (root.wanted) root.refresh(); }
        function onWeatherUnitsChanged() { if (root.wanted) root.refresh(); }
    }
}
