import QtQuick
import QtQuick.Layouts

Item {
    id: root
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    property date now: new Date()
    readonly property var loc: backend.timeLocationData || ({})
    readonly property bool is24h: backend.use24Hour

    readonly property var quickLocations: [
        { name: "Washington, DC", lat: "38.9072", lon: "-77.0369" },
        { name: "New York, NY", lat: "40.7128", lon: "-74.0060" },
        { name: "Chicago, IL", lat: "41.8781", lon: "-87.6298" },
        { name: "Los Angeles, CA", lat: "34.0522", lon: "-118.2437" },
        { name: "London, UK", lat: "51.5074", lon: "-0.1278" },
        { name: "Tokyo, Japan", lat: "35.6762", lon: "139.6503" }
    ]

    function formattedDigits(d) {
        let h = d.getHours();
        if (!root.is24h) {
            h = h % 12;
            if (h === 0) h = 12;
        }
        return String(h).padStart(2, "0") + ":" +
               String(d.getMinutes()).padStart(2, "0") + ":" +
               String(d.getSeconds()).padStart(2, "0");
    }

    Timer {
        interval: 1000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // Top Card: Live HH:MM:ss Clock + 12h/24h Synced Toggle
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 158
            radius: 16
            color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
            border.width: 1
            border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.36)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Column {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "TIME FORMAT (SYNCED WITH DESKTOP)"
                            font.family: root.fontHeading
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.4
                            color: root.accentColor
                        }

                        Row {
                            spacing: 8
                            Text {
                                text: root.formattedDigits(root.now)
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 38
                                font.bold: true
                                color: root.fgColor
                            }
                            Text {
                                visible: !root.is24h
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 6
                                text: root.now.getHours() >= 12 ? "PM" : "AM"
                                font.family: root.fontHeading
                                font.pixelSize: 16
                                font.bold: true
                                color: root.accentColor
                            }
                        }

                        Text {
                            text: Qt.formatDateTime(root.now, "dddd · MMMM d")
                                + (root.loc.timezone ? ("  ·  " + root.loc.timezone) : "")
                            font.family: root.fontBody
                            font.pixelSize: 12
                            color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.68)
                        }
                    }
                }

                // Sliding 12-Hour | 24-Hour touch segmented switch
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 12
                    color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                    border.width: 1
                    border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                    Rectangle {
                        y: 3
                        height: parent.height - 6
                        width: (parent.width - 6) / 2
                        x: 3 + (root.is24h ? width : 0)
                        radius: 10
                        color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.34)
                        border.width: 1.5
                        border.color: root.accentColor
                        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }

                    Row {
                        anchors.fill: parent
                        anchors.margins: 3

                        Item {
                            width: parent.width / 2; height: parent.height
                            Text {
                                anchors.centerIn: parent
                                text: "12-Hour  (HH:MM:ss AM/PM)"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 13
                                font.bold: !root.is24h
                                color: !root.is24h ? root.fgColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.68)
                            }
                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.setUse24Hour(false)
                            }
                        }

                        Item {
                            width: parent.width / 2; height: parent.height
                            Text {
                                anchors.centerIn: parent
                                text: "24-Hour  (HH:MM:ss)"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 13
                                font.bold: root.is24h
                                color: root.is24h ? root.fgColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.68)
                            }
                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.setUse24Hour(true)
                            }
                        }
                    }
                }
            }
        }

        // Bottom Card: Weather & Vibe Location
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
            border.width: 1
            border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: "WEATHER & LOCATION"
                            font.family: root.fontHeading
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.4
                            color: root.accentColor
                        }
                        Text {
                            text: root.loc.locationName
                                || ((root.loc.lat && root.loc.lon) ? (root.loc.lat + ", " + root.loc.lon) : "Not set")
                            font.family: root.fontHeading
                            font.pixelSize: 16
                            font.bold: true
                            color: root.fgColor
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: !!root.loc.lat && !!root.loc.lon
                            text: "LAT " + root.loc.lat + "  ·  LON " + root.loc.lon
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 11
                            color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.62)
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 40
                        Layout.preferredWidth: 132
                        radius: 11
                        color: autoTap.pressed
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.32)
                            : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.18)
                        border.width: 1
                        border.color: root.accentColor
                        scale: autoTap.pressed ? 0.95 : 1.0
                        Behavior on scale { NumberAnimation { duration: 80 } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 5
                            MatIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "my_location"
                                font.pixelSize: 15
                                color: root.accentColor
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.loc.detecting ? "Detecting…" : "Auto-Detect"
                                font.family: root.fontHeading
                                font.pixelSize: 12
                                font.bold: true
                                color: root.fgColor
                            }
                        }
                        TapHandler {
                            id: autoTap
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: if (!root.loc.detecting) backend.autoDetectLocation()
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 40
                        Layout.preferredWidth: 44
                        radius: 11
                        color: refTap.pressed
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.30)
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                        border.width: 1
                        border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.16)
                        MatIcon {
                            anchors.centerIn: parent
                            icon: "refresh"
                            font.pixelSize: 19
                            color: root.loc.refreshing ? root.accentColor : root.fgColor
                        }
                        TapHandler {
                            id: refTap
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: backend.refreshWeather()
                        }
                    }
                }

                // Quick-pick location presets grid
                GridLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: 3
                    rowSpacing: 8
                    columnSpacing: 8

                    Repeater {
                        model: root.quickLocations
                        delegate: Rectangle {
                            id: presetTile
                            required property var modelData
                            readonly property bool selected: (root.loc.lat === modelData.lat && root.loc.lon === modelData.lon)
                                || (root.loc.locationName === modelData.name)

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 11
                            color: selected
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.28)
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                            border.width: selected ? 1.5 : 1
                            border.color: selected
                                ? root.accentColor
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)
                            scale: pTap.pressed ? 0.95 : 1.0
                            Behavior on scale { NumberAnimation { duration: 80 } }

                            Column {
                                anchors.centerIn: parent
                                width: parent.width - 14
                                spacing: 2
                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: presetTile.modelData.name
                                    font.family: root.fontHeading
                                    font.pixelSize: 12
                                    font.weight: presetTile.selected ? Font.DemiBold : Font.Medium
                                    color: root.fgColor
                                }
                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: presetTile.modelData.lat + ", " + presetTile.modelData.lon
                                    font.family: "JetBrainsMono Nerd Font Mono"
                                    font.pixelSize: 10
                                    color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.58)
                                }
                            }
                            TapHandler {
                                id: pTap
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.setLocation(presetTile.modelData.name, presetTile.modelData.lat, presetTile.modelData.lon)
                            }
                        }
                    }
                }
            }
        }
    }
}
