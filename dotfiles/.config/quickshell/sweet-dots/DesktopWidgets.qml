import QtQuick

Column {
    id: root
    required property var shell
    readonly property var theme: shell.theme
    property int cardWidth: theme.deskWidth
    readonly property bool isRu: shell.prefs.language !== "en"

    width: cardWidth
    spacing: 12
    opacity: shell.inOverview ? 0.0 : 1.0
    visible: opacity > 0.01

    Behavior on opacity { NumberAnimation { duration: root.theme.openMs } }

    PlayerCard {
        theme: root.theme
        player: root.shell.player
        cardWidth: root.cardWidth
        shellPrefsLanguage: root.shell.prefs.language || "ru"
        visible: root.shell.prefs.show_desktop_player && root.shell.player !== null && root.shell.player.trackTitle !== ""
    }

    ChromeBox {
        theme: root.theme
        visible: root.shell.prefs.desktop_metrics !== false
        width: root.cardWidth
        implicitHeight: metricsCol.implicitHeight + root.theme.pad * 2
        height: implicitHeight

        Column {
            id: metricsCol
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: root.theme.pad
            }
            spacing: 12

            CardHeader {
                width: parent.width
                theme: root.theme
                icon: "monitor"
                title: root.isRu ? "Система" : "System"
                trailing: (root.isRu ? "работает " : "up ") + (root.shell.data.uptime || "0m")
            }

            Grid {
                width: parent.width
                columns: 2
                spacing: 10

                Repeater {
                    model: [
                        { key: "cpu", label: "CPU", icon: "cpu" },
                        { key: "mem", label: "MEM", icon: "memory" },
                        { key: "net", label: "NET", icon: "net" },
                        { key: "disk", label: "DISK", icon: "disk" }
                    ]

                    Rectangle {
                        id: metricTile
                        required property var modelData
                        width: (metricsCol.width - 10) / 2
                        height: 112
                        radius: root.theme.tileRadius
                        color: root.theme.tileBg
                        border.width: 1
                        border.color: root.theme.subtleBorder

                        readonly property var series: {
                            let h = root.shell.data.hist;
                            return (h && h[modelData.key]) ? h[modelData.key] : [];
                        }
                        readonly property color accentWatch: root.theme.accent

                        onSeriesChanged: sparkCanvas.requestPaint()
                        onAccentWatchChanged: sparkCanvas.requestPaint()

                        Column {
                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: 12
                            }
                            spacing: 3

                            Row {
                                spacing: 6

                                Icon {
                                    theme: root.theme
                                    name: metricTile.modelData.icon
                                    size: 14
                                    color: root.theme.accent
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: metricTile.modelData.label
                                    color: root.theme.muted
                                    anchors.verticalCenter: parent.verticalCenter
                                    font { family: root.theme.fontUi; pixelSize: 11; weight: Font.Bold }
                                }
                            }

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: {
                                    let d = root.shell.data;
                                    switch (metricTile.modelData.key) {
                                    case "cpu": return (d.cpu || 0) + "%";
                                    case "mem": return (d.mem || 0) + "%";
                                    case "net": return d.net || "0 B/s";
                                    default: return d.disk || "0 B/s";
                                    }
                                }
                                color: root.theme.text
                                font { family: root.theme.fontUi; pixelSize: 20; weight: Font.Bold }
                            }

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: {
                                    let d = root.shell.data;
                                    switch (metricTile.modelData.key) {
                                    case "cpu": return d.temp !== null && d.temp !== undefined ? (d.temp + "°C") : " ";
                                    case "mem": return d.mem_gb || "";
                                    case "net": return "↓ " + (d.down || "0") + " · ↑ " + (d.up || "0");
                                    default: return "R " + (d.read || "0") + " · W " + (d.write || "0");
                                    }
                                }
                                color: root.theme.muted
                                font { family: root.theme.fontUi; pixelSize: 11 }
                            }
                        }

                        Canvas {
                            id: sparkCanvas
                            anchors {
                                left: parent.left
                                right: parent.right
                                bottom: parent.bottom
                                leftMargin: 10
                                rightMargin: 10
                                bottomMargin: 8
                            }
                            height: 28
                            antialiasing: true
                            onPaint: {
                                let ctx = getContext("2d");
                                ctx.reset();
                                let pts = metricTile.series;
                                if (!pts || pts.length < 2 || width <= 2 || height <= 2) return;
                                let floorPeak = (metricTile.modelData.key === "cpu" || metricTile.modelData.key === "mem")
                                                ? 100.0
                                                : (metricTile.modelData.key === "disk" ? 1048576.0 : 65536.0);
                                let peak = floorPeak;
                                for (let i = 0; i < pts.length; i++) {
                                    if (pts[i] > peak) peak = pts[i];
                                }
                                let c = Qt.color(root.theme.accent);
                                let stepX = width / (pts.length - 1);
                                let coords = [];
                                for (let i = 0; i < pts.length; i++) {
                                    let norm = Math.max(0, Math.min(1, pts[i] / peak));
                                    coords.push({ x: i * stepX, y: height - 2 - norm * (height - 5) });
                                }
                                ctx.beginPath();
                                ctx.moveTo(coords[0].x, coords[0].y);
                                for (let i = 0; i < coords.length - 1; i++) {
                                    let mx = (coords[i].x + coords[i + 1].x) / 2;
                                    ctx.bezierCurveTo(mx, coords[i].y, mx, coords[i + 1].y, coords[i + 1].x, coords[i + 1].y);
                                }
                                ctx.lineTo(coords[coords.length - 1].x, height);
                                ctx.lineTo(coords[0].x, height);
                                ctx.closePath();
                                let grad = ctx.createLinearGradient(0, 0, 0, height);
                                grad.addColorStop(0.0, Qt.rgba(c.r, c.g, c.b, 0.32));
                                grad.addColorStop(1.0, Qt.rgba(c.r, c.g, c.b, 0.0));
                                ctx.fillStyle = grad;
                                ctx.fill();

                                ctx.beginPath();
                                ctx.moveTo(coords[0].x, coords[0].y);
                                for (let i = 0; i < coords.length - 1; i++) {
                                    let mx = (coords[i].x + coords[i + 1].x) / 2;
                                    ctx.bezierCurveTo(mx, coords[i].y, mx, coords[i + 1].y, coords[i + 1].x, coords[i + 1].y);
                                }
                                ctx.strokeStyle = Qt.rgba(c.r, c.g, c.b, 0.95);
                                ctx.lineWidth = 1.8;
                                ctx.lineCap = "round";
                                ctx.stroke();
                            }
                        }
                    }
                }
            }
        }
    }
}
