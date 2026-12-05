import QtQuick
import QtQuick.Layouts

Item {
    id: root
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        Repeater {
            model: backend.workspaceMonitors || []
            delegate: Rectangle {
                id: monCard
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 16
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
                border.width: 1
                border.color: modelData.focused
                    ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.55)
                    : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        MatIcon {
                            icon: "monitor"
                            font.pixelSize: 17
                            color: root.accentColor
                        }
                        Text {
                            text: (monCard.modelData.role || "").toUpperCase() + " · " + (monCard.modelData.name || "")
                            font.family: root.fontHeading
                            font.pixelSize: 12
                            font.bold: true
                            font.letterSpacing: 1.2
                            color: root.fgColor
                        }
                        Rectangle {
                            visible: !!monCard.modelData.focused
                            height: 18
                            width: focTxt.implicitWidth + 12
                            radius: 9
                            color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                            border.width: 1
                            border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.65)
                            Text {
                                id: focTxt
                                anchors.centerIn: parent
                                text: "FOCUSED"
                                font.family: root.fontHeading
                                font.pixelSize: 9
                                font.bold: true
                                color: root.accentColor
                            }
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: monCard.modelData.res || ""
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 11
                            color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.58)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10

                        Repeater {
                            model: monCard.modelData.workspaces || []
                            delegate: Rectangle {
                                id: wsTile
                                required property var modelData
                                readonly property bool isActive: !!modelData.active
                                readonly property bool isOccupied: !!modelData.occupied

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 14
                                color: isActive
                                    ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.34)
                                    : (wsTap.pressed
                                        ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.20)
                                        : (isOccupied
                                            ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)
                                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.04)))
                                border.width: isActive ? 2 : 1
                                border.color: isActive
                                    ? root.accentColor
                                    : (isOccupied
                                        ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.22)
                                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08))
                                scale: wsTap.pressed ? 0.94 : 1.0
                                Behavior on scale { NumberAnimation { duration: 80 } }
                                Behavior on color { ColorAnimation { duration: 140 } }

                                // Top corner workspace number
                                Text {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.margins: 8
                                    text: String(wsTile.modelData.id)
                                    font.family: "JetBrainsMono Nerd Font Mono"
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: wsTile.isActive
                                        ? root.accentColor
                                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.55)
                                }

                                // Top-right window count badge
                                Rectangle {
                                    visible: (wsTile.modelData.windows || 0) > 0
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 7
                                    height: 18
                                    width: Math.max(18, winCountTxt.implicitWidth + 8)
                                    radius: 9
                                    color: wsTile.isActive
                                        ? root.accentColor
                                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.18)
                                    Text {
                                        id: winCountTxt
                                        anchors.centerIn: parent
                                        text: String(wsTile.modelData.windows || 0)
                                        font.family: "JetBrainsMono Nerd Font Mono"
                                        font.pixelSize: 10
                                        font.bold: true
                                        color: wsTile.isActive ? root.bgColor : root.fgColor
                                    }
                                }

                                // Center Kanji glyph
                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -8
                                    text: wsTile.modelData.kanji || String(wsTile.modelData.id)
                                    font.family: root.fontHeading
                                    font.pixelSize: 30
                                    font.bold: true
                                    color: wsTile.isActive
                                        ? root.fgColor
                                        : (wsTile.isOccupied
                                            ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.90)
                                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.42))
                                }

                                // Bottom app preview label
                                Text {
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        bottom: parent.bottom
                                        leftMargin: 6
                                        rightMargin: 6
                                        bottomMargin: 8
                                    }
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: {
                                        const apps = wsTile.modelData.apps || [];
                                        if (apps.length === 0) return wsTile.isActive ? "Active" : "Empty";
                                        return apps.join(" · ");
                                    }
                                    font.family: root.fontBody
                                    font.pixelSize: 10
                                    color: wsTile.isOccupied || wsTile.isActive
                                        ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.78)
                                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.36)
                                }

                                TapHandler {
                                    id: wsTap
                                    acceptedDevices: PointerDevice.AllDevices
                                    onTapped: backend.focusWorkspace(wsTile.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Fallback message if Hyprland monitors haven't loaded yet
        Rectangle {
            visible: (backend.workspaceMonitors || []).length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
            Text {
                anchors.centerIn: parent
                text: "Loading Hyprland workspaces…"
                font.family: root.fontHeading
                font.pixelSize: 15
                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.72)
            }
        }
    }
}
