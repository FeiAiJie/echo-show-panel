import QtQuick

// Shared Material Symbols Rounded icon component matching Desktop Quickshell's Icon.qml.
Text {
    id: iconRoot

    required property string icon
    property real fill: 0
    property int weight: 400

    font.family: "Material Symbols Rounded"
    font.hintingPreference: Font.PreferFullHinting
    renderType: Text.NativeRendering
    text: iconRoot.icon

    font.variableAxes: {
        "FILL": iconRoot.fill,
        "opsz": 24,
        "GRAD": 0,
        "wght": iconRoot.weight
    }
}
