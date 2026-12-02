import QtQuick

Image {
    id: icon
    required property var theme
    property string name: ""
    property color color: theme.text
    property real size: theme.iconPx

    width: size
    height: size
    sourceSize: Qt.size(Math.ceil(size * 2), Math.ceil(size * 2))
    fillMode: Image.PreserveAspectFit
    smooth: true
    source: name === "" ? "" : theme.iconUri(name, color, theme.iconStroke)
}
