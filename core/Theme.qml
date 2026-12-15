pragma Singleton
import QtQuick
import Quickshell
import "../wm"

// Colours: Vimix Dark (taken from your dwm config.h, col_vimix0..12) is the default; the settings popup can switch palette
Singleton {
    // ---- colours: the palette picked in the settings window (Settings.theme).
    //   white   = STRONG foreground on bg (white in dark themes, near-black in light ones). Also used for hover overlays.
    //   accentText = text / knobs drawn ON a coloured fill (accent, red, amber, green pills) - white in every theme.
    //   accentLight, yellow, dim = used as text / icon colours on bg, so light palettes make them darker.
    //   red, amber, green, accent = fills with accentText text: keep them mid-dark in light palettes.
    readonly property var darkIds:  ["vimix", "oled", "nord", "gruvbox", "catppuccin", "dracula", "tokyo", "rosepine", "everforest",
                                     "onedark", "solarized", "kanagawa", "ayu"]
    readonly property var lightIds: ["vimixlight", "latte", "solarizedlight", "gruvboxlight", "dawn", "everforestlight", "nordlight"]
    readonly property var themeIds: darkIds.concat(lightIds)
    readonly property var themes: ({
        // ------------------------------------------------------------ dark
        vimix:      { name: "Vimix Dark", dark: true, bg: "#2C2E33", alt: "#363840", border: "#454850", dim: "#999999", fg: "#EAEAEA", white: "#FFFFFF", onAccent: "#FFFFFF",
                      accent: "#4285F4", accentLight: "#82A8F8", red: "#BF0303", amber: "#B08000", yellow: "#FFD700", green: "#006E28" },
        oled:       { name: "OLED black", dark: true, bg: "#000000", alt: "#121212", border: "#2A2A2A", dim: "#8A8A8A", fg: "#EAEAEA", white: "#FFFFFF", onAccent: "#FFFFFF",
                      accent: "#4285F4", accentLight: "#82A8F8", red: "#BF0303", amber: "#B08000", yellow: "#FFD700", green: "#006E28" },
        nord:       { name: "Nord", dark: true, bg: "#2E3440", alt: "#3B4252", border: "#4C566A", dim: "#8B94A6", fg: "#E5E9F0", white: "#FFFFFF", onAccent: "#FFFFFF",
                      accent: "#5E81AC", accentLight: "#88C0D0", red: "#BF616A", amber: "#A9853F", yellow: "#EBCB8B", green: "#5E8A57" },
        gruvbox:    { name: "Gruvbox", dark: true, bg: "#282828", alt: "#32302F", border: "#504945", dim: "#928374", fg: "#EBDBB2", white: "#FBF1C7", onAccent: "#FFFFFF",
                      accent: "#458588", accentLight: "#83A598", red: "#CC241D", amber: "#B57614", yellow: "#FABD2F", green: "#79740E" },
        catppuccin: { name: "Catppuccin Mocha", dark: true, bg: "#1E1E2E", alt: "#313244", border: "#45475A", dim: "#8087A2", fg: "#CDD6F4", white: "#FFFFFF", onAccent: "#FFFFFF",
                      accent: "#6E8FE8", accentLight: "#89B4FA", red: "#C0405A", amber: "#B07A2A", yellow: "#F9E2AF", green: "#4C9A5A" },
        dracula:    { name: "Dracula", dark: true, bg: "#282A36", alt: "#343746", border: "#44475A", dim: "#8791B8", fg: "#F8F8F2", white: "#FFFFFF", onAccent: "#FFFFFF",
                      accent: "#8A63D2", accentLight: "#BD93F9", red: "#C73B4B", amber: "#B07A2A", yellow: "#F1FA8C", green: "#2F9E57" },
        tokyo:      { name: "Tokyo Night", dark: true, bg: "#1A1B26", alt: "#24283B", border: "#3B4261", dim: "#7A83A8", fg: "#C0CAF5", white: "#FFFFFF", onAccent: "#FFFFFF",
                      accent: "#4F6FD8", accentLight: "#7AA2F7", red: "#C0455F", amber: "#A9772A", yellow: "#E0AF68", green: "#3E9460" },
        rosepine:   { name: "Rosé Pine", dark: true, bg: "#191724", alt: "#1F1D2E", border: "#403D52", dim: "#908CAA", fg: "#E0DEF4", white: "#FFFFFF", onAccent: "#FFFFFF",
                      accent: "#8E6FB8", accentLight: "#C4A7E7", red: "#B4637A", amber: "#B8803A", yellow: "#F6C177", green: "#3E8E6A" },
        everforest: { name: "Everforest", dark: true, bg: "#2D353B", alt: "#343F44", border: "#475258", dim: "#859289", fg: "#D3C6AA", white: "#F3EAD3", onAccent: "#FFFFFF",
                      accent: "#3F8A94", accentLight: "#7FBBB3", red: "#C0494F", amber: "#B5803A", yellow: "#DBBC7F", green: "#5C8A4F" },
        onedark:    { name: "One Dark", dark: true, bg: "#282C34", alt: "#2F343F", border: "#3E4451", dim: "#7F8794", fg: "#ABB2BF", white: "#E6EAF2", onAccent: "#FFFFFF",
                      accent: "#4D78CC", accentLight: "#61AFEF", red: "#BE5046", amber: "#B07A2A", yellow: "#E5C07B", green: "#4F9A55" },
        solarized:  { name: "Solarized Dark", dark: true, bg: "#002B36", alt: "#073642", border: "#2A4A55", dim: "#7C9096", fg: "#93A1A1", white: "#FDF6E3", onAccent: "#FFFFFF",
                      accent: "#268BD2", accentLight: "#5FB0E8", red: "#DC322F", amber: "#B58900", yellow: "#D9A400", green: "#6F8F00" },
        kanagawa:   { name: "Kanagawa", dark: true, bg: "#1F1F28", alt: "#2A2A37", border: "#363646", dim: "#727169", fg: "#DCD7BA", white: "#F2ECD0", onAccent: "#FFFFFF",
                      accent: "#5D7BB8", accentLight: "#7E9CD8", red: "#C34043", amber: "#B3772A", yellow: "#E6C384", green: "#5E8A55" },
        ayu:        { name: "Ayu Mirage", dark: true, bg: "#1F2430", alt: "#272D3B", border: "#343B4D", dim: "#707A8C", fg: "#CCCAC2", white: "#F3F4F5", onAccent: "#FFFFFF",
                      accent: "#3F86C0", accentLight: "#73D0FF", red: "#D95757", amber: "#A8741F", yellow: "#FFCC66", green: "#46904C" },
        // ------------------------------------------------------------ light
        vimixlight: { name: "Vimix Light", dark: false, bg: "#F2F3F5", alt: "#E6E8EC", border: "#CFD3DA", dim: "#6B7280", fg: "#2B2E34", white: "#111317", onAccent: "#FFFFFF",
                      accent: "#4285F4", accentLight: "#1F5FD0", red: "#C62828", amber: "#9A6A00", yellow: "#A67C00", green: "#1E7A3C" },
        latte:      { name: "Catppuccin Latte", dark: false, bg: "#EFF1F5", alt: "#E6E9EF", border: "#CCD0DA", dim: "#6C6F85", fg: "#4C4F69", white: "#232634", onAccent: "#FFFFFF",
                      accent: "#1E66F5", accentLight: "#3F5FD0", red: "#D20F39", amber: "#C25B00", yellow: "#B07A0C", green: "#2F8A1F" },
        solarizedlight: { name: "Solarized Light", dark: false, bg: "#FDF6E3", alt: "#EEE8D5", border: "#D8D0B8", dim: "#6C7C80", fg: "#586E75", white: "#073642", onAccent: "#FFFFFF",
                      accent: "#268BD2", accentLight: "#1B6EA8", red: "#DC322F", amber: "#9C7600", yellow: "#8F6F00", green: "#6B7A00" },
        gruvboxlight: { name: "Gruvbox Light", dark: false, bg: "#FBF1C7", alt: "#EBDBB2", border: "#D5C4A1", dim: "#7C6F64", fg: "#3C3836", white: "#282828", onAccent: "#FFFFFF",
                      accent: "#458588", accentLight: "#076678", red: "#CC241D", amber: "#B57614", yellow: "#9D6B00", green: "#79740E" },
        dawn:       { name: "Rosé Pine Dawn", dark: false, bg: "#FAF4ED", alt: "#F2E9E1", border: "#DFDAD9", dim: "#797593", fg: "#575279", white: "#2A273F", onAccent: "#FFFFFF",
                      accent: "#286983", accentLight: "#7A62A0", red: "#B4637A", amber: "#B8730F", yellow: "#B8730F", green: "#3D7A5F" },
        everforestlight: { name: "Everforest Light", dark: false, bg: "#FDF6E3", alt: "#F4F0D9", border: "#E0DCC7", dim: "#7C8B7B", fg: "#5C6A72", white: "#2F383E", onAccent: "#FFFFFF",
                      accent: "#3A94C5", accentLight: "#2D7BA3", red: "#D3413E", amber: "#A87500", yellow: "#A87500", green: "#5F7A00" },
        nordlight:  { name: "Nord Light", dark: false, bg: "#ECEFF4", alt: "#E5E9F0", border: "#D8DEE9", dim: "#6B7690", fg: "#2E3440", white: "#1B1F27", onAccent: "#FFFFFF",
                      accent: "#5E81AC", accentLight: "#3F6590", red: "#BF616A", amber: "#8F6A28", yellow: "#8F6B1F", green: "#4E7C47" }
    })
    readonly property var pal: themes[Settings.theme] || themes.vimix
    readonly property bool dark: pal.dark !== false

    readonly property color bg:          pal.bg
    readonly property color alt:         pal.alt
    readonly property color border:      pal.border
    readonly property color dim:         pal.dim
    readonly property color fg:          pal.fg
    readonly property color white:       pal.white

    // ---- translucency. barAlpha = the top bar background (Settings > Top bar). cardAlpha = the popup cards:
    // "follow" = same as the bar, "solid" = always 100 %, "custom" = Settings.cardOpacity. Only the backgrounds fade, never text or icons.
    readonly property real barAlpha: Settings.barTranslucent ? Math.max(0.2, Math.min(1, Settings.barOpacity / 100)) : 1
    readonly property real cardAlpha: Settings.cardMode === "solid" ? 1
                                    : Settings.cardMode === "custom" ? Math.max(0.2, Math.min(1, Settings.cardOpacity / 100))
                                    : barAlpha
    readonly property color cardBg:     Qt.rgba(bg.r, bg.g, bg.b, cardAlpha)
    readonly property color cardBorder: Qt.rgba(border.r, border.g, border.b, Math.min(1, cardAlpha + 0.25))
    // text / knobs ON a coloured fill: a very light tint of the theme's own accent (never black, never a fixed colour)
    readonly property color accentText:   mix(accent, Qt.rgba(1, 1, 1, 1), 0.88)
    readonly property color accent:      pal.accent
    readonly property color accentLight: pal.accentLight
    readonly property color red:         pal.red
    readonly property color amber:       pal.amber
    readonly property color yellow:      pal.yellow
    readonly property color green:       pal.green

    // ---- control colours, derived from the palette so they blend with every theme.
    // Controls used to be filled with Theme.bg (pure black in OLED, near black in the dark themes) and knobs with
    // Theme.white (near black in the light themes): both looked wrong inside the Theme.alt cards.
    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1); }
    readonly property color field:   mix(alt, border, dark ? 0.55 : 0.40)   // inset fill: entries, segmented rows, steppers
    readonly property color track:   mix(alt, accent, dark ? 0.34 : 0.30)   // switch / slider track when off: a muted accent, never grey or black
    readonly property color knobOff: mix(accent, accentText, 0.62)             // switch knob when off
    readonly property color knobEdge: mix(border, accent, 0.55)              // thin edge around knobs
    readonly property color selected: mix(bg, accent, dark ? 0.34 : 0.24)    // selected row / tag / tile
    readonly property color hoverBg:  mix(bg, accent, dark ? 0.16 : 0.12)    // hovered row / tag

    readonly property string font: Settings.fontFamily !== "" ? Settings.fontFamily : "JetBrainsMonoNL NFP"
    readonly property int fontSize: Settings.fontSize
    readonly property int iconSize: Settings.fontSize + 3
    readonly property int radius: Settings.radius
    readonly property int barHeight: Settings.barHeight

    // Nerd Font codepoints. Tag icons: one per tag (Config.tagCount).
    readonly property var tagCodepoints: [
        0xf0f94, 0xf0424, 0xf024c, 0xf01df, 0xf03ec,
        0xf0384, 0xf0366, 0xf10d6, 0xf166,
        0xf075a, 0xf04ce, 0xf02d1          // tags 10-12: music, star, heart (change them in Settings > Top bar > Workspaces)
    ]
    function glyph(cp) { return String.fromCodePoint(cp); }

    // What the user typed as a tag icon: a glyph itself, or a code point ("f0f94", "U+F0F94", "0xf0f94").
    function parseGlyph(t) {
        const s = String(t === undefined || t === null ? "" : t).trim();
        if (s === "") return "";
        const m = /^(?:u\+|0x)([0-9a-f]{4,6})$/i.exec(s) || /^([0-9a-f]{5,6})$/i.exec(s);
        if (m) {
            const cp = parseInt(m[1], 16);
            if (cp > 0 && cp <= 0x10FFFF) return String.fromCodePoint(cp);
        }
        return s;
    }
    function customTagIcon(i) { return parseGlyph(Settings.tagIcons && Settings.tagIcons[i]); }
    function tagIcon(i) {
        const c = customTagIcon(i);
        if (c !== "") return c;
        // dwm: the icons of tags[] in config.h (dwm-msg get_tags)
        if (Wm.isDwm && Dwm.tags[i]) return Dwm.tags[i].name;
        return glyph(tagCodepoints[i]);
    }
    function tagName(i) { return String((Settings.tagNames && Settings.tagNames[i]) || "").trim(); }

    // other icons (Material Design set in Nerd Fonts)
    readonly property string icWifiOff:   glyph(0xf05aa)
    readonly property string icEthernet:  glyph(0xf0200)
    readonly property var    icWifi:      [glyph(0xf091f), glyph(0xf0922), glyph(0xf0925), glyph(0xf0928)]
    readonly property string icBtOff:     glyph(0xf00b2)
    readonly property string icBt:        glyph(0xf00af)
    readonly property string icBtOn:      glyph(0xf00b1)
    readonly property string icHeadset:   glyph(0xf02cb)
    readonly property string icVolMute:   glyph(0xf075f)
    readonly property string icVolLow:    glyph(0xf057f)
    readonly property string icVolMed:    glyph(0xf0580)
    readonly property string icVolHigh:   glyph(0xf057e)
    readonly property string icKeyboard:  glyph(0xf030c)
    readonly property string icClock:     glyph(0xf0150)
    readonly property string icCalendar:  glyph(0xf00ed)
    readonly property string icApps:      glyph(0xf003b)
    readonly property string icMic:       glyph(0xf036c)
    readonly property string icWebcam:    glyph(0xf05a0)   // md-webcam
    readonly property string icMicOff:    glyph(0xf036d)
    readonly property string icPlay:      glyph(0xf040a)
    readonly property string icSkipNext:  glyph(0xf04ad)
    readonly property string icSkipPrev:  glyph(0xf04ae)
    readonly property string icMusic:     glyph(0xf075a)
    readonly property string icChevL:     glyph(0xf0141)
    readonly property string icChevR:     glyph(0xf0142)
    readonly property string icLock:      glyph(0xf033e)
    readonly property string icLogout:    glyph(0xf0343)
    readonly property string icReboot:    glyph(0xf0709)
    readonly property string icPower:     glyph(0xf0425)
    readonly property string icBrightness: glyph(0xf00df)  // md-brightness_6
    readonly property string icNight:     glyph(0xf0594)   // md-weather_night
    readonly property string icDay:       glyph(0xf0599)   // md-weather_sunny
    readonly property string icCheck:     glyph(0xf012c)
    readonly property string icRefresh:   glyph(0xf0450)
    readonly property string icBatCharge: glyph(0xf0084)
    readonly property string icShare:     glyph(0xf0497)   // md-share_variant (LocalSend)
    // KDE Connect (md-cellphone, -link, -off, tablet, laptop, desktop_classic, television, bell, bell_ring,
    // magnify, file_send, clipboard_arrow_right, message_text, link_off, link_variant, close)
    readonly property string icPhone:     glyph(0xf011c)
    readonly property string icPhoneLink: glyph(0xf0121)
    readonly property string icPhoneOff:  glyph(0xf0950)
    readonly property string icTablet:    glyph(0xf04f6)
    readonly property string icLaptop:    glyph(0xf0322)
    readonly property string icDesktop:   glyph(0xf07c0)
    readonly property string icTv:        glyph(0xf0502)
    readonly property string icBell:      glyph(0xf009a)
    readonly property string icBellRing:  glyph(0xf009e)
    readonly property string icFind:      glyph(0xf0349)
    readonly property string icFileSend:  glyph(0xf022a)
    readonly property string icClipSend:  glyph(0xf0cf9)
    readonly property string icText:      glyph(0xf0369)
    readonly property string icUnlink:    glyph(0xf0338)
    readonly property string icLink:      glyph(0xf0339)
    readonly property string icClose:     glyph(0xf0156)
    // settings / updates / wallpaper / clipboard paste (md-cog, download, image, shuffle, content_paste)
    readonly property string icSettings:  glyph(0xf0493)
    readonly property string icDownload:  glyph(0xf01da)
    readonly property string icImage:     glyph(0xf02e9)
    readonly property string icShuffle:   glyph(0xf049d)
    readonly property string icPaste:     glyph(0xf0192)
    // screenshot (md-camera, monitor_screenshot, crop, monitor, timer_outline)
    readonly property string icCamera:     glyph(0xf0100)
    readonly property string icShotScreen: glyph(0xf0379)
    readonly property string icShotRegion: glyph(0xf019e)
    readonly property string icShotAll:    glyph(0xf0e51)
    readonly property string icTimer:      glyph(0xf051b)
    // notification center / clipboard manager
    readonly property string icBellOff:   glyph(0xf009b)
    readonly property string icClearAll:  glyph(0xf039f)
    readonly property string icClipboard: glyph(0xf0147)
    readonly property string icQuick:     glyph(0xe690)
    readonly property string icPause:     glyph(0xf03e4)
    readonly property string icEye:       glyph(0xf0208)
    readonly property string icEyeOff:    glyph(0xf0209)
    readonly property string icTrashAll:  glyph(0xf05e9)
    readonly property string icFolder:    glyph(0xf024b)
    readonly property string icQr:        glyph(0xf0432)   // md-qrcode
    readonly property string icChevU:     glyph(0xf0143)
    readonly property string icChevD:     glyph(0xf0140)
    readonly property string icPin:       glyph(0xf0403)
    readonly property string icSys:       glyph(0xf0322)
    readonly property string icPinOff:    glyph(0xf0404)
    readonly property string icSuspend:   glyph(0xf04b2)
    readonly property string icRecord:    glyph(0xf044a)
    readonly property string icChip:      glyph(0xf061a)   // md-chip
    readonly property string icCoffee:    glyph(0xf0176)
    readonly property string icBtConnected: glyph(0xf00b1)
    // 0..10 -> battery_alert/10 ... full
    readonly property var    icBat: [glyph(0xf008e), glyph(0xf007a), glyph(0xf007b), glyph(0xf007c), glyph(0xf007d),
                                     glyph(0xf007e), glyph(0xf007f), glyph(0xf0080), glyph(0xf0081), glyph(0xf0082), glyph(0xf0079)]
}
