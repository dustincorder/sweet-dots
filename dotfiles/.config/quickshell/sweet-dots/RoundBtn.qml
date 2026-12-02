import QtQuick

Rectangle {
    id: rb
    required property var theme
    property string icon: ""
    property color tint: theme.accent
    property color fillColor: theme.chipBg
    signal clicked()
    width: 34
    height: 34
    radius: Math.max(6, Math.min(17, theme.tileRadius))
    color: rbArea.containsMouse ? theme.chipHover : fillColor

    Behavior on color { ColorAnimation { duration: rb.theme.hoverMs } }

    Icon {
        anchors.centerIn: parent
        theme: rb.theme
        name: rb.icon
        size: 17
        color: rb.tint
    }

    MouseArea {
        id: rbArea
        anchors.fill: parent
        hoverEnabled: true
        onClicked: rb.clicked()
    }
}
