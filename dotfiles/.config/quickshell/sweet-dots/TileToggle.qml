import QtQuick

Rectangle {
    id: tg
    required property var theme
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool lit: false
    signal clicked(var mouse)
    height: 56
    radius: theme.tileRadius
    color: tgArea.containsMouse ? theme.tileHover : (lit ? theme.accentSoft : theme.tileBg)
    border.width: 1
    border.color: lit ? theme.accentBorder : theme.subtleBorder

    Behavior on color { ColorAnimation { duration: tg.theme.hoverMs } }

    Row {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 10
        spacing: 10

        Icon {
            theme: tg.theme
            name: tg.icon
            size: 20
            color: tg.theme.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            width: parent.width - 30
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            Text {
                text: tg.title
                color: tg.theme.text
                font { family: tg.theme.fontUi; pixelSize: 12; weight: Font.DemiBold }
            }

            Text {
                width: parent.width
                elide: Text.ElideRight
                text: tg.subtitle
                color: tg.theme.muted
                font { family: tg.theme.fontUi; pixelSize: 11 }
            }
        }
    }

    MouseArea {
        id: tgArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => tg.clicked(mouse)
    }
}
