import QtQuick

Item {
    id: slider
    required property var theme
    property real value: 0
    property bool dim: false
    signal moved(real ratio)
    height: 28

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 6
        radius: 3
        color: slider.theme.chipBg

        Rectangle {
            width: parent.width * slider.value
            height: parent.height
            radius: 3
            color: slider.dim ? slider.theme.muted : slider.theme.accent
            Behavior on width { NumberAnimation { duration: 90 } }
        }
    }

    Rectangle {
        width: 14
        height: 14
        radius: 7
        x: Math.max(0, Math.min(slider.width - width, slider.width * slider.value - width / 2))
        anchors.verticalCenter: parent.verticalCenter
        color: slider.dim ? slider.theme.muted : slider.theme.accent
        border.width: 2
        border.color: slider.theme.cardTop
        scale: sliderArea.pressed ? 1.15 : 1.0
        Behavior on scale { NumberAnimation { duration: 100 } }
    }

    MouseArea {
        id: sliderArea
        anchors.fill: parent
        function apply(px) { slider.moved(Math.max(0, Math.min(1, px / Math.max(1, slider.width)))); }
        onPressed: mouse => apply(mouse.x)
        onPositionChanged: mouse => { if (pressed) apply(mouse.x); }
    }
}
