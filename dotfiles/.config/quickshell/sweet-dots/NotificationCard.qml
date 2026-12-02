import QtQuick
import Quickshell.Services.Notifications
import Quickshell.Widgets

Rectangle {
    id: card
    required property var theme
    required property var notification
    property bool isToast: false
    signal closed()

    readonly property string avatarSrc: theme.notifAvatar(notification)
    readonly property string appIconSrc: theme.notifAppIcon(notification)
    readonly property string titleText: {
        if (!notification) return "";
        return notification.summary || notification.appName || "Notification";
    }
    readonly property string appLabel: {
        if (!notification || !notification.appName) return "";
        return notification.summary ? notification.appName : "";
    }
    readonly property string bodyText: notification && notification.body ? String(notification.body).trim() : ""
    readonly property bool isCritical: notification && notification.urgency === NotificationUrgency.Critical

    implicitHeight: contentRow.implicitHeight + 24
    height: implicitHeight
    radius: theme.tileRadius + 2
    color: isToast ? theme.cardTop : theme.tileBg
    border.width: 1
    border.color: isCritical ? theme.error : (isToast ? theme.accentBorder : theme.subtleBorder)

    Rectangle {
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: 10
            rightMargin: 10
            topMargin: 1
        }
        height: 1
        color: card.theme.bevelLight
    }

    MouseArea {
        id: cardHover
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            if (!card.notification) return;
            let acts = card.notification.actions || [];
            for (let i = 0; i < acts.length; i++) {
                if (acts[i].identifier === "default") {
                    acts[i].invoke();
                    card.closed();
                    return;
                }
            }
            if (card.isToast)
                card.closed();
        }
    }

    Row {
        id: contentRow
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 12
        }
        spacing: 12

        Item {
            width: 40
            height: 40

            ClippingRectangle {
                anchors.fill: parent
                radius: 10
                color: card.theme.accentSoft
                border.width: 1
                border.color: card.theme.subtleBorder

                Image {
                    id: avatarImg
                    visible: status === Image.Ready
                    anchors.fill: parent
                    source: card.avatarSrc
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    mipmap: true
                }

                IconImage {
                    id: appImg
                    visible: avatarImg.status !== Image.Ready && card.appIconSrc !== "" && status === Image.Ready
                    anchors.centerIn: parent
                    implicitSize: 28
                    mipmap: true
                    asynchronous: true
                    source: card.appIconSrc
                }

                Icon {
                    visible: avatarImg.status !== Image.Ready && !appImg.visible
                    anchors.centerIn: parent
                    theme: card.theme
                    name: "bell"
                    size: 20
                    color: card.theme.accent
                }
            }

            Rectangle {
                visible: avatarImg.status === Image.Ready && card.appIconSrc !== "" && card.avatarSrc !== card.appIconSrc
                width: 18
                height: 18
                radius: 9
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: -3
                anchors.bottomMargin: -3
                color: card.theme.surface
                border.width: 1
                border.color: card.theme.subtleBorder

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: 13
                    mipmap: true
                    source: card.appIconSrc
                }
            }
        }

        Column {
            id: textCol
            width: contentRow.width - 40 - 12
            spacing: 4

            Item {
                width: parent.width
                height: 20

                Row {
                    anchors.left: parent.left
                    anchors.right: closeBtn.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Text {
                        text: card.titleText
                        width: Math.min(implicitWidth, parent.width - (appBadge.visible ? appBadge.width + 8 : 0))
                        elide: Text.ElideRight
                        color: card.theme.text
                        font { family: card.theme.fontUi; pixelSize: 13; weight: Font.DemiBold }
                    }

                    Text {
                        id: appBadge
                        visible: card.appLabel !== ""
                        text: "· " + card.appLabel
                        width: Math.min(implicitWidth, 120)
                        elide: Text.ElideRight
                        color: card.theme.muted
                        opacity: 0.78
                        font { family: card.theme.fontUi; pixelSize: 11 }
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Rectangle {
                    id: closeBtn
                    width: 22
                    height: 22
                    radius: 7
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    color: closeArea.containsMouse ? card.theme.tileHover : "transparent"

                    Behavior on color { ColorAnimation { duration: card.theme.hoverMs } }

                    Icon {
                        anchors.centerIn: parent
                        theme: card.theme
                        name: "close"
                        size: 13
                        color: closeArea.containsMouse ? card.theme.text : card.theme.muted
                    }

                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            if (card.isToast)
                                card.closed();
                            else if (card.notification)
                                card.notification.dismiss();
                        }
                    }
                }
            }

            Text {
                visible: card.bodyText !== ""
                width: parent.width
                text: card.bodyText
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: card.isToast ? 3 : 6
                elide: Text.ElideRight
                color: card.theme.muted
                font { family: card.theme.fontUi; pixelSize: 12 }
            }

            Row {
                visible: actionsRepeater.count > 0
                spacing: 6
                topPadding: 4

                Repeater {
                    id: actionsRepeater
                    model: {
                        if (!card.notification || !card.notification.actions) return [];
                        let res = [];
                        let rawActs = card.notification.actions;
                        for (let i = 0; i < rawActs.length; i++) {
                            if (rawActs[i].identifier !== "default" && rawActs[i].text)
                                res.push(rawActs[i]);
                        }
                        return res;
                    }

                    Rectangle {
                        required property var modelData
                        width: actLabel.implicitWidth + 18
                        height: 24
                        radius: 8
                        color: actHover.containsMouse ? card.theme.accent : card.theme.chipBg
                        border.width: 1
                        border.color: card.theme.subtleBorder

                        Text {
                            id: actLabel
                            anchors.centerIn: parent
                            text: modelData.text
                            color: actHover.containsMouse ? card.theme.on_accent : card.theme.accent
                            font { family: card.theme.fontUi; pixelSize: 11; weight: Font.DemiBold }
                        }

                        MouseArea {
                            id: actHover
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                modelData.invoke();
                                card.closed();
                            }
                        }
                    }
                }
            }
        }
    }
}
