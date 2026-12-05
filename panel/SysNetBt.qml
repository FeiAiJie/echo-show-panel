import QtQuick
import QtQuick.Layouts

Item {
    id: root
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    readonly property var net: backend.netData || ({})
    readonly property var bt: backend.btData || ({})
    readonly property color dangerColor: "#f38ba8"
    readonly property color okColor: "#a6e3a1"

    component TogglePill: Rectangle {
        id: pill
        property bool checked: false
        signal toggled()
        implicitWidth: 52
        implicitHeight: 28
        radius: 14
        color: checked
            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.36)
            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)
        border.width: 1
        border.color: checked ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.22)
        Behavior on color { ColorAnimation { duration: 140 } }

        Rectangle {
            width: 20; height: 20; radius: 10
            anchors.verticalCenter: parent.verticalCenter
            x: pill.checked ? parent.width - width - 4 : 4
            color: pill.checked ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }
        TapHandler {
            acceptedDevices: PointerDevice.AllDevices
            onTapped: pill.toggled()
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 10

        // LEFT CARD: NETWORKING
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
            border.width: 1
            border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.32)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // Header + Wi-Fi radio toggle + scan
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: "NETWORKING"
                        font.family: root.fontHeading
                        font.pixelSize: 11
                        font.bold: true
                        font.letterSpacing: 1.4
                        color: root.accentColor
                        Layout.fillWidth: true
                    }
                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 28
                        radius: 9
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                        border.width: 1
                        border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)
                        MatIcon {
                            anchors.centerIn: parent
                            icon: "refresh"
                            font.pixelSize: 16
                            color: root.net.scanning ? root.accentColor : root.fgColor
                        }
                        TapHandler {
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: backend.scanWifi()
                        }
                    }
                    TogglePill {
                        checked: !!root.net.wifiEnabled
                        onToggled: backend.setWifiEnabled(!root.net.wifiEnabled)
                    }
                }

                // Current connection summary banner
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 62
                    radius: 12
                    color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                    border.width: 1
                    border.color: root.net.connected
                        ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        MatIcon {
                            icon: root.net.wired ? "lan" : (root.net.connected ? "wifi" : "wifi_off")
                            font.pixelSize: 24
                            color: root.net.connected ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.45)
                        }
                        Column {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                width: parent.width
                                text: root.net.wired
                                    ? ("Ethernet" + (root.net.ssid ? (" + " + root.net.ssid) : ""))
                                    : (root.net.ssid || (root.net.wifiEnabled ? "Disconnected" : "Wi-Fi Off"))
                                font.family: root.fontHeading
                                font.pixelSize: 13
                                font.bold: true
                                color: root.fgColor
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: root.net.ipAddr
                                    ? (root.net.ipAddr + (root.net.iface ? (" · " + root.net.iface) : ""))
                                    : "No IP address"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                                elide: Text.ElideRight
                            }
                        }
                        Rectangle {
                            visible: !!root.net.ssid
                            Layout.preferredHeight: 30
                            Layout.preferredWidth: 74
                            radius: 9
                            color: Qt.rgba(0.95, 0.54, 0.66, 0.18)
                            border.width: 1
                            border.color: Qt.rgba(0.95, 0.54, 0.66, 0.55)
                            Text {
                                anchors.centerIn: parent
                                text: "Drop Wi-Fi"
                                font.family: root.fontHeading
                                font.pixelSize: 10
                                font.bold: true
                                color: root.dangerColor
                            }
                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.disconnectWifi()
                            }
                        }
                    }
                }

                // Wi-Fi networks list
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.net.wifiEnabled ? (root.net.networks || []) : []
                    delegate: Rectangle {
                        id: netRow
                        required property var modelData
                        width: ListView.view ? ListView.view.width : 0
                        height: 42
                        radius: 10
                        color: modelData.inUse
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.24)
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.05)
                        border.width: modelData.inUse ? 1.5 : 1
                        border.color: modelData.inUse
                            ? root.accentColor
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            MatIcon {
                                icon: (netRow.modelData.signal || 0) >= 75 ? "wifi" : ((netRow.modelData.signal || 0) >= 50 ? "network_wifi_3_bar" : ((netRow.modelData.signal || 0) >= 25 ? "network_wifi_2_bar" : "network_wifi_1_bar"))
                                font.pixelSize: 16
                                color: netRow.modelData.inUse ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                            }
                            Text {
                                Layout.fillWidth: true
                                text: netRow.modelData.ssid || ""
                                font.family: root.fontBody
                                font.pixelSize: 12
                                font.weight: netRow.modelData.inUse ? Font.DemiBold : Font.Normal
                                color: root.fgColor
                                elide: Text.ElideRight
                            }
                            MatIcon {
                                visible: !!netRow.modelData.secured
                                icon: "lock"
                                font.pixelSize: 13
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.55)
                            }
                            Text {
                                text: (netRow.modelData.signal || 0) + "%"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                            }
                        }
                        TapHandler {
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: if (!netRow.modelData.inUse) backend.connectWifi(netRow.modelData.ssid)
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: !root.net.wifiEnabled || (root.net.networks || []).length === 0
                        text: !root.net.wifiEnabled ? "Wi-Fi is turned off"
                            : (root.net.scanning ? "Scanning Wi-Fi…" : "Tap Refresh to scan networks")
                        font.family: root.fontBody
                        font.pixelSize: 12
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.55)
                    }
                }
            }
        }

        // RIGHT CARD: BLUETOOTH
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
            border.width: 1
            border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // Header + BT scan + power toggle
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: "BLUETOOTH"
                        font.family: root.fontHeading
                        font.pixelSize: 11
                        font.bold: true
                        font.letterSpacing: 1.4
                        color: root.accentColor
                        Layout.fillWidth: true
                    }
                    Rectangle {
                        visible: !!root.bt.powered
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: 74
                        radius: 9
                        color: root.bt.scanning
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.25)
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                        border.width: 1
                        border.color: root.bt.scanning
                            ? root.accentColor
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)
                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            MatIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "bluetooth_searching"
                                font.pixelSize: 14
                                color: root.bt.scanning ? root.accentColor : root.fgColor
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.bt.scanning ? "Scanning" : "Scan"
                                font.family: root.fontHeading
                                font.pixelSize: 11
                                font.bold: true
                                color: root.bt.scanning ? root.accentColor : root.fgColor
                            }
                        }
                        TapHandler {
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: backend.scanBluetooth()
                        }
                    }
                    TogglePill {
                        checked: !!root.bt.powered
                        onToggled: backend.setBluetoothPower(!root.bt.powered)
                    }
                }

                // Connected summary banner
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 62
                    radius: 12
                    color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                    border.width: 1
                    border.color: (root.bt.connectedCount || 0) > 0
                        ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45)
                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        MatIcon {
                            icon: !root.bt.powered ? "bluetooth_disabled" : ((root.bt.connectedCount || 0) > 0 ? "bluetooth_connected" : "bluetooth")
                            font.pixelSize: 24
                            color: (root.bt.connectedCount || 0) > 0 ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.55)
                        }
                        Column {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                width: parent.width
                                text: !root.bt.powered ? "Bluetooth Off"
                                    : ((root.bt.connectedCount || 0) > 0 ? root.bt.connectedName : "No device connected")
                                font.family: root.fontHeading
                                font.pixelSize: 13
                                font.bold: true
                                color: root.fgColor
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: !root.bt.powered ? "Toggle on to manage devices"
                                    : ((root.bt.connectedCount || 0) > 1
                                        ? ((root.bt.connectedCount) + " devices connected")
                                        : ((root.bt.devices || []).length + " known devices"))
                                font.family: root.fontBody
                                font.pixelSize: 11
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                // Bluetooth devices list
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.bt.powered ? (root.bt.devices || []) : []
                    delegate: Rectangle {
                        id: btRow
                        required property var modelData
                        width: ListView.view ? ListView.view.width : 0
                        height: 44
                        radius: 10
                        color: modelData.connected
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22)
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.05)
                        border.width: modelData.connected ? 1.5 : 1
                        border.color: modelData.connected
                            ? root.accentColor
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8

                            MatIcon {
                                icon: btRow.modelData.connected ? "bluetooth_connected" : "bluetooth"
                                font.pixelSize: 17
                                color: btRow.modelData.connected ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.55)
                            }
                            Text {
                                Layout.fillWidth: true
                                text: btRow.modelData.name || btRow.modelData.mac
                                font.family: root.fontBody
                                font.pixelSize: 12
                                font.weight: btRow.modelData.connected ? Font.DemiBold : Font.Normal
                                color: root.fgColor
                                elide: Text.ElideRight
                            }
                            Rectangle {
                                Layout.preferredWidth: 82
                                Layout.preferredHeight: 30
                                radius: 9
                                color: btRow.modelData.connected
                                    ? Qt.rgba(0.95, 0.54, 0.66, 0.20)
                                    : (!btRow.modelData.paired
                                        ? Qt.rgba(0.65, 0.89, 0.63, 0.20)
                                        : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.22))
                                border.width: 1
                                border.color: btRow.modelData.connected
                                    ? root.dangerColor
                                    : (!btRow.modelData.paired ? root.okColor : root.accentColor)

                                Text {
                                    anchors.centerIn: parent
                                    text: btRow.modelData.connected ? "Disconnect" : (!btRow.modelData.paired ? "Pair" : "Connect")
                                    font.family: root.fontHeading
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: btRow.modelData.connected
                                        ? root.dangerColor
                                        : (!btRow.modelData.paired ? root.okColor : root.accentColor)
                                }
                                TapHandler {
                                    acceptedDevices: PointerDevice.AllDevices
                                    onTapped: backend.bluetoothDeviceAction(
                                        btRow.modelData.mac,
                                        !btRow.modelData.paired,
                                        !btRow.modelData.connected
                                    )
                                }
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: !root.bt.powered || (root.bt.devices || []).length === 0
                        text: !root.bt.powered ? "Bluetooth is off"
                            : (root.bt.scanning ? "Searching for devices…" : "No devices found")
                        font.family: root.fontBody
                        font.pixelSize: 12
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.55)
                    }
                }
            }
        }
    }
}
