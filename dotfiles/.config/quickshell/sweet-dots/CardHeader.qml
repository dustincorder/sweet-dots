import QtQuick

Item {
    id: header
    required property var theme
    property string icon: ""
    property string title: ""
    property string trailing: ""
    default property alias extras: extraRow.data

    implicitHeight: 24
    height: implicitHeight

    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Icon {
            visible: header.icon !== ""
            theme: header.theme
            name: header.icon
            size: 16
            color: header.theme.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: header.title
            color: header.theme.text
            anchors.verticalCenter: parent.verticalCenter
            font { family: header.theme.fontUi; pixelSize: 13; weight: Font.Bold }
        }
    }

    Row {
        id: extraRow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Text {
            visible: header.trailing !== ""
            text: header.trailing
            width: Math.min(implicitWidth, header.width * 0.5)
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignRight
            color: header.theme.muted
            anchors.verticalCenter: parent.verticalCenter
            font { family: header.theme.fontUi; pixelSize: 11 }
        }
    }
}
