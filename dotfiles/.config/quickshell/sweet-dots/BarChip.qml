import QtQuick

Rectangle {
    id: chip
    required property var theme
    property bool joinLeft: false
    property bool joinRight: false
    property bool active: false
    property bool interactive: true
    property color baseColor: theme.chipBg
    property int hpad: 10
    property alias spacing: row.spacing
    readonly property bool hovered: area.containsMouse
    default property alias content: row.data
    signal clicked(var mouse)
    signal wheeled(var wheel)

    height: theme.chipHeight
    implicitWidth: row.implicitWidth + hpad * 2
    width: implicitWidth
    topLeftRadius: joinLeft ? 3 : theme.chipRadius
    bottomLeftRadius: joinLeft ? 3 : theme.chipRadius
    topRightRadius: joinRight ? 3 : theme.chipRadius
    bottomRightRadius: joinRight ? 3 : theme.chipRadius
    color: active ? theme.accentSoft : (interactive && area.containsMouse ? theme.chipHover : baseColor)

    Behavior on color { ColorAnimation { duration: chip.theme.hoverMs } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: chip.interactive
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => chip.clicked(mouse)
        onWheel: wheel => chip.wheeled(wheel)
    }
}
