import QtQuick

Rectangle {
    id: surface
    required property var theme
    property int cornerRadius: theme.cardRadius
    property color topColor: theme.cardTop
    property color bottomColor: theme.cardBottom
    property color strokeColor: theme.subtleBorder
    property bool showHighlight: true

    radius: cornerRadius
    border.width: 1
    border.color: strokeColor
    gradient: Gradient {
        GradientStop { position: 0.0; color: surface.topColor }
        GradientStop { position: 1.0; color: surface.bottomColor }
    }

    Rectangle {
        visible: surface.showHighlight
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: Math.max(4, surface.cornerRadius - 4)
            rightMargin: Math.max(4, surface.cornerRadius - 4)
            topMargin: 1
        }
        height: 1
        color: surface.theme.bevelLight
    }
}
