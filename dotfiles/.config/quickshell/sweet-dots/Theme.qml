import QtQuick
import Quickshell

QtObject {
    id: theme
    required property var raw
    required property var prefs
    property var icons: ({})

    readonly property color bg: colorOr(raw.bg, "#121316")
    readonly property color surface: colorOr(raw.surface, "#232426")
    readonly property color hover: colorOr(raw.hover, "#2d2e31")
    readonly property color text: colorOr(raw.text, "#efedf1")
    readonly property color muted: colorOr(raw.muted, "#c4c6cf")
    readonly property color accent: colorOr(raw.accent, "#afc7f4")
    readonly property color on_accent: colorOr(raw.on_accent, "#062448")
    readonly property color border: colorOr(raw.border, "#6a6c74")
    readonly property color error: colorOr(raw.error, "#ffb4ab")

    readonly property color barTop: mix(surface, accent, 0.14, 0.95)
    readonly property color barBottom: mix(bg, accent, 0.06, 0.96)
    readonly property color cardTop: mix(surface, accent, 0.10, 0.95)
    readonly property color cardBottom: mix(bg, accent, 0.05, 0.96)
    readonly property color tileBg: mix(hover, accent, 0.10, 0.68)
    readonly property color tileHover: mix(hover, accent, 0.22, 0.92)
    readonly property color chipBg: mix(hover, accent, 0.08, 0.62)
    readonly property color chipHover: mix(hover, accent, 0.22, 0.90)
    readonly property color accentSoft: alpha(accent, 0.20)
    readonly property color accentBorder: alpha(accent, 0.30)
    readonly property color subtleBorder: alpha(accent, 0.22)
    readonly property color bevelLight: alpha("#ffffff", 0.09)
    readonly property color errorSoft: alpha(error, 0.20)

    readonly property string panelSize: prefs.panel_size || "medium"
    readonly property string widgetSize: prefs.widget_size || "medium"
    readonly property string cornerStyle: prefs.corner_style || "soft"
    readonly property real cornerScale: cornerStyle === "sharp" ? 0.4 : (cornerStyle === "round" ? 1.4 : 1.0)

    readonly property bool animations: prefs.animations !== false
    readonly property int openMs: animations ? 240 : 0
    readonly property int closeMs: animations ? 170 : 0
    readonly property int hoverMs: animations ? 140 : 0
    readonly property int toastSeconds: prefs.toast_seconds > 0 ? prefs.toast_seconds : 6

    readonly property int barMarginX: 10
    readonly property int barMarginY: 5
    readonly property int barPad: 4
    readonly property int barStripHeight: panelSize === "small" ? 36 : (panelSize === "large" ? 46 : 40)
    readonly property int barWindowHeight: barStripHeight + barMarginY * 2
    readonly property int chipHeight: barStripHeight - barPad * 2
    readonly property int barRadius: Math.round((panelSize === "small" ? 13 : (panelSize === "large" ? 17 : 15)) * cornerScale)
    readonly property int chipRadius: Math.max(3, barRadius - barPad)
    readonly property int cardRadius: Math.round(18 * cornerScale)
    readonly property int tileRadius: Math.round(12 * cornerScale)
    readonly property int pad: 16
    readonly property int gap: 6

    readonly property int deskWidth: prefs.widget_width === "compact" ? 380 : (prefs.widget_width === "wide" ? 500 : 430)

    readonly property int fontPx: widgetSize === "small" ? 12 : (widgetSize === "large" ? 14 : 13)
    readonly property int iconPx: widgetSize === "small" ? 15 : (widgetSize === "large" ? 19 : 17)
    readonly property real iconStroke: 1.8
    readonly property string fontUi: "Inter"

    function colorOr(val, fallback) {
        return (val && String(val).length >= 4) ? val : fallback;
    }

    function alpha(col, a) {
        let c = Qt.color(col);
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function mix(baseCol, tintCol, ratio, a) {
        let b = Qt.color(baseCol);
        let t = Qt.color(tintCol);
        return Qt.rgba(
            b.r * (1 - ratio) + t.r * ratio,
            b.g * (1 - ratio) + t.g * ratio,
            b.b * (1 - ratio) + t.b * ratio,
            a === undefined ? 1.0 : a
        );
    }

    function hasIcon(name) {
        return !!(name && icons[name]);
    }

    function iconUri(name, col, stroke) {
        let c = Qt.color(col);
        let css = "rgb(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ")";
        let body = String(icons[name] || icons["box"] || "").split("currentColor").join(css);
        let op = c.a < 0.999 ? " opacity='" + c.a.toFixed(3) + "'" : "";
        let svg = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='" + css
                + "' stroke-width='" + (stroke || iconStroke) + "' stroke-linecap='round' stroke-linejoin='round'" + op + ">"
                + body + "</svg>";
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
    }

    function resolveIconSource(spec) {
        if (!spec) return "";
        let s = String(spec).trim();
        if (s === "") return "";
        if (s.startsWith("image://") || s.startsWith("file://") || s.startsWith("http://") || s.startsWith("https://"))
            return s;
        if (s.startsWith("/"))
            return "file://" + s;
        return Quickshell.iconPath(s, true) || "";
    }

    function notifAvatar(notif) {
        if (!notif || !notif.image) return "";
        let raw = String(notif.image);
        if (raw.startsWith("image://icon//"))
            raw = "file://" + raw.substring("image://icon/".length);
        let src = resolveIconSource(raw);
        if (src === "" || src.includes("/usr/share/icons/") || src.includes("/usr/share/pixmaps/"))
            return "";
        return src;
    }

    function notifAppIcon(notif) {
        if (!notif) return "";
        let candidates = [notif.appIcon, notif.desktopEntry];
        if (notif.appName) {
            let low = String(notif.appName).toLowerCase().trim();
            candidates.push(low);
            if (low.includes("materialgram") || low.includes("telegram")) {
                candidates.push("io.github.kukuruzka165.materialgram");
                candidates.push("telegram");
            }
        }
        for (let i = 0; i < candidates.length; i++) {
            let resolved = resolveIconSource(candidates[i]);
            if (resolved !== "") return resolved;
        }
        return "";
    }
}
