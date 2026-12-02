import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win
    required property var shell
    property bool open: false
    property string side: "right"
    property string namespace: "sweet-dots-popup"
    property real progress: open ? 1 : 0
    default property alias body: holder.data

    readonly property bool atTop: shell.prefs.position !== "bottom"
    readonly property int edgeGap: shell.theme.barWindowHeight + 6

    Behavior on progress {
        NumberAnimation {
            duration: win.open ? win.shell.theme.openMs : win.shell.theme.closeMs
            easing.type: win.open ? Easing.OutCubic : Easing.InCubic
        }
    }

    visible: open || progress > 0.004
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    anchors {
        top: win.atTop
        bottom: !win.atTop
        left: win.side === "left"
        right: win.side === "right"
    }
    margins {
        top: win.atTop ? win.edgeGap : 0
        bottom: win.atTop ? 0 : win.edgeGap
        left: win.side === "left" ? 12 : 0
        right: win.side === "right" ? 12 : 0
    }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: win.namespace

    Item {
        id: holder
        anchors.fill: parent
        opacity: win.progress
        scale: 0.955 + 0.045 * win.progress
        transformOrigin: {
            let v = win.atTop ? "Top" : "Bottom";
            if (win.side === "left") return v === "Top" ? Item.TopLeft : Item.BottomLeft;
            if (win.side === "right") return v === "Top" ? Item.TopRight : Item.BottomRight;
            return v === "Top" ? Item.Top : Item.Bottom;
        }
        transform: Translate { y: (1 - win.progress) * (win.atTop ? -14 : 14) }
    }
}
