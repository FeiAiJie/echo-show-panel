import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 960
    height: 480
    title: "Echo Panel"
    color: backend.bg

    readonly property color bgColor: backend.bg
    readonly property color fgColor: backend.fg
    readonly property color accentColor: backend.accent

    property int currentTab: 0
    property int wallpaperIndex: 0
    property bool useLayerB: false
    property string bgSourceA: ""
    property string bgSourceB: ""
    property string toastText: ""
    property bool screensaverActive: false

    readonly property bool hideChrome: currentTab === 3 && ytTabItem.videoFullscreen
    readonly property bool inhibitScreensaver: currentTab === 3 && (ytTabItem.videoFullscreen || ytTabItem.recentlyAudible)

    onCurrentTabChanged: {
        backend.setMediaTabActive(currentTab === 2 && !win.screensaverActive);
    }

    onScreensaverActiveChanged: {
        backend.setMediaTabActive(currentTab === 2 && !win.screensaverActive);
        if (!win.screensaverActive && backend.screensaverTimeoutSecs > 0 && !win.inhibitScreensaver) {
            idleTimer.restart();
        }
    }

    onInhibitScreensaverChanged: {
        if (!inhibitScreensaver && !win.screensaverActive && backend.screensaverTimeoutSecs > 0) {
            idleTimer.restart();
        }
    }

    function applyWallpaper(idx) {
        const list = backend.wallpapers || [];
        if (list.length === 0) return;
        const wrapped = ((idx % list.length) + list.length) % list.length;
        win.wallpaperIndex = wrapped;
        const url = list[wrapped];
        if (win.bgSourceA === "" && win.bgSourceB === "") {
            win.bgSourceA = url;
            win.useLayerB = false;
        } else if (!win.useLayerB) {
            win.bgSourceB = url;
            win.useLayerB = true;
        } else {
            win.bgSourceA = url;
            win.useLayerB = false;
        }
    }

    function nextWallpaper() {
        applyWallpaper(win.wallpaperIndex + 1);
        wallpaperTimer.restart();
    }

    function showToast(msg) {
        if (!msg) return;
        win.toastText = msg;
        toastTimer.restart();
    }

    function triggerLaunch(entry) {
        if (!entry || !entry.id) return;
        showToast("Launching " + entry.name + "…");
        backend.launchApp(entry.id);
    }

    Connections {
        target: backend
        function onToastRequested(msg) {
            win.showToast(msg);
        }
        function onScreensaverRequested() {
            win.screensaverActive = true;
        }
        function onActivityDetected() {
            if (!win.screensaverActive && idleTimer.running) {
                idleTimer.restart();
            }
        }
        function onScreensaverChanged() {
            if (!win.screensaverActive && backend.screensaverTimeoutSecs > 0 && !win.inhibitScreensaver) {
                idleTimer.restart();
            }
        }
    }

    Timer {
        id: idleTimer
        interval: Math.max(5000, backend.screensaverTimeoutSecs * 1000)
        running: backend.screensaverTimeoutSecs > 0 && !win.screensaverActive && !win.inhibitScreensaver
        repeat: false
        onTriggered: win.screensaverActive = true
    }

    Component.onCompleted: {
        applyWallpaper(0);
    }

    Timer {
        id: wallpaperTimer
        interval: 180000
        running: (backend.wallpapers || []).length > 1
        repeat: true
        onTriggered: win.applyWallpaper(win.wallpaperIndex + 1)
    }

    Timer {
        id: toastTimer
        interval: 1800
        onTriggered: win.toastText = ""
    }

    // Cross-fading panel wallpapers
    Image {
        anchors.fill: parent
        source: win.bgSourceA
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: true
        opacity: win.useLayerB ? 0.0 : 1.0
        Behavior on opacity { NumberAnimation { duration: 900; easing.type: Easing.InOutQuad } }
    }

    Image {
        anchors.fill: parent
        source: win.bgSourceB
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: true
        opacity: win.useLayerB ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 900; easing.type: Easing.InOutQuad } }
    }

    // Soft readability scrim
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(win.bgColor.r, win.bgColor.g, win.bgColor.b, 0.56) }
            GradientStop { position: 0.5; color: Qt.rgba(win.bgColor.r, win.bgColor.g, win.bgColor.b, 0.36) }
            GradientStop { position: 1.0; color: Qt.rgba(win.bgColor.r, win.bgColor.g, win.bgColor.b, 0.62) }
        }
    }

    // Top 5-tab switcher: Apps | Games | Media | YouTube | System + wallpaper button
    Item {
        id: tabBar
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: win.hideChrome ? 0 : Math.max(8, Math.round(win.height * 0.02))
        }
        height: win.hideChrome ? 0 : Math.max(42, Math.round(win.height * 0.095))
        visible: !win.hideChrome

        Rectangle {
            id: pillTrack
            anchors.centerIn: parent
            height: parent.height - 4
            width: Math.min(win.width - 124, Math.max(580, Math.round(win.width * 0.78)))
            radius: height / 2
            color: Qt.rgba(win.bgColor.r, win.bgColor.g, win.bgColor.b, 0.70)
            border.width: 1
            border.color: Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.16)

            Rectangle {
                y: 3
                height: parent.height - 6
                width: (parent.width - 6) / 5
                x: 3 + win.currentTab * width
                radius: height / 2
                color: Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.34)
                border.width: 1.5
                border.color: Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.90)
                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 3

                Item {
                    width: parent.width / 5; height: parent.height
                    Text {
                        anchors.centerIn: parent
                        text: "Apps (" + backend.regularApps.length + ")"
                        color: win.currentTab === 0 ? win.fgColor : Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.72)
                        font.family: backend.fontHeading
                        font.pixelSize: Math.max(12, Math.round(pillTrack.height * 0.34))
                        font.weight: win.currentTab === 0 ? Font.DemiBold : Font.Medium
                    }
                    TapHandler { acceptedDevices: PointerDevice.AllDevices; onTapped: win.currentTab = 0 }
                }

                Item {
                    width: parent.width / 5; height: parent.height
                    Text {
                        anchors.centerIn: parent
                        text: "Games (" + backend.gameApps.length + ")"
                        color: win.currentTab === 1 ? win.fgColor : Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.72)
                        font.family: backend.fontHeading
                        font.pixelSize: Math.max(12, Math.round(pillTrack.height * 0.34))
                        font.weight: win.currentTab === 1 ? Font.DemiBold : Font.Medium
                    }
                    TapHandler { acceptedDevices: PointerDevice.AllDevices; onTapped: win.currentTab = 1 }
                }

                Item {
                    width: parent.width / 5; height: parent.height
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Rectangle {
                            visible: backend.isPlaying || backend.vibeMediaPlaying
                            width: 7; height: 7; radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: win.accentColor
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Media"
                            color: win.currentTab === 2 ? win.fgColor : Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.72)
                            font.family: backend.fontHeading
                            font.pixelSize: Math.max(12, Math.round(pillTrack.height * 0.34))
                            font.weight: win.currentTab === 2 ? Font.DemiBold : Font.Medium
                        }
                    }
                    TapHandler { acceptedDevices: PointerDevice.AllDevices; onTapped: win.currentTab = 2 }
                }

                Item {
                    width: parent.width / 5; height: parent.height
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MatIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "smart_display"
                            font.pixelSize: Math.max(15, Math.round(pillTrack.height * 0.42))
                            color: win.currentTab === 3 ? win.accentColor : Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.78)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "YouTube"
                            color: win.currentTab === 3 ? win.fgColor : Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.78)
                            font.family: backend.fontHeading
                            font.pixelSize: Math.max(12, Math.round(pillTrack.height * 0.34))
                            font.weight: win.currentTab === 3 ? Font.DemiBold : Font.Medium
                        }
                    }
                    TapHandler { acceptedDevices: PointerDevice.AllDevices; onTapped: win.currentTab = 3 }
                }

                Item {
                    width: parent.width / 5; height: parent.height
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MatIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "settings"
                            font.pixelSize: Math.max(15, Math.round(pillTrack.height * 0.42))
                            color: win.currentTab === 4 ? win.accentColor : Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.78)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "System"
                            color: win.currentTab === 4 ? win.fgColor : Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.78)
                            font.family: backend.fontHeading
                            font.pixelSize: Math.max(12, Math.round(pillTrack.height * 0.34))
                            font.weight: win.currentTab === 4 ? Font.DemiBold : Font.Medium
                        }
                    }
                    TapHandler { acceptedDevices: PointerDevice.AllDevices; onTapped: win.currentTab = 4 }
                }
            }
        }

        // Start screensaver button (left mirror of wallpaper button)
        Rectangle {
            visible: win.currentTab !== 3
            anchors {
                left: parent.left
                leftMargin: Math.max(14, Math.round(win.width * 0.02))
                verticalCenter: parent.verticalCenter
            }
            width: pillTrack.height
            height: pillTrack.height
            radius: height / 2
            color: ssTap.pressed
                ? Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.32)
                : Qt.rgba(win.bgColor.r, win.bgColor.g, win.bgColor.b, 0.70)
            border.width: 1
            border.color: Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.16)
            scale: ssTap.pressed ? 0.92 : 1.0
            Behavior on scale { NumberAnimation { duration: 80 } }

            MatIcon {
                anchors.centerIn: parent
                icon: "dark_mode"
                font.pixelSize: Math.max(18, Math.round(height * 0.50))
                color: win.fgColor
            }
            TapHandler {
                id: ssTap
                acceptedDevices: PointerDevice.AllDevices
                onTapped: win.screensaverActive = true
            }
        }

        // Next wallpaper button
        Rectangle {
            visible: (backend.wallpapers || []).length > 1 && win.currentTab !== 3
            anchors {
                right: parent.right
                rightMargin: Math.max(14, Math.round(win.width * 0.02))
                verticalCenter: parent.verticalCenter
            }
            width: pillTrack.height
            height: pillTrack.height
            radius: height / 2
            color: wpTap.pressed
                ? Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.32)
                : Qt.rgba(win.bgColor.r, win.bgColor.g, win.bgColor.b, 0.70)
            border.width: 1
            border.color: Qt.rgba(win.fgColor.r, win.fgColor.g, win.fgColor.b, 0.16)
            scale: wpTap.pressed ? 0.92 : 1.0
            Behavior on scale { NumberAnimation { duration: 80 } }

            MatIcon {
                anchors.centerIn: parent
                icon: "wallpaper"
                font.pixelSize: Math.max(18, Math.round(height * 0.50))
                color: win.fgColor
            }
            TapHandler {
                id: wpTap
                acceptedDevices: PointerDevice.AllDevices
                onTapped: win.nextWallpaper()
            }
        }
    }

    // Unified 4-tab content area
    StackLayout {
        anchors {
            top: tabBar.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            topMargin: win.hideChrome ? 0 : 4
        }
        currentIndex: win.currentTab

        PanelGrid {
            entries: backend.regularApps
            bgColor: win.bgColor
            fgColor: win.fgColor
            accentColor: win.accentColor
            fontBody: backend.fontBody
            fontHeading: backend.fontHeading
            onAppActivated: (entry) => win.triggerLaunch(entry)
        }

        PanelGrid {
            entries: backend.gameApps
            bgColor: win.bgColor
            fgColor: win.fgColor
            accentColor: win.accentColor
            fontBody: backend.fontBody
            fontHeading: backend.fontHeading
            onAppActivated: (entry) => win.triggerLaunch(entry)
        }

        PanelMedia {
            bgColor: win.bgColor
            fgColor: win.fgColor
            accentColor: win.accentColor
            fontBody: backend.fontBody
            fontHeading: backend.fontHeading
        }

        PanelYouTube {
            id: ytTabItem
            active: win.currentTab === 3 && !win.screensaverActive
            bgColor: win.bgColor
            fgColor: win.fgColor
            accentColor: win.accentColor
            fontHeading: backend.fontHeading
        }

        PanelSystem {
            active: win.currentTab === 4 && !win.screensaverActive
            bgColor: win.bgColor
            fgColor: win.fgColor
            accentColor: win.accentColor
            fontBody: backend.fontBody
            fontHeading: backend.fontHeading
        }
    }

    // Idle star-rain + clock screensaver overlay
    PanelScreensaver {
        active: win.screensaverActive
        bgColor: win.bgColor
        fgColor: win.fgColor
        accentColor: win.accentColor
        fontBody: backend.fontBody
        fontHeading: backend.fontHeading
        onWakeRequested: win.screensaverActive = false
    }

    // Launch confirmation toast
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(12, Math.round(win.height * 0.03))
        height: toastLabel.implicitHeight + 16
        width: Math.min(win.width - 40, toastLabel.implicitWidth + 36)
        radius: height / 2
        color: Qt.rgba(win.bgColor.r, win.bgColor.g, win.bgColor.b, 0.92)
        border.width: 1.5
        border.color: Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.85)
        opacity: win.toastText !== "" ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 180 } }

        Text {
            id: toastLabel
            anchors.centerIn: parent
            width: parent.width - 28
            horizontalAlignment: Text.AlignHCenter
            text: win.toastText
            color: win.fgColor
            font.family: backend.fontHeading
            font.pixelSize: Math.max(13, Math.round(win.height * 0.032))
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }
}
