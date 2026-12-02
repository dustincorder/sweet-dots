import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire

ChromeBox {
    id: panel
    required property var shell
    width: 380
    implicitHeight: bodyCol.implicitHeight + theme.pad * 2
    height: implicitHeight

    property bool showSinks: false
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property real vol: sink && sink.audio ? Math.max(0, Math.min(1.0, sink.audio.volume)) : 0
    readonly property bool muted: !sink || !sink.audio || sink.audio.muted
    readonly property real micVol: source && source.audio ? Math.max(0, Math.min(1.0, source.audio.volume)) : 0
    readonly property bool micMuted: !source || !source.audio || source.audio.muted
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool isRu: shell.prefs.language !== "en"

    Column {
        id: bodyCol
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: panel.theme.pad
        }
        spacing: 12

        CardHeader {
            width: parent.width
            theme: panel.theme
            icon: "sliders"
            title: panel.isRu ? "Быстрые настройки" : "Quick settings"
        }

        Row {
            width: parent.width
            spacing: 8

            TileToggle {
                theme: panel.theme
                width: (parent.width - 8) / 2
                icon: {
                    let kind = panel.shell.data.network ? panel.shell.data.network.kind : "off";
                    return kind === "wired" ? "ethernet" : (kind === "wifi" ? "wifi" : "wifi-off");
                }
                title: panel.isRu ? "Сеть" : "Network"
                subtitle: {
                    let net = panel.shell.data.network;
                    if (!net || net.kind === "off") return panel.isRu ? "Отключено" : "Offline";
                    return net.iface || (net.kind === "wired" ? "Ethernet" : "Wi-Fi");
                }
                lit: panel.shell.data.network && panel.shell.data.network.kind !== "off"
                onClicked: {
                    panel.shell.closePopups();
                    Quickshell.execDetached(["nm-connection-editor"]);
                }
            }

            TileToggle {
                theme: panel.theme
                width: (parent.width - 8) / 2
                icon: panel.btAdapter && panel.btAdapter.enabled ? "bluetooth" : "bluetooth-off"
                title: "Bluetooth"
                subtitle: {
                    if (!panel.btAdapter) return "—";
                    if (!panel.btAdapter.enabled) return panel.isRu ? "Выкл" : "Off";
                    let devs = panel.btAdapter.devices ? panel.btAdapter.devices.values : [];
                    for (let i = 0; i < devs.length; i++) {
                        if (devs[i].connected) return devs[i].name || "Connected";
                    }
                    return panel.isRu ? "Вкл" : "On";
                }
                lit: panel.btAdapter !== null && panel.btAdapter.enabled
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        panel.shell.closePopups();
                        Quickshell.execDetached(["blueman-manager"]);
                    } else if (panel.btAdapter) {
                        panel.btAdapter.enabled = !panel.btAdapter.enabled;
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            implicitHeight: audioInner.implicitHeight + 24
            height: implicitHeight
            radius: panel.theme.tileRadius
            color: panel.theme.tileBg
            border.width: 1
            border.color: panel.theme.subtleBorder

            Column {
                id: audioInner
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 12
                }
                spacing: 8

                Row {
                    width: parent.width
                    spacing: 10

                    RoundBtn {
                        theme: panel.theme
                        icon: panel.muted ? "volume-mute" : (panel.vol < 0.34 ? "volume-low" : "volume-high")
                        tint: panel.muted ? panel.theme.error : panel.theme.accent
                        fillColor: panel.muted ? panel.theme.errorSoft : panel.theme.chipBg
                        onClicked: if (panel.sink && panel.sink.audio) panel.sink.audio.muted = !panel.sink.audio.muted
                    }

                    LevelSlider {
                        theme: panel.theme
                        width: parent.width - 34 - 44 - 34 - 30
                        anchors.verticalCenter: parent.verticalCenter
                        value: panel.vol
                        dim: panel.muted
                        onMoved: ratio => {
                            if (!panel.sink || !panel.sink.audio) return;
                            panel.sink.audio.muted = false;
                            panel.sink.audio.volume = ratio;
                        }
                    }

                    Text {
                        width: 44
                        horizontalAlignment: Text.AlignRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(panel.vol * 100) + "%"
                        color: panel.theme.text
                        font { family: panel.theme.fontUi; pixelSize: 12; weight: Font.DemiBold }
                    }

                    RoundBtn {
                        theme: panel.theme
                        width: 30
                        height: 30
                        icon: panel.showSinks ? "chevron-up" : "chevron-down"
                        tint: panel.theme.muted
                        fillColor: "transparent"
                        onClicked: panel.showSinks = !panel.showSinks
                    }
                }

                Column {
                    visible: panel.showSinks
                    width: parent.width
                    spacing: 4

                    Repeater {
                        model: {
                            let res = [];
                            let nodes = Pipewire.nodes.values;
                            for (let i = 0; i < nodes.length; i++) {
                                let n = nodes[i];
                                if (n && n.isSink && !n.isStream && n.audio)
                                    res.push(n);
                            }
                            return res;
                        }

                        Rectangle {
                            id: sinkRow
                            required property var modelData
                            readonly property bool active: panel.sink && modelData.id === panel.sink.id
                            width: audioInner.width
                            height: 30
                            radius: Math.max(4, panel.theme.tileRadius - 3)
                            color: active ? panel.theme.accentSoft : (sinkHover.containsMouse ? panel.theme.chipHover : "transparent")

                            Behavior on color { ColorAnimation { duration: panel.theme.hoverMs } }

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Icon {
                                    theme: panel.theme
                                    name: "check"
                                    size: 14
                                    color: panel.theme.accent
                                    opacity: sinkRow.active ? 1 : 0
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    width: parent.width - 22
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: sinkRow.modelData.description || sinkRow.modelData.nickname || sinkRow.modelData.name
                                    color: sinkRow.active ? panel.theme.accent : panel.theme.text
                                    font { family: panel.theme.fontUi; pixelSize: 11; weight: sinkRow.active ? Font.DemiBold : Font.Normal }
                                }
                            }

                            MouseArea {
                                id: sinkHover
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: Pipewire.preferredDefaultAudioSink = sinkRow.modelData
                            }
                        }
                    }
                }

                Row {
                    visible: panel.source !== null && panel.source.audio !== null
                    width: parent.width
                    spacing: 10

                    RoundBtn {
                        theme: panel.theme
                        icon: panel.micMuted ? "mic-off" : "mic"
                        tint: panel.micMuted ? panel.theme.error : panel.theme.accent
                        fillColor: panel.micMuted ? panel.theme.errorSoft : panel.theme.chipBg
                        onClicked: if (panel.source && panel.source.audio) panel.source.audio.muted = !panel.source.audio.muted
                    }

                    LevelSlider {
                        theme: panel.theme
                        width: parent.width - 34 - 44 - 20
                        anchors.verticalCenter: parent.verticalCenter
                        value: panel.micVol
                        dim: panel.micMuted
                        onMoved: ratio => {
                            if (!panel.source || !panel.source.audio) return;
                            panel.source.audio.muted = false;
                            panel.source.audio.volume = ratio;
                        }
                    }

                    Text {
                        width: 44
                        horizontalAlignment: Text.AlignRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(panel.micVol * 100) + "%"
                        color: panel.theme.muted
                        font { family: panel.theme.fontUi; pixelSize: 12 }
                    }
                }

                Row {
                    visible: panel.shell.data.backlight !== null && panel.shell.data.backlight !== undefined
                    width: parent.width
                    spacing: 10

                    Item {
                        width: 34
                        height: 34

                        Icon {
                            anchors.centerIn: parent
                            theme: panel.theme
                            name: "sun"
                            size: 18
                            color: panel.theme.accent
                        }
                    }

                    LevelSlider {
                        theme: panel.theme
                        width: parent.width - 34 - 44 - 20
                        anchors.verticalCenter: parent.verticalCenter
                        value: (panel.shell.data.backlight || 0) / 100
                        onMoved: ratio => {
                            let pct = Math.max(5, Math.round(ratio * 100));
                            Quickshell.execDetached(["brightnessctl", "-c", "backlight", "set", pct + "%", "-q"]);
                        }
                    }

                    Text {
                        width: 44
                        horizontalAlignment: Text.AlignRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: (panel.shell.data.backlight || 0) + "%"
                        color: panel.theme.text
                        font { family: panel.theme.fontUi; pixelSize: 12; weight: Font.DemiBold }
                    }
                }
            }
        }

        Row {
            width: parent.width
            spacing: 8

            Repeater {
                model: [
                    { icon: "sliders", label: panel.isRu ? "Настройки" : "Settings", cmd: ["python3", panel.shell.home + "/.config/niri/scripts/settings.py"] },
                    { icon: "image", label: panel.isRu ? "Обои" : "Wallpaper", cmd: ["python3", panel.shell.home + "/.config/niri/scripts/wallpaper.py"] },
                    { icon: "mixer", label: panel.isRu ? "Микшер" : "Mixer", cmd: ["pavucontrol"] }
                ]

                Rectangle {
                    id: quick
                    required property var modelData
                    width: (bodyCol.width - 16) / 3
                    height: 36
                    radius: panel.theme.tileRadius
                    color: quickArea.containsMouse ? panel.theme.tileHover : panel.theme.tileBg
                    border.width: 1
                    border.color: panel.theme.subtleBorder

                    Behavior on color { ColorAnimation { duration: panel.theme.hoverMs } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Icon {
                            theme: panel.theme
                            name: quick.modelData.icon
                            size: 15
                            color: panel.theme.accent
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: quick.modelData.label
                            color: panel.theme.text
                            anchors.verticalCenter: parent.verticalCenter
                            font { family: panel.theme.fontUi; pixelSize: 11; weight: Font.Medium }
                        }
                    }

                    MouseArea {
                        id: quickArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            panel.shell.closePopups();
                            Quickshell.execDetached(quick.modelData.cmd);
                        }
                    }
                }
            }
        }
    }
}
