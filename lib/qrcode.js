.pragma library

// QR Code encoder in plain JavaScript (ISO/IEC 18004, model 2): byte mode, versions 1-40, error correction L / M / Q / H.
// No dependencies, no external program: the shell draws the matrix itself (QrView.qml).
//
//   var r = encode("hello", "M", true);      // -> { ok, size, version, ecl, mask, modules } or { ok: false, error }
//   r.modules is a flat array of 0 / 1, row by row (modules[y * size + x] = 1 is a dark module)
//
// wifiPayload() builds the text phones understand ("WIFI:T:WPA;S:name;P:password;;").

var ECC_CODEWORDS_PER_BLOCK = [
    [-1, 7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30],
    [-1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28],
    [-1, 13, 22, 18, 26, 18, 24, 18, 22, 20, 24, 28, 26, 24, 20, 30, 24, 28, 28, 26, 30, 28, 30, 30, 30, 30, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30],
    [-1, 17, 28, 22, 16, 22, 28, 26, 26, 24, 28, 24, 28, 22, 24, 24, 30, 28, 28, 26, 28, 30, 24, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30]
];
var NUM_ERROR_CORRECTION_BLOCKS = [
    [-1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25],
    [-1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49],
    [-1, 1, 1, 2, 2, 4, 4, 6, 6, 8, 8, 8, 10, 12, 16, 12, 17, 16, 18, 21, 20, 23, 23, 25, 27, 29, 34, 34, 35, 38, 40, 43, 45, 48, 51, 53, 56, 59, 62, 65, 68],
    [-1, 1, 1, 2, 4, 4, 4, 5, 6, 8, 8, 11, 11, 16, 16, 18, 16, 19, 21, 25, 25, 25, 34, 30, 32, 35, 37, 40, 42, 45, 48, 51, 54, 57, 60, 63, 66, 70, 74, 77, 81]
];

var ECL_INDEX = { L: 0, M: 1, Q: 2, H: 3 };
var ECL_FORMAT_BITS = [1, 0, 3, 2];          // L, M, Q, H as written in the format information

// ------------------------------------------------------------------ helpers
function utf8Bytes(str) {
    var out = [];
    for (var i = 0; i < str.length; i++) {
        var c = str.charCodeAt(i);
        if (c >= 0xD800 && c <= 0xDBFF && i + 1 < str.length) {
            var d = str.charCodeAt(i + 1);
            if (d >= 0xDC00 && d <= 0xDFFF) { c = 0x10000 + ((c - 0xD800) << 10) + (d - 0xDC00); i++; }
        }
        if (c < 0x80) out.push(c);
        else if (c < 0x800) out.push(0xC0 | (c >> 6), 0x80 | (c & 63));
        else if (c < 0x10000) out.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
        else out.push(0xF0 | (c >> 18), 0x80 | ((c >> 12) & 63), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
    }
    return out;
}

function getBit(x, i) { return ((x >>> i) & 1) !== 0; }

function numRawDataModules(ver) {
    var result = (16 * ver + 128) * ver + 64;
    if (ver >= 2) {
        var numAlign = Math.floor(ver / 7) + 2;
        result -= (25 * numAlign - 10) * numAlign - 55;
        if (ver >= 7) result -= 36;
    }
    return result;
}

function numDataCodewords(ver, eclIdx) {
    return Math.floor(numRawDataModules(ver) / 8) - ECC_CODEWORDS_PER_BLOCK[eclIdx][ver] * NUM_ERROR_CORRECTION_BLOCKS[eclIdx][ver];
}

// bytes of text that fit at most (version 40, level L)
var MAX_BYTES = numDataCodewords(40, 0) - 3;

function alignmentPositions(ver) {
    if (ver === 1) return [];
    var numAlign = Math.floor(ver / 7) + 2;
    var step = (ver === 32) ? 26 : Math.ceil((ver * 4 + 4) / (numAlign * 2 - 2)) * 2;
    var result = [6];
    for (var pos = ver * 4 + 10; result.length < numAlign; pos -= step) result.splice(1, 0, pos);
    return result;
}

// ------------------------------------------------------------------ Reed-Solomon over GF(256), polynomial 0x11D
function gfMultiply(x, y) {
    var z = 0;
    for (var i = 7; i >= 0; i--) {
        z = (z << 1) ^ ((z >>> 7) * 0x11D);
        z ^= ((y >>> i) & 1) * x;
    }
    return z;
}
function rsDivisor(degree) {
    var result = [];
    for (var i = 0; i < degree - 1; i++) result.push(0);
    result.push(1);
    var root = 1;
    for (var i2 = 0; i2 < degree; i2++) {
        for (var j = 0; j < degree; j++) {
            result[j] = gfMultiply(result[j], root);
            if (j + 1 < degree) result[j] ^= result[j + 1];
        }
        root = gfMultiply(root, 0x02);
    }
    return result;
}
function rsRemainder(data, divisor) {
    var result = divisor.map(function () { return 0; });
    for (var k = 0; k < data.length; k++) {
        var factor = data[k] ^ result.shift();
        result.push(0);
        for (var i = 0; i < divisor.length; i++) result[i] ^= gfMultiply(divisor[i], factor);
    }
    return result;
}

function addEccAndInterleave(data, ver, eclIdx) {
    var numBlocks = NUM_ERROR_CORRECTION_BLOCKS[eclIdx][ver];
    var blockEccLen = ECC_CODEWORDS_PER_BLOCK[eclIdx][ver];
    var rawCodewords = Math.floor(numRawDataModules(ver) / 8);
    var numShortBlocks = numBlocks - rawCodewords % numBlocks;
    var shortBlockLen = Math.floor(rawCodewords / numBlocks);

    var blocks = [];
    var div = rsDivisor(blockEccLen);
    for (var i = 0, k = 0; i < numBlocks; i++) {
        var dat = data.slice(k, k + shortBlockLen - blockEccLen + (i < numShortBlocks ? 0 : 1));
        k += dat.length;
        var ecc = rsRemainder(dat, div);
        if (i < numShortBlocks) dat.push(0);
        blocks.push(dat.concat(ecc));
    }
    var result = [];
    for (var c = 0; c < blocks[0].length; c++) {
        for (var b = 0; b < blocks.length; b++) {
            if (c !== shortBlockLen - blockEccLen || b >= numShortBlocks) result.push(blocks[b][c]);
        }
    }
    return result;
}

// ------------------------------------------------------------------ the matrix
function makeGrid(size) {
    var g = [];
    for (var y = 0; y < size; y++) { var row = []; for (var x = 0; x < size; x++) row.push(false); g.push(row); }
    return g;
}

function buildMatrix(ver, eclIdx, codewords) {
    var size = ver * 4 + 17;
    var modules = makeGrid(size);
    var isFn = makeGrid(size);

    function setFn(x, y, dark) {
        if (x < 0 || y < 0 || x >= size || y >= size) return;
        modules[y][x] = dark;
        isFn[y][x] = true;
    }
    function finder(cx, cy) {
        for (var dy = -4; dy <= 4; dy++)
            for (var dx = -4; dx <= 4; dx++) {
                var dist = Math.max(Math.abs(dx), Math.abs(dy));
                setFn(cx + dx, cy + dy, dist !== 2 && dist !== 4);
            }
    }
    function alignment(cx, cy) {
        for (var dy = -2; dy <= 2; dy++)
            for (var dx = -2; dx <= 2; dx++)
                setFn(cx + dx, cy + dy, Math.max(Math.abs(dx), Math.abs(dy)) !== 1);
    }
    function formatBits(mask) {
        var data = ECL_FORMAT_BITS[eclIdx] << 3 | mask;
        var rem = data;
        for (var i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >>> 9) * 0x537);
        var bits = (data << 10 | rem) ^ 0x5412;
        for (var a = 0; a <= 5; a++) setFn(8, a, getBit(bits, a));
        setFn(8, 7, getBit(bits, 6));
        setFn(8, 8, getBit(bits, 7));
        setFn(7, 8, getBit(bits, 8));
        for (var b = 9; b < 15; b++) setFn(14 - b, 8, getBit(bits, b));
        for (var c = 0; c < 8; c++) setFn(size - 1 - c, 8, getBit(bits, c));
        for (var d = 8; d < 15; d++) setFn(8, size - 15 + d, getBit(bits, d));
        setFn(8, size - 8, true);                       // the always-dark module
    }
    function versionBits() {
        if (ver < 7) return;
        var rem = ver;
        for (var i = 0; i < 12; i++) rem = (rem << 1) ^ ((rem >>> 11) * 0x1F25);
        var bits = ver << 12 | rem;
        for (var j = 0; j < 18; j++) {
            var color = getBit(bits, j);
            var a = size - 11 + j % 3, b = Math.floor(j / 3);
            setFn(a, b, color);
            setFn(b, a, color);
        }
    }

    // function patterns
    for (var i = 0; i < size; i++) { setFn(6, i, i % 2 === 0); setFn(i, 6, i % 2 === 0); }
    finder(3, 3); finder(size - 4, 3); finder(3, size - 4);
    var pos = alignmentPositions(ver);
    var n = pos.length;
    for (var p = 0; p < n; p++)
        for (var q = 0; q < n; q++)
            if (!((p === 0 && q === 0) || (p === 0 && q === n - 1) || (p === n - 1 && q === 0)))
                alignment(pos[p], pos[q]);
    formatBits(0);                                      // reserves the format area; rewritten once the mask is known
    versionBits();

    // data, zig-zag from the bottom right corner
    var bitIdx = 0;
    for (var right = size - 1; right >= 1; right -= 2) {
        if (right === 6) right = 5;
        for (var vert = 0; vert < size; vert++) {
            for (var j2 = 0; j2 < 2; j2++) {
                var x = right - j2;
                var upward = ((right + 1) & 2) === 0;
                var y = upward ? size - 1 - vert : vert;
                if (!isFn[y][x] && bitIdx < codewords.length * 8) {
                    modules[y][x] = getBit(codewords[bitIdx >>> 3], 7 - (bitIdx & 7));
                    bitIdx++;
                }
            }
        }
    }

    function applyMask(mask) {
        for (var y = 0; y < size; y++)
            for (var x = 0; x < size; x++) {
                var invert;
                switch (mask) {
                case 0: invert = (x + y) % 2 === 0; break;
                case 1: invert = y % 2 === 0; break;
                case 2: invert = x % 3 === 0; break;
                case 3: invert = (x + y) % 3 === 0; break;
                case 4: invert = (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0; break;
                case 5: invert = x * y % 2 + x * y % 3 === 0; break;
                case 6: invert = (x * y % 2 + x * y % 3) % 2 === 0; break;
                default: invert = ((x + y) % 2 + x * y % 3) % 2 === 0; break;
                }
                if (!isFn[y][x] && invert) modules[y][x] = !modules[y][x];
            }
    }

    function penalty() {
        var result = 0;
        var dark = 0;
        var y, x;
        // rule 1 (runs of 5 or more) and rule 3 (finder-like 1:1:3:1:1 patterns), rows then columns
        for (var dir = 0; dir < 2; dir++) {
            for (var a = 0; a < size; a++) {
                var run = 1, prev = dir === 0 ? modules[a][0] : modules[0][a];
                var line = "0000" + (prev ? "1" : "0");
                for (var b = 1; b < size; b++) {
                    var cur = dir === 0 ? modules[a][b] : modules[b][a];
                    line += cur ? "1" : "0";
                    if (cur === prev) { run++; if (run === 5) result += 3; else if (run > 5) result++; }
                    else { run = 1; prev = cur; }
                }
                line += "0000";
                var at = -1;
                while ((at = line.indexOf("10111010000", at + 1)) >= 0) result += 40;
                at = -1;
                while ((at = line.indexOf("00001011101", at + 1)) >= 0) result += 40;
            }
        }
        // rule 2 (2x2 blocks) and the dark count for rule 4
        for (y = 0; y < size; y++)
            for (x = 0; x < size; x++) {
                var c = modules[y][x];
                if (c) dark++;
                if (x < size - 1 && y < size - 1 && c === modules[y][x + 1] && c === modules[y + 1][x] && c === modules[y + 1][x + 1]) result += 3;
            }
        var total = size * size;
        var k = Math.ceil(Math.abs(dark * 20 - total * 10) / total) - 1;
        result += k * 10;
        return result;
    }

    var bestMask = 0, bestPenalty = 1e9;
    for (var m = 0; m < 8; m++) {
        applyMask(m);
        formatBits(m);
        var pen = penalty();
        if (pen < bestPenalty) { bestPenalty = pen; bestMask = m; }
        applyMask(m);                                   // undo
    }
    applyMask(bestMask);
    formatBits(bestMask);

    var flat = new Array(size * size);
    for (var yy = 0; yy < size; yy++)
        for (var xx = 0; xx < size; xx++) flat[yy * size + xx] = modules[yy][xx] ? 1 : 0;
    return { size: size, mask: bestMask, modules: flat };
}

// ------------------------------------------------------------------ public API
// text: any string (sent as UTF-8). ecl: "L" | "M" | "Q" | "H". boost: raise the level when the code does not get bigger.
function encode(text, ecl, boost) {
    var eclIdx = ECL_INDEX[ecl];
    if (eclIdx === undefined) eclIdx = 1;
    var bytes = utf8Bytes(String(text === undefined || text === null ? "" : text));
    if (bytes.length === 0) return { ok: false, error: "empty" };

    var ver = 0, ccBits = 8;
    for (var v = 1; v <= 40; v++) {
        ccBits = v < 10 ? 8 : 16;
        var need = 4 + ccBits + bytes.length * 8;
        if (need <= numDataCodewords(v, eclIdx) * 8) { ver = v; break; }
    }
    if (ver === 0) return { ok: false, error: "too long", max: MAX_BYTES };

    if (boost !== false) {
        var usedBits = 4 + ccBits + bytes.length * 8;
        for (var e = eclIdx + 1; e < 4; e++)
            if (usedBits <= numDataCodewords(ver, e) * 8) eclIdx = e;
    }

    // bit stream: mode 0100 (bytes), character count, data, terminator, padding
    var bits = [];
    function put(val, len) { for (var i = len - 1; i >= 0; i--) bits.push((val >>> i) & 1); }
    put(4, 4);
    put(bytes.length, ccBits);
    for (var i = 0; i < bytes.length; i++) put(bytes[i], 8);
    var cap = numDataCodewords(ver, eclIdx) * 8;
    put(0, Math.min(4, cap - bits.length));
    put(0, (8 - bits.length % 8) % 8);
    var data = [];
    for (var j = 0; j < bits.length; j += 8) {
        var b = 0;
        for (var t = 0; t < 8; t++) b = (b << 1) | bits[j + t];
        data.push(b);
    }
    for (var pad = 0xEC; data.length < cap / 8; pad ^= 0xEC ^ 0x11) data.push(pad);

    var m = buildMatrix(ver, eclIdx, addEccAndInterleave(data, ver, eclIdx));
    return { ok: true, size: m.size, version: ver, ecl: "LMQH".charAt(eclIdx), mask: m.mask, modules: m.modules, bytes: bytes.length };
}

// Dark runs of the matrix as rectangles { x, y, w } (one per horizontal run), so the view draws a few hundred items
// instead of one per module.
function runs(r) {
    var out = [];
    if (!r || !r.ok) return out;
    var s = r.size;
    for (var y = 0; y < s; y++) {
        var x = 0;
        while (x < s) {
            if (r.modules[y * s + x]) {
                var x0 = x;
                while (x < s && r.modules[y * s + x]) x++;
                out.push({ x: x0, y: y, w: x - x0 });
            } else x++;
        }
    }
    return out;
}

// ------------------------------------------------------------------ Wi-Fi payload
function wifiEscape(s) { return String(s).replace(/([\\;,:"])/g, "\\$1"); }

// type: "WPA" (WPA / WPA2 / WPA3 transition) | "SAE" (WPA3 only) | "WEP" | "nopass"
function wifiPayload(ssid, password, type, hidden) {
    var t = (type === "WEP" || type === "SAE" || type === "nopass") ? type : "WPA";
    var s = "WIFI:T:" + t + ";S:" + wifiEscape(ssid) + ";";
    if (t !== "nopass") s += "P:" + wifiEscape(password || "") + ";";
    if (hidden) s += "H:true;";
    return s + ";";
}
