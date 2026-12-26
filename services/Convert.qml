pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Unit and currency converter for the launcher:   "5 km to mi"   "72 f in c"   "100 usd to mad"   "$20 in euro"   "=3 lb > kg"
// parse(text) returns null (not a conversion), { ok: false, msg } (looks like one but cannot be answered yet)
// or { ok: true, text: "5 km = 3.10686 mi", copy: "3.10686" }.
// Exchange rates come from open.er-api.com (free, no key; needs `curl`), are cached in the state folder for
// `ratesTtlHours` and fetched only when the launcher opens (ensureRates).
Singleton {
    id: root

    property int ratesTtlHours: 12
    property var rates: ({})            // code -> units per 1 USD
    property real ratesTime: 0          // ms since epoch
    property string ratesError: ""
    property bool fetching: false

    // ------------------------------------------------------------------ units
    // category -> unit factors to the base unit; names are lower case (data units also have exact, case-sensitive names)
    readonly property var table: build()
    function build() {
        const byName = {}, exact = {}, disp = {};
        function U(cat, factor, canon, names) {
            disp[canon] = canon;
            const all = [canon.toLowerCase()].concat(names ? names.split("|") : []);
            for (const n of all) {
                const k = n.toLowerCase();
                if (!byName[k]) byName[k] = [];
                byName[k].push({ cat: cat, f: factor, canon: canon });
            }
        }
        // length (m)
        U("len", 0.001, "mm", "millimeter|millimeters|millimetre|millimetres");
        U("len", 0.01, "cm", "centimeter|centimeters|centimetre|centimetres");
        U("len", 1, "m", "meter|meters|metre|metres");
        U("len", 1000, "km", "kilometer|kilometers|kilometre|kilometres");
        U("len", 0.0254, "in", "inch|inches|\"");
        U("len", 0.3048, "ft", "foot|feet|'");
        U("len", 0.9144, "yd", "yard|yards");
        U("len", 1609.344, "mi", "mile|miles");
        U("len", 1852, "nmi", "nautical mile|nautical miles");
        // mass (kg)
        U("mass", 1e-6, "mg", "milligram|milligrams");
        U("mass", 0.001, "g", "gram|grams|gramme|grammes");
        U("mass", 1, "kg", "kilo|kilos|kilogram|kilograms|kilogramme|kilogrammes");
        U("mass", 1000, "t", "tonne|tonnes|ton|tons|metric ton|metric tons");
        U("mass", 0.028349523125, "oz", "ounce|ounces");
        U("mass", 0.45359237, "lb", "lbs|pound|pounds");
        U("mass", 6.35029318, "st", "stone|stones");
        // volume (l)
        U("vol", 0.001, "ml", "milliliter|milliliters|millilitre|millilitres");
        U("vol", 0.01, "cl", "centiliter|centiliters|centilitre|centilitres");
        U("vol", 0.1, "dl", "deciliter|deciliters|decilitre|decilitres");
        U("vol", 1, "l", "liter|liters|litre|litres");
        U("vol", 1000, "m3", "cubic meter|cubic meters|cubic metre|cubic metres");
        U("vol", 0.00492892159375, "tsp", "teaspoon|teaspoons");
        U("vol", 0.01478676478125, "tbsp", "tablespoon|tablespoons");
        U("vol", 0.0295735295625, "fl oz", "floz|fluid ounce|fluid ounces");
        U("vol", 0.2365882365, "cup", "cups");
        U("vol", 0.473176473, "pt", "pint|pints");
        U("vol", 0.946352946, "qt", "quart|quarts");
        U("vol", 3.785411784, "gal", "gallon|gallons");
        // speed (m/s)
        U("speed", 1, "m/s", "mps");
        U("speed", 1 / 3.6, "km/h", "kph|kmh|kmph");
        U("speed", 0.44704, "mph", "");
        U("speed", 0.514444444, "kn", "kt|knot|knots");
        U("speed", 0.3048, "ft/s", "fps");
        // area (m2)
        U("area", 1e-6, "mm2", "mm²|square millimeter|square millimeters");
        U("area", 1e-4, "cm2", "cm²|square centimeter|square centimeters");
        U("area", 1, "m2", "m²|square meter|square meters|square metre|square metres|sqm");
        U("area", 1e6, "km2", "km²|square kilometer|square kilometers");
        U("area", 1e4, "ha", "hectare|hectares");
        U("area", 4046.8564224, "acre", "acres");
        U("area", 0.09290304, "ft2", "ft²|square foot|square feet|sqft");
        U("area", 0.00064516, "in2", "in²|square inch|square inches");
        U("area", 2589988.110336, "mi2", "mi²|square mile|square miles");
        // time (s)
        U("time", 0.001, "ms", "millisecond|milliseconds");
        U("time", 1, "s", "sec|secs|second|seconds");
        U("time", 60, "min", "mins|minute|minutes");
        U("time", 3600, "h", "hr|hrs|hour|hours");
        U("time", 86400, "d", "day|days");
        U("time", 604800, "wk", "week|weeks");
        U("time", 2629800, "mo", "month|months");
        U("time", 31557600, "yr", "year|years|y");
        // pressure (Pa)
        U("press", 1, "Pa", "pascal|pascals");
        U("press", 100000, "bar", "bars");
        U("press", 100, "hPa", "mbar|millibar");
        U("press", 6894.757293168, "psi", "");
        U("press", 101325, "atm", "atmosphere|atmospheres");
        // energy (J)
        U("energy", 1, "J", "joule|joules");
        U("energy", 1000, "kJ", "kilojoule|kilojoules");
        U("energy", 4.184, "cal", "calorie|calories");
        U("energy", 4184, "kcal", "kilocalorie|kilocalories");
        U("energy", 3600000, "kWh", "kwh");
        U("energy", 3600, "Wh", "wh");
        // data (B): exact, case-sensitive names first; lower-case fallbacks mean bytes
        const data = [["b", 0.125, "bit|bits"], ["B", 1, "byte|bytes"], ["kB", 1e3, "kb|kilobyte|kilobytes"], ["MB", 1e6, "mb|megabyte|megabytes"],
                      ["GB", 1e9, "gb|gigabyte|gigabytes"], ["TB", 1e12, "tb|terabyte|terabytes"], ["PB", 1e15, "pb|petabyte|petabytes"],
                      ["KiB", 1024, "kib"], ["MiB", 1048576, "mib"], ["GiB", 1073741824, "gib"], ["TiB", 1099511627776, "tib"]];
        for (const d of data) {
            disp[d[0]] = d[0];
            exact[d[0]] = [{ cat: "data", f: d[1], canon: d[0] }];
            for (const n of d[2].split("|")) {
                if (!byName[n]) byName[n] = [];
                byName[n].push({ cat: "data", f: d[1], canon: d[0] });
            }
        }
        for (const d of [["Kb", 125], ["Mb", 125000], ["Gb", 1.25e8], ["Tb", 1.25e11]]) {
            disp[d[0]] = d[0];
            exact[d[0]] = [{ cat: "data", f: d[1], canon: d[0] }];
        }
        // temperature (via kelvin)
        U("temp", 1, "°C", "c|celsius|centigrade|degc|deg c|degrees c|degrees celsius|°c");
        U("temp", 1, "°F", "f|fahrenheit|degf|deg f|degrees f|degrees fahrenheit|°f");
        U("temp", 1, "K", "kelvin|kelvins");
        return { byName: byName, exact: exact };
    }
    function toKelvin(c, v)   { return c === "°C" ? v + 273.15 : c === "°F" ? (v - 32) * 5 / 9 + 273.15 : v; }
    function fromKelvin(c, v) { return c === "°C" ? v - 273.15 : c === "°F" ? (v - 273.15) * 9 / 5 + 32 : v; }

    // ---------------------------------------------------------------- currencies
    readonly property var currencyNames: ({
        "$": "USD", "dollar": "USD", "dollars": "USD", "usd": "USD", "us dollar": "USD", "us dollars": "USD", "buck": "USD", "bucks": "USD",
        "€": "EUR", "euro": "EUR", "euros": "EUR",
        "£": "GBP", "sterling": "GBP", "pound": "GBP", "pounds": "GBP",
        "¥": "JPY", "yen": "JPY",
        "₹": "INR", "rupee": "INR", "rupees": "INR",
        "₽": "RUB", "ruble": "RUB", "rubles": "RUB", "rouble": "RUB", "roubles": "RUB",
        "dh": "MAD", "dhs": "MAD", "dirham": "MAD", "dirhams": "MAD",
        "yuan": "CNY", "rmb": "CNY", "franc": "CHF", "francs": "CHF", "lira": "TRY", "won": "KRW",
        "peso": "MXN", "pesos": "MXN", "real": "BRL", "reais": "BRL", "krona": "SEK", "kronor": "SEK", "zloty": "PLN"
    })

    // everything a word could mean: [{ cat, f, canon }] (cat "cur" for money)
    function candidates(tok) {
        const t = tok.trim().replace(/\.$/, "");
        if (t === "") return [];
        const ex = table.exact[t];
        if (ex) return ex;
        const k = t.toLowerCase();
        let out = (table.byName[k] || []).slice();
        let cur = currencyNames[k];
        if (!cur && /^[a-z]{3}$/i.test(t)) {
            const code = t.toUpperCase();
            if (rates[code] !== undefined || Object.keys(rates).length === 0) cur = code;
        }
        if (cur) out.push({ cat: "cur", f: 0, canon: cur });
        return out;
    }

    // ------------------------------------------------------------------ parsing
    function parseNumber(s) {
        let x = s.trim();
        if (/^[-+]?\d+,\d+$/.test(x)) x = x.replace(",", ".");          // "1,5" = 1.5
        else x = x.replace(/,/g, "");                                    // "1,234.5" = 1234.5
        if (!/^[-+]?(\d+\.?\d*|\.\d+)(e[-+]?\d+)?$/i.test(x)) return NaN;
        return parseFloat(x);
    }
    function fmt(v, money) {
        if (!isFinite(v)) return "?";
        if (v === 0) return "0";
        const a = Math.abs(v);
        if (a >= 1e15 || a < 1e-6) return v.toExponential(4);
        if (money) return String(Number(v.toFixed(a < 1 ? 4 : 2)));
        return String(Number(v.toPrecision(8)));
    }

    function parse(text) {
        let s = text.trim();
        if (s === "") return null;
        // "$20 in euro"  ->  "20 $ in euro"
        s = s.replace(/^([$€£¥₹₽])\s*([\d.,]+)/, "$2 $1");
        const m = s.match(/^([-+]?[\d.,]+(?:e[-+]?\d+)?)\s*([^\d\s][\s\S]*?)(?:\s+(?:in|to|into|as)\s+|\s*(?:->|=>|>)\s*)(\S[\s\S]*?)\s*$/i);
        if (!m) return null;
        const v = parseNumber(m[1]);
        if (isNaN(v)) return null;
        const c1 = candidates(m[2]), c2 = candidates(m[3]);
        if (c1.length === 0 || c2.length === 0) return null;
        let a = null, b = null;
        for (const x of c1) {
            for (const y of c2) if (x.cat === y.cat) { a = x; b = y; break; }
            if (a) break;
        }
        if (!a) {
            return { ok: false, msg: "Cannot convert " + m[2].trim() + " to " + m[3].trim() + " (different kinds of units)" };
        }
        let out, d1 = a.canon, d2 = b.canon, money = false;
        if (a.cat === "temp") {
            out = fromKelvin(b.canon, toKelvin(a.canon, v));
        } else if (a.cat === "cur") {
            if (Object.keys(rates).length === 0) {
                if (fetching) return { ok: false, msg: "Loading exchange rates…" };
                return { ok: false, msg: ratesError !== "" ? ratesError : "Exchange rates not loaded yet" };
            }
            if (rates[a.canon] === undefined || rates[b.canon] === undefined)
                return { ok: false, msg: "Unknown currency " + (rates[a.canon] === undefined ? a.canon : b.canon) };
            out = v / rates[a.canon] * rates[b.canon];
            money = true;
        } else {
            out = v * a.f / b.f;
        }
        let line = fmt(v, money) + " " + d1 + " = " + fmt(out, money) + " " + d2;
        if (money && ratesTime > 0) line += "   (rates " + Qt.formatDateTime(new Date(ratesTime), "d MMM") + ")";
        return { ok: true, text: line, copy: fmt(out, money) };
    }

    // ------------------------------------------------------------- exchange rates
    function ensureRates() {
        const old = Date.now() - ratesTime > ratesTtlHours * 3600 * 1000;
        if (fetching || (Object.keys(rates).length > 0 && !old)) return;
        ratesError = "";
        fetching = true;
        fetcher.running = true;
    }

    Process {
        id: fetcher
        command: ["curl", "-fsS", "--max-time", "10", "https://open.er-api.com/v6/latest/USD"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const o = JSON.parse(text);
                    if (o.result === "success" && o.rates) {
                        root.rates = o.rates;
                        root.ratesTime = Date.now();
                        root.ratesError = "";
                        file.save({ t: root.ratesTime, rates: o.rates });
                    } else root.ratesError = "Exchange rates unavailable";
                } catch (e) {
                    if (Object.keys(root.rates).length === 0) root.ratesError = "Exchange rates unavailable (offline? needs curl)";
                }
                root.fetching = false;
            }
        }
        onExited: code => {
            if (code !== 0) {
                if (Object.keys(root.rates).length === 0) root.ratesError = code === 127 ? "curl is not installed (needed for exchange rates)" : "Exchange rates unavailable (offline?)";
                root.fetching = false;
            }
        }
    }

    StateFile {
        id: file
        name: "rates.json"
        onLoaded: {
            try {
                const o = JSON.parse(text());
                if (o.rates && Object.keys(root.rates).length === 0) { root.rates = o.rates; root.ratesTime = o.t || 0; }
            } catch (e) { }
        }
    }
}
