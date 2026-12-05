import QtQuick
import QtQuick.Layouts

Item {
    id: root
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    readonly property color dangerColor: "#f38ba8"
    readonly property color warnColor: "#f9e2af"

    property var pendingAction: null

    readonly property var actions: [
        { id: "lock", label: "Lock Screen", desc: "Lock desktop session", icon: "lock", tone: "accent" },
        { id: "suspend", label: "Suspend", desc: "Sleep to RAM", icon: "bedtime", tone: "accent" },
        { id: "hibernate", label: "Hibernate", desc: "Sleep to disk", icon: "snooze", tone: "warn" },
        { id: "logout", label: "Log Out", desc: "End Hyprland session", icon: "logout", tone: "warn" },
        { id: "reboot", label: "Reboot", desc: "Restart PC", icon: "restart_alt", tone: "danger" },
        { id: "poweroff", label: "Shutdown", desc: "Power off PC", icon: "power_settings_new", tone: "danger" }
    ]

    function toneColor(tone) {
        if (tone === "danger") return root.dangerColor;
        if (tone === "warn") return root.warnColor;
        return root.accentColor;
    }

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
        border.width: 1
        border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "SYSTEM POWER"
                    font.family: root.fontHeading
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.4
                    color: root.accentColor
                    Layout.fillWidth: true
                }
                Text {
                    text: "Tap any action to confirm"
                    font.family: root.fontBody
                    font.pixelSize: 11
                    color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.58)
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 3
                rowSpacing: 12
                columnSpacing: 12

                Repeater {
                    model: root.actions
                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        readonly property color c: root.toneColor(modelData.tone)

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 16
                        color: tileTap.pressed
                            ? Qt.rgba(c.r, c.g, c.b, 0.28)
                            : Qt.rgba(c.r, c.g, c.b, 0.10)
                        border.width: 1.5
                        border.color: Qt.rgba(c.r, c.g, c.b, tileTap.pressed ? 0.90 : 0.40)
                        scale: tileTap.pressed ? 0.95 : 1.0
                        Behavior on scale { NumberAnimation { duration: 80 } }
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            MatIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                icon: tile.modelData.icon
                                font.pixelSize: 34
                                color: tile.c
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.modelData.label
                                font.family: root.fontHeading
                                font.pixelSize: 15
                                font.bold: true
                                color: root.fgColor
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.modelData.desc
                                font.family: root.fontBody
                                font.pixelSize: 11
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                            }
                        }

                        TapHandler {
                            id: tileTap
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: root.pendingAction = tile.modelData
                        }
                    }
                }
            }

            // Screensaver timeout configuration bar
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                radius: 12
                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.05)
                border.width: 1
                border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 6

                    Row {
                        spacing: 5
                        MatIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "dark_mode"
                            font.pixelSize: 15
                            color: root.accentColor
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "SCREENSAVER"
                            font.family: root.fontHeading
                            font.pixelSize: 11
                            font.bold: true
                            font.letterSpacing: 1.2
                            color: root.accentColor
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Repeater {
                        model: [
                            { secs: 0, label: "Off" },
                            { secs: 30, label: "30s" },
                            { secs: 60, label: "1m" },
                            { secs: 120, label: "2m" },
                            { secs: 300, label: "5m" },
                            { secs: 600, label: "10m" }
                        ]
                        delegate: Rectangle {
                            id: tChip
                            required property var modelData
                            readonly property bool selected: backend.screensaverTimeoutSecs === modelData.secs
                            Layout.preferredHeight: 32
                            Layout.preferredWidth: 46
                            radius: 9
                            color: selected
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.30)
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                            border.width: selected ? 1.5 : 1
                            border.color: selected ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)
                            Text {
                                anchors.centerIn: parent
                                text: tChip.modelData.label
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                font.bold: tChip.selected
                                color: tChip.selected ? root.fgColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.72)
                            }
                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.setScreensaverTimeout(tChip.modelData.secs)
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 32
                        Layout.preferredWidth: 74
                        radius: 9
                        color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22)
                        border.width: 1
                        border.color: root.accentColor
                        Text {
                            anchors.centerIn: parent
                            text: "Start"
                            font.family: root.fontHeading
                            font.pixelSize: 11
                            font.bold: true
                            color: root.accentColor
                        }
                        TapHandler {
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: backend.startScreensaver()
                        }
                    }
                }
            }
        }
    }

    // Touch-safe confirmation overlay
    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Qt.rgba(0, 0, 0, 0.68)
        visible: root.pendingAction !== null
        opacity: visible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 140 } }

        // Swallow taps on backdrop to dismiss
        TapHandler {
            acceptedDevices: PointerDevice.AllDevices
            onTapped: root.pendingAction = null
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 360)
            height: confirmCol.implicitHeight + 40
            radius: 18
            color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.96)
            border.width: 2
            border.color: root.pendingAction ? root.toneColor(root.pendingAction.tone) : root.accentColor

            TapHandler { acceptedDevices: PointerDevice.AllDevices }

            ColumnLayout {
                id: confirmCol
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    margins: 22
                }
                spacing: 12

                MatIcon {
                    Layout.alignment: Qt.AlignHCenter
                    icon: root.pendingAction ? root.pendingAction.icon : ""
                    font.pixelSize: 42
                    color: root.pendingAction ? root.toneColor(root.pendingAction.tone) : root.accentColor
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.pendingAction ? (root.pendingAction.label + "?") : ""
                    font.family: root.fontHeading
                    font.pixelSize: 20
                    font.bold: true
                    color: root.fgColor
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.pendingAction ? ("Are you sure you want to " + root.pendingAction.label.toLowerCase() + "?") : ""
                    font.family: root.fontBody
                    font.pixelSize: 13
                    color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.72)
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        radius: 12
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)
                        border.width: 1
                        border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.20)
                        scale: cancelTap.pressed ? 0.95 : 1.0
                        Behavior on scale { NumberAnimation { duration: 80 } }

                        Text {
                            anchors.centerIn: parent
                            text: "Cancel"
                            font.family: root.fontHeading
                            font.pixelSize: 14
                            font.bold: true
                            color: root.fgColor
                        }
                        TapHandler {
                            id: cancelTap
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: root.pendingAction = null
                        }
                    }

                    Rectangle {
                        readonly property color c: root.pendingAction ? root.toneColor(root.pendingAction.tone) : root.accentColor
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        radius: 12
                        color: Qt.rgba(c.r, c.g, c.b, 0.30)
                        border.width: 1.5
                        border.color: c
                        scale: okTap.pressed ? 0.95 : 1.0
                        Behavior on scale { NumberAnimation { duration: 80 } }

                        Text {
                            anchors.centerIn: parent
                            text: "Confirm"
                            font.family: root.fontHeading
                            font.pixelSize: 14
                            font.bold: true
                            color: parent.c
                        }
                        TapHandler {
                            id: okTap
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: {
                                if (!root.pendingAction) return;
                                const act = root.pendingAction.id;
                                root.pendingAction = null;
                                backend.runPowerAction(act);
                            }
                        }
                    }
                }
            }
        }
    }
}
