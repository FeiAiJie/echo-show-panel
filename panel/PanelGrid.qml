import QtQuick
import QtQuick.Controls

GridView {
    id: grid
    required property var entries
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading
    signal appActivated(var entry)

    readonly property int sidePadding: Math.max(14, Math.round(width * 0.02))
    readonly property int usableWidth: Math.max(200, width - sidePadding * 2)
    readonly property int columns: Math.max(4, Math.min(6, Math.floor(usableWidth / 165)))
    readonly property real tileW: Math.floor(usableWidth / columns)
    readonly property real tileH: Math.round(tileW * 0.86)
    readonly property int iconPx: Math.max(46, Math.min(80, Math.round(tileW * 0.42)))

    clip: true
    interactive: true
    leftMargin: sidePadding
    rightMargin: sidePadding
    topMargin: 6
    bottomMargin: 12
    cellWidth: tileW
    cellHeight: tileH
    boundsBehavior: Flickable.DragOverBounds
    flickableDirection: Flickable.VerticalFlick
    maximumFlickVelocity: 2800
    flickDeceleration: 1800
    cacheBuffer: cellHeight * 3

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            const delta = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y * 0.75;
            const maxY = Math.max(0, grid.contentHeight - grid.height);
            grid.contentY = Math.max(0, Math.min(maxY, grid.contentY - delta));
            event.accepted = true;
        }
    }

    ScrollBar.vertical: ScrollBar {
        policy: ScrollBar.AsNeeded
        width: 6
        contentItem: Rectangle {
            implicitWidth: 6
            radius: 3
            color: Qt.rgba(grid.accentColor.r, grid.accentColor.g, grid.accentColor.b, 0.55)
        }
        background: Rectangle { color: "transparent" }
    }

    model: grid.entries

    delegate: Item {
        id: cell
        required property var modelData
        width: grid.cellWidth
        height: grid.cellHeight

        property bool flashActive: false

        Timer {
            id: flashTimer
            interval: 260
            onTriggered: cell.flashActive = false
        }

        Rectangle {
            anchors {
                fill: parent
                margins: Math.max(4, Math.round(grid.tileW * 0.035))
            }
            radius: Math.max(12, Math.round(grid.tileW * 0.10))
            color: cell.flashActive
                ? Qt.rgba(grid.accentColor.r, grid.accentColor.g, grid.accentColor.b, 0.36)
                : (tileTap.pressed
                    ? Qt.rgba(grid.bgColor.r, grid.bgColor.g, grid.bgColor.b, 0.78)
                    : Qt.rgba(grid.bgColor.r, grid.bgColor.g, grid.bgColor.b, 0.56))
            border.width: cell.flashActive || tileTap.pressed ? 2 : 1
            border.color: cell.flashActive
                ? Qt.rgba(grid.accentColor.r, grid.accentColor.g, grid.accentColor.b, 0.90)
                : Qt.rgba(grid.fgColor.r, grid.fgColor.g, grid.fgColor.b, 0.14)
            scale: tileTap.pressed ? 0.94 : 1.0

            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            Column {
                anchors.centerIn: parent
                width: parent.width - 14
                spacing: Math.max(5, Math.round(grid.tileH * 0.055))

                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: grid.iconPx
                    height: grid.iconPx

                    Image {
                        id: appIcon
                        anchors.fill: parent
                        source: modelData.icon ? ("image://appicon/" + encodeURIComponent(modelData.icon)) : ""
                        sourceSize.width: grid.iconPx
                        sourceSize.height: grid.iconPx
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        asynchronous: true
                        visible: status === Image.Ready
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: appIcon.status !== Image.Ready
                        radius: Math.round(width * 0.24)
                        color: Qt.rgba(grid.accentColor.r, grid.accentColor.g, grid.accentColor.b, 0.22)
                        border.width: 1
                        border.color: Qt.rgba(grid.accentColor.r, grid.accentColor.g, grid.accentColor.b, 0.45)

                        Text {
                            anchors.centerIn: parent
                            text: (modelData.name || "?").trim().charAt(0).toUpperCase()
                            color: grid.fgColor
                            font.family: grid.fontHeading
                            font.pixelSize: Math.round(parent.height * 0.46)
                            font.bold: true
                        }
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData.name || ""
                    color: grid.fgColor
                    font.family: grid.fontBody
                    font.pixelSize: Math.max(12, Math.min(17, Math.round(grid.tileW * 0.088)))
                    font.weight: Font.Medium
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    lineHeight: 1.08
                }
            }

            TapHandler {
                id: tileTap
                acceptedDevices: PointerDevice.AllDevices
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    cell.flashActive = true;
                    flashTimer.restart();
                    grid.appActivated(cell.modelData);
                }
            }
        }
    }
}
