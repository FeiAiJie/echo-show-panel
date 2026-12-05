import QtQuick
import QtQuick.Layouts

Item {
    id: root
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    readonly property var perf: backend.perfData || ({})
    readonly property color dangerColor: "#f38ba8"
    readonly property color warnColor: "#f9e2af"
    readonly property color okColor: "#a6e3a1"

    function levelColor(pct) {
        if (pct >= 88) return root.dangerColor;
        if (pct >= 70) return root.warnColor;
        return root.accentColor;
    }

    function tempColor(c, high, crit) {
        if (c <= 0) return Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.45);
        if (c >= crit) return root.dangerColor;
        if (c >= high) return root.warnColor;
        return root.okColor;
    }

    function formatRate(bps) {
        const b = Number(bps) || 0;
        if (b >= 1024 * 1024) return (b / (1024 * 1024)).toFixed(1) + " MB/s";
        if (b >= 1024) return Math.round(b / 1024) + " KB/s";
        return Math.round(b) + " B/s";
    }

    component RingGauge: Item {
        id: gauge
        property real value: 0
        property string centerText: ""
        property string label: ""
        property string subLabel: ""
        property color ringColor: root.accentColor

        implicitWidth: 92
        implicitHeight: 112

        onValueChanged: canvas.requestPaint()
        onRingColorChanged: canvas.requestPaint()

        Canvas {
            id: canvas
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: 74
            height: 74
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const cx = width / 2;
                const cy = height / 2;
                const r = width / 2 - 6;
                const start = -Math.PI * 0.5;
                ctx.lineWidth = 6;
                ctx.lineCap = "round";

                ctx.beginPath();
                ctx.strokeStyle = Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14);
                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                ctx.stroke();

                const clamped = Math.max(0, Math.min(1, gauge.value));
                if (clamped > 0.005) {
                    ctx.beginPath();
                    ctx.strokeStyle = gauge.ringColor;
                    ctx.arc(cx, cy, r, start, start + Math.PI * 2 * clamped);
                    ctx.stroke();
                }
            }

            Text {
                anchors.centerIn: parent
                text: gauge.centerText
                font.family: "JetBrainsMono Nerd Font Mono"
                font.pixelSize: 15
                font.bold: true
                color: root.fgColor
            }
        }

        Column {
            anchors.top: canvas.bottom
            anchors.topMargin: 3
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 0

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: gauge.label
                font.family: root.fontHeading
                font.pixelSize: 11
                font.bold: true
                color: root.fgColor
            }
            Text {
                visible: gauge.subLabel !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                text: gauge.subLabel
                font.family: "JetBrainsMono Nerd Font Mono"
                font.pixelSize: 9
                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 10

        // LEFT COLUMN: Utilization, Thermals, Storage + Net I/O
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 54
            spacing: 10

            // Utilization card (CPU, RAM, dGPU, VRAM/iGPU + uptime/load)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 154
                radius: 16
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
                border.width: 1
                border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.34)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "UTILIZATION"
                            font.family: root.fontHeading
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.4
                            color: root.accentColor
                            Layout.fillWidth: true
                        }
                        Text {
                            text: (root.perf.uptimeStr ? ("up " + root.perf.uptimeStr) : "")
                                + (root.perf.loadAvg ? (" · load " + root.perf.loadAvg) : "")
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 10
                            color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.60)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 4

                        RingGauge {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            value: (root.perf.cpuPct || 0) / 100.0
                            centerText: (root.perf.cpuPct || 0) + "%"
                            label: "CPU"
                            subLabel: (root.perf.cpuGhz || 0) > 0 ? (root.perf.cpuGhz.toFixed(1) + " GHz") : ""
                            ringColor: root.levelColor(root.perf.cpuPct || 0)
                        }
                        RingGauge {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            value: (root.perf.ramPct || 0) / 100.0
                            centerText: (root.perf.ramPct || 0) + "%"
                            label: "RAM"
                            subLabel: (root.perf.ramTotalGb || 0) > 0
                                ? (root.perf.ramUsedGb + "/" + Math.round(root.perf.ramTotalGb) + "G")
                                : ""
                            ringColor: root.levelColor(root.perf.ramPct || 0)
                        }
                        RingGauge {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            value: (root.perf.gpu0Pct || 0) / 100.0
                            centerText: (root.perf.gpu0Pct || 0) + "%"
                            label: "dGPU"
                            subLabel: (root.perf.gpu0PowerW || 0) > 0
                                ? (root.perf.gpu0PowerW + "W")
                                : ((root.perf.gpu0Temp || 0) > 0 ? (root.perf.gpu0Temp + "°C") : "")
                            ringColor: root.levelColor(root.perf.gpu0Pct || 0)
                        }
                        RingGauge {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            value: root.perf.hasVram
                                ? ((root.perf.vramPct || 0) / 100.0)
                                : ((root.perf.gpu1Pct || 0) / 100.0)
                            centerText: root.perf.hasVram
                                ? ((root.perf.vramPct || 0) + "%")
                                : ((root.perf.gpu1Pct || 0) + "%")
                            label: root.perf.hasVram ? "VRAM" : "iGPU"
                            subLabel: root.perf.hasVram
                                ? (root.perf.vramUsedGb + "/" + Math.round(root.perf.vramTotalGb) + "G")
                                : ((root.perf.gpu1Temp || 0) > 0 ? (root.perf.gpu1Temp + "°C") : "")
                            ringColor: root.levelColor(root.perf.hasVram ? (root.perf.vramPct || 0) : (root.perf.gpu1Pct || 0))
                        }
                    }
                }
            }

            // Thermals card (compact 3x2 grid)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 122
                radius: 16
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
                border.width: 1
                border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    Text {
                        text: "THERMALS"
                        font.family: root.fontHeading
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 1.4
                        color: root.accentColor
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 3
                        rowSpacing: 6
                        columnSpacing: 6

                        Repeater {
                            model: [
                                { label: "CPU", val: root.perf.cpuTemp || 0, hi: 75, crit: 88 },
                                { label: "dGPU Edge", val: root.perf.gpu0Temp || 0, hi: 70, crit: 82 },
                                { label: "dGPU Hot", val: root.perf.gpu0HotspotTemp || 0, hi: 88, crit: 102 },
                                { label: "iGPU", val: root.perf.gpu1Temp || 0, hi: 75, crit: 88 },
                                { label: "NVMe 0", val: root.perf.nvme0Temp || 0, hi: 60, crit: 72 },
                                { label: "NVMe 1", val: root.perf.nvme1Temp || 0, hi: 60, crit: 72 }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 9
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                                border.width: 1
                                border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 4
                                    Text {
                                        text: modelData.label
                                        font.family: root.fontBody
                                        font.pixelSize: 10
                                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.68)
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: modelData.val > 0 ? (modelData.val + "°") : "--"
                                        font.family: "JetBrainsMono Nerd Font Mono"
                                        font.pixelSize: 14
                                        font.bold: true
                                        color: root.tempColor(modelData.val, modelData.hi, modelData.crit)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Bottom card: Storage + Network I/O side by side
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 16
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
                border.width: 1
                border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10

                    // Storage column
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 6
                        spacing: 6

                        Text {
                            text: "STORAGE"
                            font.family: root.fontHeading
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.4
                            color: root.accentColor
                        }

                        // Root drive
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "Root (/)"
                                    font.family: root.fontHeading
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: root.fgColor
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: (root.perf.rootUsedGb || 0) + "/" + (root.perf.rootTotalGb || 0) + "G · " + (root.perf.rootPct || 0) + "%"
                                    font.family: "JetBrainsMono Nerd Font Mono"
                                    font.pixelSize: 10
                                    color: root.levelColor(root.perf.rootPct || 0)
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                height: 7
                                radius: 3.5
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)
                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, (root.perf.rootPct || 0) / 100.0))
                                    height: parent.height
                                    radius: 3.5
                                    color: root.levelColor(root.perf.rootPct || 0)
                                }
                            }
                        }

                        // Secondary drive
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: !!root.perf.hasStor
                            spacing: 2
                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "Storage"
                                    font.family: root.fontHeading
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: root.fgColor
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: (root.perf.storUsedGb || 0) + "/" + (root.perf.storTotalGb || 0) + "G · " + (root.perf.storPct || 0) + "%"
                                    font.family: "JetBrainsMono Nerd Font Mono"
                                    font.pixelSize: 10
                                    color: root.levelColor(root.perf.storPct || 0)
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                height: 7
                                radius: 3.5
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)
                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, (root.perf.storPct || 0) / 100.0))
                                    height: parent.height
                                    radius: 3.5
                                    color: root.levelColor(root.perf.storPct || 0)
                                }
                            }
                        }
                    }

                    // Divider
                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        Layout.topMargin: 4
                        Layout.bottomMargin: 4
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)
                    }

                    // Live Network I/O & iGPU column
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 4
                        spacing: 6

                        Text {
                            text: "NET I/O"
                            font.family: root.fontHeading
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.4
                            color: root.accentColor
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5
                            Text {
                                text: "󰇚"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 13
                                color: root.okColor
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.formatRate(root.perf.netRxBps)
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                font.bold: true
                                color: root.fgColor
                                elide: Text.ElideRight
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5
                            Text {
                                text: "󰕒"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 13
                                color: root.accentColor
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.formatRate(root.perf.netTxBps)
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                font.bold: true
                                color: root.fgColor
                                elide: Text.ElideRight
                            }
                        }

                        RowLayout {
                            visible: !!root.perf.hasVram
                            Layout.fillWidth: true
                            spacing: 5
                            Text {
                                text: "iGPU"
                                font.family: root.fontBody
                                font.pixelSize: 10
                                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.62)
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (root.perf.gpu1Pct || 0) + "%"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                font.bold: true
                                color: root.levelColor(root.perf.gpu1Pct || 0)
                            }
                        }
                    }
                }
            }
        }

        // RIGHT COLUMN: Full-height scrollable Processes & Resource Usage table
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 46
            radius: 16
            color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
            border.width: 1
            border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.28)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                // Header + Sort pills (CPU | MEM | GPU)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    Text {
                        text: "PROCESSES"
                        font.family: root.fontHeading
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 1.4
                        color: root.accentColor
                        Layout.fillWidth: true
                    }

                    Repeater {
                        model: [
                            { id: "cpu", label: "CPU" },
                            { id: "mem", label: "RAM" },
                            { id: "gpu", label: "GPU" }
                        ]
                        delegate: Rectangle {
                            id: sortChip
                            required property var modelData
                            readonly property bool active: (root.perf.procSort || "cpu") === modelData.id
                            Layout.preferredWidth: 42
                            Layout.preferredHeight: 24
                            radius: 7
                            color: active
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.30)
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                            border.width: active ? 1.2 : 1
                            border.color: active
                                ? root.accentColor
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)
                            Text {
                                anchors.centerIn: parent
                                text: sortChip.modelData.label
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 10
                                font.bold: sortChip.active
                                color: sortChip.active ? root.fgColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                            }
                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.setProcSort(sortChip.modelData.id)
                            }
                        }
                    }
                }

                // Column headers
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    spacing: 6
                    Text {
                        text: "NAME"
                        Layout.fillWidth: true
                        font.family: "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: 9
                        font.bold: true
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.50)
                    }
                    Text {
                        text: "CPU"
                        Layout.preferredWidth: 44
                        horizontalAlignment: Text.AlignRight
                        font.family: "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: 9
                        font.bold: true
                        color: (root.perf.procSort || "cpu") === "cpu"
                            ? root.accentColor
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.50)
                    }
                    Text {
                        text: "RAM"
                        Layout.preferredWidth: 46
                        horizontalAlignment: Text.AlignRight
                        font.family: "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: 9
                        font.bold: true
                        color: (root.perf.procSort || "cpu") === "mem"
                            ? root.accentColor
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.50)
                    }
                    Text {
                        text: "GPU"
                        Layout.preferredWidth: 34
                        horizontalAlignment: Text.AlignRight
                        font.family: "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: 9
                        font.bold: true
                        color: (root.perf.procSort || "cpu") === "gpu"
                            ? root.accentColor
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.50)
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.10)
                }

                // Scrollable process rows
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.perf.topProcs || []

                    delegate: Rectangle {
                        id: pRow
                        required property int index
                        required property var modelData
                        width: ListView.view ? ListView.view.width : 0
                        height: 27
                        radius: 6
                        color: (index % 2 === 0)
                            ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.045)
                            : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: pRow.modelData.name || ""
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                color: root.fgColor
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.preferredWidth: 44
                                horizontalAlignment: Text.AlignRight
                                text: (pRow.modelData.cpu || 0).toFixed(1) + "%"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                font.bold: (pRow.modelData.cpu || 0) >= 25
                                color: root.levelColor(pRow.modelData.cpu || 0)
                            }
                            Text {
                                Layout.preferredWidth: 46
                                horizontalAlignment: Text.AlignRight
                                text: pRow.modelData.memStr || "0M"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                color: (pRow.modelData.memMb || 0) >= 2048
                                    ? root.warnColor
                                    : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.82)
                            }
                            Text {
                                Layout.preferredWidth: 34
                                horizontalAlignment: Text.AlignRight
                                text: (pRow.modelData.gpu || 0) > 0 ? (pRow.modelData.gpu + "%") : "-"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                font.bold: (pRow.modelData.gpu || 0) > 0
                                color: (pRow.modelData.gpu || 0) > 0
                                    ? root.levelColor(pRow.modelData.gpu)
                                    : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.35)
                            }
                        }
                    }
                }
            }
        }
    }
}
