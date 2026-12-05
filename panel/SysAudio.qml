import QtQuick
import QtQuick.Layouts

Item {
    id: root
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    readonly property var audio: backend.audioData || ({})
    readonly property color dangerColor: "#f38ba8"

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // Top 2-column Output & Input cards
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // OUTPUT card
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

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "OUTPUT"
                            font.family: root.fontHeading
                            font.pixelSize: 11
                            font.bold: true
                            font.letterSpacing: 1.4
                            color: root.accentColor
                            Layout.fillWidth: true
                        }
                        Text {
                            text: (root.audio.sinkVolume || 0) + "%"
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 13
                            font.bold: true
                            color: root.audio.sinkMuted ? root.dangerColor : root.accentColor
                        }
                    }

                    // Mute + fat touch slider
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 40
                            radius: 12
                            color: root.audio.sinkMuted
                                ? Qt.rgba(0.95, 0.54, 0.66, 0.24)
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                            border.width: 1
                            border.color: root.audio.sinkMuted
                                ? root.dangerColor
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.16)
                            scale: outMuteTap.pressed ? 0.92 : 1.0
                            Behavior on scale { NumberAnimation { duration: 80 } }

                            MatIcon {
                                anchors.centerIn: parent
                                icon: root.audio.sinkMuted ? "volume_off" : ((root.audio.sinkVolume || 0) === 0 ? "volume_mute" : ((root.audio.sinkVolume || 0) < 45 ? "volume_down" : "volume_up"))
                                font.pixelSize: 21
                                color: root.audio.sinkMuted ? root.dangerColor : root.fgColor
                            }
                            TapHandler {
                                id: outMuteTap
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.toggleOutputMute()
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40

                            Rectangle {
                                id: outTrack
                                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                height: 12
                                radius: 6
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, (root.audio.sinkVolume || 0) / 100.0))
                                    height: parent.height
                                    radius: 6
                                    color: root.audio.sinkMuted ? root.dangerColor : root.accentColor
                                    Behavior on width { NumberAnimation { duration: 50 } }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                preventStealing: true
                                function applyX(mx) {
                                    if (outTrack.width <= 0) return;
                                    backend.setOutputVolume(Math.round((mx / outTrack.width) * 100));
                                }
                                onPressed: (m) => applyX(m.x)
                                onPositionChanged: (m) => { if (pressed) applyX(m.x); }
                            }
                        }
                    }

                    // Output devices list
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.audio.sinks || []
                        delegate: Rectangle {
                            id: sinkRow
                            required property var modelData
                            readonly property bool isCurrent: modelData.name === (root.audio.sinkName || "")
                            width: ListView.view ? ListView.view.width : 0
                            height: 42
                            radius: 10
                            color: isCurrent
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.26)
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.05)
                            border.width: isCurrent ? 1.5 : 1
                            border.color: isCurrent
                                ? root.accentColor
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8
                                MatIcon {
                                    icon: sinkRow.modelData.icon || "speaker"
                                    font.pixelSize: 17
                                    color: sinkRow.isCurrent ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: sinkRow.modelData.label || sinkRow.modelData.name
                                    font.family: root.fontBody
                                    font.pixelSize: 12
                                    font.weight: sinkRow.isCurrent ? Font.DemiBold : Font.Normal
                                    color: root.fgColor
                                    elide: Text.ElideRight
                                }
                                MatIcon {
                                    visible: sinkRow.isCurrent
                                    icon: "check"
                                    font.pixelSize: 17
                                    color: root.accentColor
                                }
                            }
                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: if (!sinkRow.isCurrent) backend.selectOutputSink(sinkRow.modelData.name)
                            }
                        }
                    }
                }
            }

            // INPUT / MIC card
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

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "MICROPHONE"
                            font.family: root.fontHeading
                            font.pixelSize: 11
                            font.bold: true
                            font.letterSpacing: 1.4
                            color: root.accentColor
                            Layout.fillWidth: true
                        }
                        Text {
                            text: (root.audio.sourceVolume || 0) + "%"
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 13
                            font.bold: true
                            color: root.audio.sourceMuted ? root.dangerColor : root.accentColor
                        }
                    }

                    // Mic mute + slider
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 40
                            radius: 12
                            color: root.audio.sourceMuted
                                ? Qt.rgba(0.95, 0.54, 0.66, 0.24)
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                            border.width: 1
                            border.color: root.audio.sourceMuted
                                ? root.dangerColor
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.16)
                            scale: inMuteTap.pressed ? 0.92 : 1.0
                            Behavior on scale { NumberAnimation { duration: 80 } }

                            MatIcon {
                                anchors.centerIn: parent
                                icon: root.audio.sourceMuted ? "mic_off" : "mic"
                                font.pixelSize: 21
                                color: root.audio.sourceMuted ? root.dangerColor : root.fgColor
                            }
                            TapHandler {
                                id: inMuteTap
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.toggleInputMute()
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40

                            Rectangle {
                                id: inTrack
                                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                height: 12
                                radius: 6
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, (root.audio.sourceVolume || 0) / 100.0))
                                    height: parent.height
                                    radius: 6
                                    color: root.audio.sourceMuted ? root.dangerColor : root.accentColor
                                    Behavior on width { NumberAnimation { duration: 50 } }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                preventStealing: true
                                function applyX(mx) {
                                    if (inTrack.width <= 0) return;
                                    backend.setInputVolume(Math.round((mx / inTrack.width) * 100));
                                }
                                onPressed: (m) => applyX(m.x)
                                onPositionChanged: (m) => { if (pressed) applyX(m.x); }
                            }
                        }
                    }

                    // Input devices list
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.audio.sources || []
                        delegate: Rectangle {
                            id: srcRow
                            required property var modelData
                            readonly property bool isCurrent: modelData.name === (root.audio.sourceName || "")
                            width: ListView.view ? ListView.view.width : 0
                            height: 42
                            radius: 10
                            color: isCurrent
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.26)
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.05)
                            border.width: isCurrent ? 1.5 : 1
                            border.color: isCurrent
                                ? root.accentColor
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8
                                MatIcon {
                                    icon: srcRow.modelData.icon || "mic"
                                    font.pixelSize: 17
                                    color: srcRow.isCurrent ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: srcRow.modelData.label || srcRow.modelData.name
                                    font.family: root.fontBody
                                    font.pixelSize: 12
                                    font.weight: srcRow.isCurrent ? Font.DemiBold : Font.Normal
                                    color: root.fgColor
                                    elide: Text.ElideRight
                                }
                                MatIcon {
                                    visible: srcRow.isCurrent
                                    icon: "check"
                                    font.pixelSize: 17
                                    color: root.accentColor
                                }
                            }
                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: if (!srcRow.isCurrent) backend.selectInputSource(srcRow.modelData.name)
                            }
                        }
                    }
                }
            }
        }

        // Bottom EasyEffects Preset strip (shown when presets exist)
        Rectangle {
            visible: (root.audio.eqPresets || []).length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 62
            radius: 14
            color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
            border.width: 1
            border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Text {
                    text: "EQ"
                    font.family: root.fontHeading
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.4
                    color: root.accentColor
                }

                Rectangle {
                    Layout.preferredHeight: 38
                    Layout.preferredWidth: 84
                    radius: 10
                    color: root.audio.eqBypassed
                        ? Qt.rgba(0.95, 0.54, 0.66, 0.24)
                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                    border.width: 1
                    border.color: root.audio.eqBypassed
                        ? root.dangerColor
                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.16)
                    Text {
                        anchors.centerIn: parent
                        text: root.audio.eqBypassed ? "Bypassed" : "Active"
                        font.family: root.fontHeading
                        font.pixelSize: 11
                        font.bold: true
                        color: root.audio.eqBypassed ? root.dangerColor : root.fgColor
                    }
                    TapHandler {
                        acceptedDevices: PointerDevice.AllDevices
                        onTapped: backend.setEqBypass(!root.audio.eqBypassed)
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    orientation: ListView.Horizontal
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.audio.eqPresets || []
                    delegate: Rectangle {
                        id: eqChip
                        required property var modelData
                        readonly property bool selected: !root.audio.eqBypassed && (modelData.name === (root.audio.eqActivePreset || ""))
                        height: 38
                        width: eqLabel.implicitWidth + 24
                        radius: 10
                        color: selected
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.30)
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                        border.width: selected ? 1.5 : 1
                        border.color: selected ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)
                        Text {
                            id: eqLabel
                            anchors.centerIn: parent
                            text: eqChip.modelData.name
                            font.family: root.fontHeading
                            font.pixelSize: 12
                            font.weight: eqChip.selected ? Font.DemiBold : Font.Normal
                            color: root.fgColor
                        }
                        TapHandler {
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: backend.loadEqPreset(eqChip.modelData.name)
                        }
                    }
                }
            }
        }
    }
}
