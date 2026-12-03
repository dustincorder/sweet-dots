import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Widgets

Row {
    id: group
    required property var shell
    required property var barWindow
    required property var modules

    readonly property var theme: shell.theme
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real vol: sink && sink.audio ? Math.max(0, Math.min(1, sink.audio.volume)) : 0
    readonly property bool muted: !sink || !sink.audio || sink.audio.muted
    readonly property var btAdapter: Bluetooth.defaultAdapter

    spacing: 4
    height: theme.chipHeight

    function groupOf(k) {
        if (k === "cpu" || k === "memory") return "stats";
        if (k === "network" || k === "custom/bluetooth" || k === "pulseaudio") return "sys";
        return "";
    }

    Repeater {
        model: group.modules ? group.modules.length : 0

        Item {
            id: slot
            required property int index
            readonly property string key: group.modules[index] || ""
            readonly property string prevKey: index > 0 ? (group.modules[index - 1] || "") : ""
            readonly property string nextKey: index + 1 < group.modules.length ? (group.modules[index + 1] || "") : ""
            readonly property string cluster: group.groupOf(key)
            readonly property bool joinLeft: cluster !== "" && group.groupOf(prevKey) === cluster
            readonly property bool joinRight: cluster !== "" && group.groupOf(nextKey) === cluster
            readonly property bool mediaHead: key === "custom/media-toggle"
            readonly property bool mediaTail: key === "custom/media"
            readonly property bool mediaJoined: mediaHead && nextKey === "custom/media"
            readonly property bool mediaSkipped: mediaTail && prevKey === "custom/media-toggle"
            readonly property bool special: key === "niri/workspaces" || key === "tray" || mediaHead || mediaTail ||
                                            key === "custom/recording"
            readonly property var shortcut: key.startsWith("custom/user-shortcut-")
                                            ? (group.shell.prefs.shortcuts || [])[Number(key.split("-").pop()) - 1] : null

            readonly property string iconName: {
                switch (key) {
                case "cpu": return "cpu";
                case "memory": return "memory";
                case "network": {
                    let net = group.shell.data.network;
                    if (!net || net.kind === "off") return "wifi-off";
                    return net.kind === "wired" ? "ethernet" : "wifi";
                }
                case "custom/bluetooth":
                    return group.btAdapter && group.btAdapter.enabled ? "bluetooth" : "bluetooth-off";
                case "pulseaudio":
                    if (group.muted) return "volume-mute";
                    return group.vol < 0.34 ? "volume-low" : "volume-high";
                case "custom/power": return "power";
                case "custom/notifications": return group.shell.dnd ? "bell-off" : "bell";
                case "custom/wallpaper": return "image";
                default:
                    return slot.shortcut && group.theme.hasIcon(slot.shortcut.icon) ? slot.shortcut.icon : "";
                }
            }
            readonly property string glyph: slot.shortcut && iconName === "" ? String(slot.shortcut.icon || "") : ""
            readonly property string caption: {
                switch (key) {
                case "cpu": return group.shell.data.cpu + "%";
                case "memory": return group.shell.data.mem + "%";
                case "custom/clock-center": return group.shell.clock;
                case "custom/language": return group.shell.layout;
                default: return slot.shortcut ? String(slot.shortcut.label || "") : "";
                }
            }
            readonly property bool wantTray: key === "tray" && trayRepeater.count > 0
            readonly property bool wantMedia: !mediaSkipped && (mediaHead || mediaTail) && mediaPill.hasTrack
            readonly property bool wantRec: key === "custom/recording" && group.shell.recording
            readonly property bool wantPlain: !special && (iconName !== "" || glyph !== "" || caption !== "")
            readonly property color iconColor: {
                if ((key === "pulseaudio" && group.muted) || (key === "network" && iconName === "wifi-off"))
                    return group.theme.error;
                if (key === "custom/power") return group.theme.text;
                return group.theme.accent;
            }

            implicitWidth: {
                if (mediaSkipped) return 0;
                if (key === "niri/workspaces") return wsPill.implicitWidth;
                if (key === "tray") return wantTray ? trayPill.implicitWidth : 0;
                if (mediaHead || mediaTail) return wantMedia ? mediaPill.implicitWidth : 0;
                if (key === "custom/recording") return wantRec ? recPill.implicitWidth : 0;
                return wantPlain ? plainChip.implicitWidth : 0;
            }
            width: implicitWidth
            height: group.theme.chipHeight
            visible: width > 0

            Rectangle {
                id: wsPill
                visible: slot.key === "niri/workspaces"
                height: group.theme.chipHeight
                implicitWidth: wsRow.implicitWidth + 6
                width: implicitWidth
                radius: group.theme.chipRadius
                color: group.theme.chipBg

                Row {
                    id: wsRow
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: slot.key === "niri/workspaces" ? (group.shell.prefs.workspaces || 2) : 0

                        Rectangle {
                            id: wsItem
                            required property int index
                            readonly property string wsName: String(index + 1)
                            readonly property bool isActive: group.shell.workspaces.some(w => w.name === wsName && w.active)
                            readonly property bool isOccupied: group.shell.workspaces.some(w => w.name === wsName && w.occupied)

                            width: isActive ? 32 : 26
                            height: group.theme.chipHeight - 6
                            radius: Math.max(3, group.theme.chipRadius - 3)
                            color: isActive ? group.theme.accent : (wsHover.containsMouse ? group.theme.chipHover : "transparent")

                            Behavior on width { NumberAnimation { duration: group.theme.hoverMs * 1.4; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: group.theme.hoverMs } }

                            Text {
                                anchors.centerIn: parent
                                text: wsItem.wsName
                                color: wsItem.isActive ? group.theme.on_accent : (wsItem.isOccupied ? group.theme.text : group.theme.muted)
                                opacity: (!wsItem.isActive && !wsItem.isOccupied) ? 0.6 : 1.0
                                font { family: group.theme.fontUi; pixelSize: group.theme.fontPx; weight: Font.Bold }
                            }

                            MouseArea {
                                id: wsHover
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", wsItem.wsName])
                                onWheel: wheel => {
                                    let dir = wheel.angleDelta.y > 0 ? "focus-workspace-up" : "focus-workspace-down";
                                    Quickshell.execDetached(["niri", "msg", "action", dir]);
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: trayPill
                visible: slot.wantTray
                height: group.theme.chipHeight
                implicitWidth: trayRow.implicitWidth + 10
                width: implicitWidth
                radius: group.theme.chipRadius
                color: group.theme.chipBg

                Row {
                    id: trayRow
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        id: trayRepeater
                        model: slot.key === "tray" ? SystemTray.items : null

                        Rectangle {
                            id: traySlot
                            required property var modelData
                            width: group.theme.chipHeight - 4
                            height: group.theme.chipHeight - 4
                            radius: Math.max(3, group.theme.chipRadius - 3)
                            color: trayHover.containsMouse ? group.theme.chipHover : "transparent"

                            Behavior on color { ColorAnimation { duration: group.theme.hoverMs } }

                            IconImage {
                                anchors.centerIn: parent
                                implicitSize: 16
                                mipmap: true
                                source: traySlot.modelData.icon
                            }

                            MouseArea {
                                id: trayHover
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onClicked: mouse => {
                                    let mapped = traySlot.mapToItem(null, traySlot.width / 2, traySlot.height + 4);
                                    if (mouse.button === Qt.RightButton || traySlot.modelData.onlyMenu)
                                        traySlot.modelData.display(group.barWindow, Math.round(mapped.x), Math.round(mapped.y));
                                    else if (mouse.button === Qt.MiddleButton)
                                        traySlot.modelData.secondaryActivate();
                                    else
                                        traySlot.modelData.activate();
                                }
                                onWheel: wheel => traySlot.modelData.scroll(wheel.angleDelta.y, false)
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: mediaPill
                readonly property bool hasTrack: group.shell.player !== null && group.shell.player.trackTitle !== ""
                readonly property bool isPlaying: group.shell.player !== null &&
                                                  group.shell.player.playbackState === MprisPlaybackState.Playing
                visible: slot.wantMedia
                height: group.theme.chipHeight
                implicitWidth: mediaRow.implicitWidth + 10
                width: implicitWidth
                radius: group.theme.chipRadius
                color: group.shell.showMedia ? group.theme.accentSoft : (labelArea.containsMouse ? group.theme.chipHover : group.theme.chipBg)

                Behavior on color { ColorAnimation { duration: group.theme.hoverMs } }

                Row {
                    id: mediaRow
                    anchors.centerIn: parent
                    spacing: 7

                    Rectangle {
                        visible: slot.mediaHead
                        width: group.theme.chipHeight - 8
                        height: width
                        radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: toggleArea.containsMouse ? group.theme.accent : group.theme.accentSoft

                        Behavior on color { ColorAnimation { duration: group.theme.hoverMs } }

                        Icon {
                            anchors.centerIn: parent
                            theme: group.theme
                            name: mediaPill.isPlaying ? "pause" : "play"
                            size: group.theme.iconPx - 5
                            color: toggleArea.containsMouse ? group.theme.on_accent : group.theme.accent
                        }

                        MouseArea {
                            id: toggleArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: if (group.shell.player) group.shell.player.togglePlaying()
                        }
                    }

                    Text {
                        id: trackLabel
                        visible: slot.mediaTail || slot.mediaJoined
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            if (!group.shell.player) return "";
                            let art = group.shell.player.trackArtist || "";
                            let ttl = group.shell.player.trackTitle || "";
                            return art !== "" ? (art + " — " + ttl) : ttl;
                        }
                        width: Math.min(implicitWidth, 210)
                        elide: Text.ElideRight
                        color: labelArea.containsMouse ? group.theme.text : group.theme.muted
                        font { family: group.theme.fontUi; pixelSize: group.theme.fontPx; weight: Font.Medium }

                        MouseArea {
                            id: labelArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.MiddleButton && group.shell.player)
                                    group.shell.player.togglePlaying();
                                else
                                    group.shell.togglePopup("media");
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: recPill
                visible: slot.wantRec
                height: group.theme.chipHeight
                implicitWidth: recRow.implicitWidth + 16
                width: implicitWidth
                radius: group.theme.chipRadius
                color: group.theme.errorSoft

                SequentialAnimation on opacity {
                    running: recPill.visible && group.theme.animations
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 0.55; duration: 800 }
                    NumberAnimation { from: 0.55; to: 1.0; duration: 800 }
                }

                Row {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        theme: group.theme
                        name: "record"
                        size: group.theme.iconPx - 2
                        color: group.theme.error
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "REC"
                        color: group.theme.error
                        anchors.verticalCenter: parent.verticalCenter
                        font { family: group.theme.fontUi; pixelSize: group.theme.fontPx - 1; weight: Font.Bold }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: Quickshell.execDetached([group.shell.home + "/.config/niri/scripts/record-toggle.sh", "audio", "region"])
                }
            }

            BarChip {
                id: plainChip
                visible: slot.wantPlain
                theme: group.theme
                joinLeft: slot.joinLeft
                joinRight: slot.joinRight
                hpad: slot.caption === "" ? 9 : 10
                active: (slot.key === "custom/clock-center" && group.shell.showNotices) ||
                        (slot.cluster === "sys" && group.shell.showControls)

                Icon {
                    visible: slot.iconName !== ""
                    theme: group.theme
                    name: slot.iconName
                    color: slot.iconColor
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    visible: slot.glyph !== ""
                    text: slot.glyph
                    color: group.theme.accent
                    anchors.verticalCenter: parent.verticalCenter
                    font { family: group.theme.fontUi; pixelSize: group.theme.iconPx }
                }

                Text {
                    id: captionText
                    visible: slot.caption !== ""
                    text: slot.caption
                    width: (slot.key === "cpu" || slot.key === "memory") ? Math.max(implicitWidth, numberRef.implicitWidth) : implicitWidth
                    horizontalAlignment: (slot.key === "cpu" || slot.key === "memory") ? Text.AlignLeft : Text.AlignHCenter
                    color: slot.key === "custom/language" ? group.theme.muted : group.theme.text
                    anchors.verticalCenter: parent.verticalCenter
                    font {
                        family: group.theme.fontUi
                        pixelSize: group.theme.fontPx
                        weight: (slot.key === "custom/clock-center" || slot.key === "custom/language") ? Font.DemiBold : Font.Medium
                    }

                    Text {
                        id: numberRef
                        visible: false
                        text: "100%"
                        font: captionText.font
                    }
                }

                Rectangle {
                    visible: (slot.key === "custom/clock-center" || slot.key === "custom/notifications") && group.shell.unreadCount > 0
                    width: 6
                    height: 6
                    radius: 3
                    color: group.theme.accent
                    anchors.verticalCenter: parent.verticalCenter
                }

                onClicked: mouse => {
                    let scripts = group.shell.home + "/.config/niri/scripts/";
                    let key = slot.key;
                    if (mouse.button === Qt.RightButton) {
                        if (key === "pulseaudio" && group.sink && group.sink.audio)
                            group.sink.audio.muted = !group.sink.audio.muted;
                        else if (key === "custom/bluetooth")
                            Quickshell.execDetached(["blueman-manager"]);
                        else if (key === "network")
                            Quickshell.execDetached(["nm-connection-editor"]);
                        return;
                    }
                    if (mouse.button === Qt.MiddleButton) {
                        if (key === "pulseaudio") Quickshell.execDetached(["pavucontrol"]);
                        return;
                    }
                    if (key === "custom/clock-center" || key === "custom/notifications")
                        group.shell.togglePopup("notices");
                    else if (slot.cluster === "sys")
                        group.shell.togglePopup("controls");
                    else if (key === "custom/language")
                        Quickshell.execDetached(["niri", "msg", "action", "switch-layout", "next"]);
                    else if (key === "custom/power")
                        Quickshell.execDetached(["wlogout"]);
                    else if (key === "custom/wallpaper")
                        Quickshell.execDetached(["python3", scripts + "wallpaper.py"]);
                    else if (slot.shortcut && slot.shortcut.command)
                        Quickshell.execDetached(["sh", "-c", slot.shortcut.command]);
                }

                onWheeled: wheel => {
                    if (slot.key === "pulseaudio" && group.sink && group.sink.audio) {
                        let step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                        group.sink.audio.volume = Math.max(0, Math.min(1.0, group.sink.audio.volume + step));
                    }
                }
            }
        }
    }
}
