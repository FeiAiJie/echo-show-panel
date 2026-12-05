import QtQuick
import QtQuick.Layouts

Item {
    id: root
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    property string selectedDisplay: "all"

    readonly property bool autoVibeActive: !backend.matugenActive && backend.vibeAutoMode
    readonly property string matugenSchemeLabel: (backend.matugenScheme || "scheme-tonal-spot").replace(/^scheme-/, "").replace(/-/g, " ")

    readonly property var weatherOptions: [
        { id: "clear", label: "Clear", icon: "sunny" },
        { id: "overcast", label: "Overcast", icon: "cloud" },
        { id: "fog", label: "Fog", icon: "foggy" },
        { id: "rain", label: "Rain", icon: "rainy" },
        { id: "snow", label: "Snow", icon: "weather_snowy" },
        { id: "storm", label: "Storm", icon: "thunderstorm" }
    ]

    readonly property var timeOptions: [
        { id: "dawn", label: "Dawn", icon: "wb_twilight" },
        { id: "morning", label: "Morning", icon: "wb_sunny" },
        { id: "afternoon", label: "Afternoon", icon: "light_mode" },
        { id: "evening", label: "Evening", icon: "wb_twilight" },
        { id: "dusk", label: "Dusk", icon: "nights_stay" },
        { id: "night", label: "Night", icon: "dark_mode" }
    ]

    readonly property var materialSchemes: [
        { id: "scheme-tonal-spot", label: "Tonal Spot" },
        { id: "scheme-expressive", label: "Expressive" },
        { id: "scheme-fidelity",   label: "Fidelity" },
        { id: "scheme-vibrant",    label: "Vibrant" },
        { id: "scheme-content",    label: "Content" }
    ]

    readonly property var displayTabs: {
        const list = [{ id: "all", label: "All Displays" }];
        const mons = backend.desktopMonitors || [];
        for (let i = 0; i < mons.length; i++) {
            list.push({ id: mons[i], label: mons[i] });
        }
        return list;
    }

    readonly property string activeDisplayWallpaper: {
        const wmap = backend.matugenWallpapers || ({});
        if (root.selectedDisplay !== "all" && wmap[root.selectedDisplay]) {
            return String(wmap[root.selectedDisplay]);
        }
        return String(backend.matugenWallpaper || "");
    }

    readonly property string activeWeather: {
        const cur = (backend.currentVibe || "clear-night").split("-");
        const w = cur[0] || "clear";
        return (w === "cloudy") ? "overcast" : w;
    }

    readonly property string activeTime: {
        const cur = (backend.currentVibe || "clear-night").split("-");
        return cur.length > 1 ? cur[1] : "night";
    }

    onVisibleChanged: {
        if (visible && backend.matugenActive) {
            backend.refreshMaterialWallpapers();
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.72)
        border.width: 1
        border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.34)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            // Header bar: THEME title + Material / Auto Vibe / contextual action
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Column {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: "THEME"
                        font.family: root.fontHeading
                        font.pixelSize: 11
                        font.bold: true
                        font.letterSpacing: 1.4
                        color: root.accentColor
                    }
                    Row {
                        spacing: 8
                        Text {
                            text: backend.matugenActive
                                ? ("Material · " + root.matugenSchemeLabel)
                                : (backend.currentVibe || "unknown")
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 15
                            font.bold: true
                            color: root.fgColor
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            height: 20
                            width: modeTxt.implicitWidth + 14
                            radius: 10
                            color: backend.matugenActive
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.26)
                                : (root.autoVibeActive ? Qt.rgba(0.65, 0.89, 0.63, 0.22) : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.24))
                            border.width: 1
                            border.color: backend.matugenActive
                                ? root.accentColor
                                : (root.autoVibeActive ? "#a6e3a1" : root.accentColor)
                            Text {
                                id: modeTxt
                                anchors.centerIn: parent
                                text: backend.matugenActive ? "MATERIAL" : (root.autoVibeActive ? "AUTO" : "MANUAL")
                                font.family: root.fontHeading
                                font.pixelSize: 9
                                font.bold: true
                                color: backend.matugenActive ? root.accentColor : (root.autoVibeActive ? "#a6e3a1" : root.accentColor)
                            }
                        }
                    }
                }

                // Material (Matugen) mode toggle
                Rectangle {
                    Layout.preferredHeight: 38
                    Layout.preferredWidth: 116
                    radius: 11
                    color: backend.matugenActive
                        ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.28)
                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                    border.width: 1.5
                    border.color: backend.matugenActive
                        ? root.accentColor
                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.16)
                    scale: matTap.pressed ? 0.94 : 1.0
                    Behavior on scale { NumberAnimation { duration: 80 } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MatIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "palette"
                            font.pixelSize: 16
                            color: backend.matugenActive ? root.accentColor : root.fgColor
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Material"
                            font.family: root.fontHeading
                            font.pixelSize: 12
                            font.bold: true
                            color: backend.matugenActive ? root.accentColor : root.fgColor
                        }
                    }
                    TapHandler {
                        id: matTap
                        acceptedDevices: PointerDevice.AllDevices
                        onTapped: backend.setMatugenEnabled(!backend.matugenActive)
                    }
                }

                // Auto Vibe button (deselects automatically when Material is active)
                Rectangle {
                    Layout.preferredHeight: 38
                    Layout.preferredWidth: 112
                    radius: 11
                    color: root.autoVibeActive
                        ? Qt.rgba(0.65, 0.89, 0.63, 0.22)
                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                    border.width: 1.5
                    border.color: root.autoVibeActive
                        ? "#a6e3a1"
                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.16)
                    scale: autoTap.pressed ? 0.94 : 1.0
                    Behavior on scale { NumberAnimation { duration: 80 } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MatIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "auto_awesome"
                            font.pixelSize: 15
                            color: root.autoVibeActive ? "#a6e3a1" : root.fgColor
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Auto Vibe"
                            font.family: root.fontHeading
                            font.pixelSize: 12
                            font.bold: true
                            color: root.autoVibeActive ? "#a6e3a1" : root.fgColor
                        }
                    }
                    TapHandler {
                        id: autoTap
                        acceptedDevices: PointerDevice.AllDevices
                        onTapped: backend.setVibeAuto()
                    }
                }

                // Shuffle Desktop Wallpapers (Vibe mode only)
                Rectangle {
                    visible: !backend.matugenActive
                    Layout.preferredHeight: 38
                    Layout.preferredWidth: 116
                    radius: 11
                    color: shufTap.pressed
                        ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.30)
                        : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                    border.width: 1
                    border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.16)
                    scale: shufTap.pressed ? 0.94 : 1.0
                    Behavior on scale { NumberAnimation { duration: 80 } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MatIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "shuffle"
                            font.pixelSize: 16
                            color: root.accentColor
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Shuffle"
                            font.family: root.fontHeading
                            font.pixelSize: 12
                            font.bold: true
                            color: root.fgColor
                        }
                    }
                    TapHandler {
                        id: shufTap
                        acceptedDevices: PointerDevice.AllDevices
                        onTapped: backend.shuffleDesktopWallpapers()
                    }
                }

                // Dark / Light tone toggle (Material mode only)
                Rectangle {
                    visible: backend.matugenActive
                    Layout.preferredHeight: 38
                    Layout.preferredWidth: 96
                    radius: 11
                    color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                    border.width: 1
                    border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.16)
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MatIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: backend.matugenMode === "light" ? "light_mode" : "dark_mode"
                            font.pixelSize: 16
                            color: root.accentColor
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: backend.matugenMode === "light" ? "Light" : "Dark"
                            font.family: root.fontHeading
                            font.pixelSize: 12
                            font.bold: true
                            color: root.accentColor
                        }
                    }
                    TapHandler {
                        acceptedDevices: PointerDevice.AllDevices
                        onTapped: backend.setMatugenMode(backend.matugenMode === "light" ? "dark" : "light")
                    }
                }
            }

            // ── MATERIAL MODE VIEW: Scheme + Per-Display Wallpaper Picker ──
            ColumnLayout {
                visible: backend.matugenActive
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                // Palette Scheme selector row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: root.materialSchemes
                        delegate: Rectangle {
                            id: scBtn
                            required property var modelData
                            readonly property bool sel: backend.matugenScheme === modelData.id
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: 9
                            color: sel
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.28)
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                            border.width: sel ? 1.5 : 1
                            border.color: sel ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)
                            Text {
                                anchors.centerIn: parent
                                text: scBtn.modelData.label
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                font.bold: scBtn.sel
                                color: scBtn.sel ? root.accentColor : root.fgColor
                            }
                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.setMatugenScheme(scBtn.modelData.id)
                            }
                        }
                    }
                }

                // Target Display selector row (All Displays | Monitor 1 | Monitor 2 | ...)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: "DISPLAY:"
                        font.family: root.fontHeading
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 1.2
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                    }
                    Repeater {
                        model: root.displayTabs
                        delegate: Rectangle {
                            id: dTab
                            required property var modelData
                            readonly property bool sel: root.selectedDisplay === modelData.id
                            Layout.preferredHeight: 28
                            implicitWidth: dTxt.implicitWidth + 20
                            radius: 9
                            color: sel
                                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.26)
                                : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                            border.width: sel ? 1.5 : 1
                            border.color: sel ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)
                            Text {
                                id: dTxt
                                anchors.centerIn: parent
                                text: dTab.modelData.label
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                font.bold: dTab.sel
                                color: dTab.sel ? root.accentColor : root.fgColor
                            }
                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: root.selectedDisplay = dTab.modelData.id
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredHeight: 28; Layout.preferredWidth: 30; radius: 8
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
                        MatIcon { anchors.centerIn: parent; icon: "refresh"; font.pixelSize: 16; color: root.fgColor }
                        TapHandler { acceptedDevices: PointerDevice.AllDevices; onTapped: backend.refreshMaterialWallpapers() }
                    }
                }

                // Scrollable Wallpaper Thumbnail Grid for the selected display
                GridView {
                    id: wpGrid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    cellWidth: Math.floor(width / 4)
                    cellHeight: 84
                    boundsBehavior: Flickable.StopAtBounds
                    model: backend.desktopWallpaperPool || []

                    delegate: Item {
                        id: wpCell
                        required property var modelData
                        readonly property bool isCurrent: root.activeDisplayWallpaper === modelData.path
                        width: wpGrid.cellWidth
                        height: wpGrid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: 10
                            clip: true
                            color: Qt.rgba(0, 0, 0, 0.35)
                            border.width: wpCell.isCurrent ? 2.5 : 1
                            border.color: wpCell.isCurrent ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                            Image {
                                anchors.fill: parent
                                visible: !wpCell.modelData.isVideo && wpCell.modelData.thumbUrl !== ""
                                source: wpCell.modelData.thumbUrl || ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                sourceSize.width: 220
                                sourceSize.height: 120
                            }

                            // Video tile indicator
                            Column {
                                visible: !!wpCell.modelData.isVideo
                                anchors.centerIn: parent
                                spacing: 2
                                MatIcon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    icon: "movie"
                                    font.pixelSize: 22
                                    color: root.accentColor
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "MP4"
                                    font.family: "JetBrainsMono Nerd Font Mono"
                                    font.pixelSize: 9
                                    font.bold: true
                                    color: root.fgColor
                                }
                            }

                            // Bottom name bar
                            Rectangle {
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                height: 22
                                color: Qt.rgba(0, 0, 0, 0.62)
                                Text {
                                    anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                    text: (wpCell.modelData.isGif ? "GIF · " : "") + (wpCell.modelData.name || "")
                                    font.family: root.fontBody
                                    font.pixelSize: 10
                                    color: "#F5F3F7"
                                }
                            }

                            // Selected checkmark badge
                            Rectangle {
                                visible: wpCell.isCurrent
                                anchors { top: parent.top; right: parent.right; margins: 5 }
                                width: 20; height: 20; radius: 10
                                color: root.accentColor
                                Text {
                                    anchors.centerIn: parent
                                    text: "✓"
                                    font.pixelSize: 12
                                    font.bold: true
                                    color: root.bgColor
                                }
                            }

                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onTapped: backend.setMatugenDisplayWallpaper(root.selectedDisplay, wpCell.modelData.path)
                            }
                        }
                    }
                }
            }

            // ── VIBE MODE VIEW: Weather + Time of Day + RGB Toggles ────────
            ColumnLayout {
                visible: !backend.matugenActive
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                // Weather selector row
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "WEATHER"
                        font.family: root.fontHeading
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 1.2
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: root.weatherOptions
                            delegate: Rectangle {
                                id: wBtn
                                required property var modelData
                                readonly property bool selected: root.activeWeather === modelData.id

                                Layout.fillWidth: true
                                Layout.preferredHeight: 80
                                radius: 13
                                color: selected
                                    ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.32)
                                    : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                                border.width: selected ? 2 : 1
                                border.color: selected
                                    ? root.accentColor
                                    : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)
                                scale: wTap.pressed ? 0.94 : 1.0
                                Behavior on scale { NumberAnimation { duration: 80 } }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    MatIcon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        icon: wBtn.modelData.icon
                                        font.pixelSize: 24
                                        color: wBtn.selected ? root.accentColor : root.fgColor
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: wBtn.modelData.label
                                        font.family: root.fontHeading
                                        font.pixelSize: 12
                                        font.weight: wBtn.selected ? Font.DemiBold : Font.Medium
                                        color: root.fgColor
                                    }
                                }
                                TapHandler {
                                    id: wTap
                                    acceptedDevices: PointerDevice.AllDevices
                                    onTapped: backend.setVibe(wBtn.modelData.id + "-" + root.activeTime)
                                }
                            }
                        }
                    }
                }

                // Time of day selector row
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "TIME OF DAY"
                        font.family: root.fontHeading
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 1.2
                        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.65)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: root.timeOptions
                            delegate: Rectangle {
                                id: tBtn
                                required property var modelData
                                readonly property bool selected: root.activeTime === modelData.id

                                Layout.fillWidth: true
                                Layout.preferredHeight: 80
                                radius: 13
                                color: selected
                                    ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.32)
                                    : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                                border.width: selected ? 2 : 1
                                border.color: selected
                                    ? root.accentColor
                                    : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)
                                scale: tTap.pressed ? 0.94 : 1.0
                                Behavior on scale { NumberAnimation { duration: 80 } }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    MatIcon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        icon: tBtn.modelData.icon
                                        font.pixelSize: 24
                                        color: tBtn.selected ? root.accentColor : root.fgColor
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: tBtn.modelData.label
                                        font.family: root.fontHeading
                                        font.pixelSize: 12
                                        font.weight: tBtn.selected ? Font.DemiBold : Font.Medium
                                        color: root.fgColor
                                    }
                                }
                                TapHandler {
                                    id: tTap
                                    acceptedDevices: PointerDevice.AllDevices
                                    onTapped: backend.setVibe(root.activeWeather + "-" + tBtn.modelData.id)
                                }
                            }
                        }
                    }
                }

                // Bottom RGB/Media-color toggles
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 46
                        radius: 12
                        color: backend.audioReactiveOn
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.20)
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                        border.width: 1
                        border.color: backend.audioReactiveOn
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.65)
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            Text {
                                text: "Audio-Reactive Pulse"
                                font.family: root.fontHeading
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: root.fgColor
                                Layout.fillWidth: true
                            }
                            Text {
                                text: backend.audioReactiveOn ? "ON" : "OFF"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 12
                                font.bold: true
                                color: backend.audioReactiveOn ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.50)
                            }
                        }
                        TapHandler {
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: backend.setRgbToggle("audioReactive", !backend.audioReactiveOn)
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 46
                        radius: 12
                        color: backend.albumArtOn
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.20)
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)
                        border.width: 1
                        border.color: backend.albumArtOn
                            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.65)
                            : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            Text {
                                text: "Album Art Match"
                                font.family: root.fontHeading
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: root.fgColor
                                Layout.fillWidth: true
                            }
                            Text {
                                text: backend.albumArtOn ? "ON" : "OFF"
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 12
                                font.bold: true
                                color: backend.albumArtOn ? root.accentColor : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.50)
                            }
                        }
                        TapHandler {
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: backend.setRgbToggle("albumArt", !backend.albumArtOn)
                        }
                    }
                }
            }
        }
    }
}
