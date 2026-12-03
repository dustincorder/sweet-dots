import QtQuick
import Quickshell.Services.Mpris
import Quickshell.Widgets

ChromeBox {
    id: card
    required property var player
    property int cardWidth: theme.deskWidth

    width: cardWidth
    implicitHeight: body.implicitHeight + theme.pad * 2
    height: implicitHeight
    visible: player !== null && player.trackTitle !== ""

    property int fallbackStage: 0
    readonly property string rawTrackUrl: player && player.metadata ? String(player.metadata["xesam:url"] || "") : ""
    readonly property string trackArt: player ? String(player.trackArtUrl || "") : ""
    readonly property string videoId: {
        let m = rawTrackUrl.match(/[?&]v=([a-zA-Z0-9_-]{11})/);
        if (m) return m[1];
        let s = rawTrackUrl.match(/youtu\.be\/([a-zA-Z0-9_-]{11})/);
        return s ? s[1] : "";
    }
    readonly property string resolvedCover: {
        if (videoId !== "") {
            if (fallbackStage === 0) return "https://i.ytimg.com/vi/" + videoId + "/maxresdefault.jpg";
            if (fallbackStage === 1) return "https://i.ytimg.com/vi/" + videoId + "/hqdefault.jpg";
        }
        return trackArt;
    }
    readonly property bool isRu: shellPrefsLanguage !== "en"
    property string shellPrefsLanguage: "ru"

    onVideoIdChanged: fallbackStage = 0
    onTrackArtChanged: if (videoId === "") fallbackStage = 0

    readonly property bool isPlaying: player !== null && player.playbackState === MprisPlaybackState.Playing
    readonly property string trackKey: player ? (player.trackTitle + "|" + player.trackArtist) : ""
    property real knownLength: 0
    readonly property bool hasDuration: knownLength > 0
    readonly property real progressRatio: {
        if (!hasDuration || !player) return 0;
        return Math.max(0, Math.min(1, player.position / knownLength));
    }

    function syncLength() {
        if (player && player.lengthSupported && player.length > 0)
            knownLength = player.length;
    }

    onTrackKeyChanged: {
        knownLength = 0;
        syncLength();
    }
    Component.onCompleted: syncLength()

    function fmtClock(sec) {
        let s = Math.max(0, Math.floor(sec || 0));
        let m = Math.floor(s / 60);
        let r = s % 60;
        return m + ":" + (r < 10 ? "0" + r : r);
    }

    Timer {
        running: card.visible && card.isPlaying
        repeat: true
        interval: 500
        onTriggered: if (card.player) card.player.positionChanged()
    }

    Timer {
        running: card.player !== null
        repeat: true
        interval: 1000
        onTriggered: card.syncLength()
    }

    Column {
        id: body
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: card.theme.pad
        }
        spacing: 12

        CardHeader {
            width: parent.width
            theme: card.theme
            icon: "music"
            title: card.isRu ? "Сейчас играет" : "Now playing"
            trailing: card.player ? (card.player.identity || "") : ""
        }

        Row {
            width: parent.width
            spacing: 14

            ClippingRectangle {
                width: 96
                height: 96
                radius: card.theme.tileRadius
                color: card.theme.tileBg
                border.width: 1
                border.color: card.theme.subtleBorder

                Image {
                    id: artImg
                    visible: card.resolvedCover !== "" && status === Image.Ready
                    anchors.fill: parent
                    source: card.resolvedCover
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    mipmap: true
                    sourceSize: Qt.size(360, 360)
                    onStatusChanged: {
                        if (status === Image.Error && card.fallbackStage < 2)
                            card.fallbackStage += 1;
                    }
                }

                Icon {
                    visible: !artImg.visible
                    anchors.centerIn: parent
                    theme: card.theme
                    name: "music"
                    size: 34
                    color: card.theme.accent
                }
            }

            Column {
                width: parent.width - 96 - 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                Text {
                    width: parent.width
                    text: card.player ? card.player.trackTitle : ""
                    color: card.theme.text
                    elide: Text.ElideRight
                    font { family: card.theme.fontUi; pixelSize: 16; weight: Font.Bold }
                }

                Text {
                    visible: text !== ""
                    width: parent.width
                    text: card.player ? (card.player.trackArtist || "") : ""
                    color: card.theme.muted
                    elide: Text.ElideRight
                    font { family: card.theme.fontUi; pixelSize: 12 }
                }

                Row {
                    spacing: 10
                    topPadding: 4

                    Rectangle {
                        width: 32
                        height: 32
                        radius: 16
                        anchors.verticalCenter: parent.verticalCenter
                        color: prevArea.containsMouse ? card.theme.chipHover : card.theme.chipBg

                        Behavior on color { ColorAnimation { duration: card.theme.hoverMs } }

                        Icon {
                            anchors.centerIn: parent
                            theme: card.theme
                            name: "prev"
                            size: 16
                            color: card.theme.text
                        }

                        MouseArea {
                            id: prevArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: if (card.player && card.player.canGoPrevious) card.player.previous()
                        }
                    }

                    Rectangle {
                        width: 40
                        height: 40
                        radius: 20
                        anchors.verticalCenter: parent.verticalCenter
                        color: card.theme.accent
                        opacity: playArea.containsMouse ? 0.88 : 1.0

                        Behavior on opacity { NumberAnimation { duration: card.theme.hoverMs } }

                        Icon {
                            anchors.centerIn: parent
                            theme: card.theme
                            name: card.isPlaying ? "pause" : "play"
                            size: 18
                            color: card.theme.on_accent
                        }

                        MouseArea {
                            id: playArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: if (card.player && card.player.canTogglePlaying) card.player.togglePlaying()
                        }
                    }

                    Rectangle {
                        width: 32
                        height: 32
                        radius: 16
                        anchors.verticalCenter: parent.verticalCenter
                        color: nextArea.containsMouse ? card.theme.chipHover : card.theme.chipBg

                        Behavior on color { ColorAnimation { duration: card.theme.hoverMs } }

                        Icon {
                            anchors.centerIn: parent
                            theme: card.theme
                            name: "next"
                            size: 16
                            color: card.theme.text
                        }

                        MouseArea {
                            id: nextArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: if (card.player && card.player.canGoNext) card.player.next()
                        }
                    }
                }
            }
        }

        Row {
            width: parent.width
            spacing: 10

            Text {
                id: elapsedTxt
                text: card.player ? card.fmtClock(card.player.position) : "0:00"
                color: card.theme.muted
                anchors.verticalCenter: parent.verticalCenter
                font { family: card.theme.fontUi; pixelSize: 11 }
            }

            Item {
                id: trackWrap
                width: parent.width - elapsedTxt.width - totalTxt.width - 20
                height: 16
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    id: trough
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 6
                    radius: 3
                    color: card.theme.tileBg
                    clip: true

                    Rectangle {
                        visible: card.hasDuration
                        width: parent.width * card.progressRatio
                        height: parent.height
                        radius: 3
                        color: card.theme.accent
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutQuad } }
                    }

                    Rectangle {
                        id: livePulse
                        visible: !card.hasDuration && card.isPlaying
                        width: parent.width * 0.32
                        height: parent.height
                        radius: 3
                        color: card.theme.accent
                        opacity: 0.75
                        SequentialAnimation on x {
                            running: livePulse.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: 0; to: Math.max(0, trough.width * 0.68); duration: 1300; easing.type: Easing.InOutSine }
                            NumberAnimation { from: Math.max(0, trough.width * 0.68); to: 0; duration: 1300; easing.type: Easing.InOutSine }
                        }
                    }
                }

                Rectangle {
                    visible: card.hasDuration && seekArea.containsMouse
                    width: 12
                    height: 12
                    radius: 6
                    x: Math.max(0, Math.min(parent.width - width, parent.width * card.progressRatio - width / 2))
                    anchors.verticalCenter: parent.verticalCenter
                    color: card.theme.accent
                }

                MouseArea {
                    id: seekArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: card.hasDuration && card.player !== null && card.player.canSeek
                    function seekAt(px) {
                        if (!card.player || !card.hasDuration) return;
                        let ratio = Math.max(0, Math.min(1, px / Math.max(1, trackWrap.width)));
                        card.player.position = card.knownLength * ratio;
                    }
                    onPressed: mouse => seekAt(mouse.x)
                    onPositionChanged: mouse => { if (pressed) seekAt(mouse.x); }
                }
            }

            Text {
                id: totalTxt
                text: card.hasDuration ? card.fmtClock(card.knownLength) : "LIVE"
                color: card.theme.muted
                anchors.verticalCenter: parent.verticalCenter
                font { family: card.theme.fontUi; pixelSize: 11 }
            }
        }
    }
}
