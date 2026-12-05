import QtQuick
import QtQuick.Layouts
import QtWebEngine

Item {
    id: ytTab
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontHeading
    property bool active: false
    property bool videoFullscreen: false
    property bool initialized: false
    property bool accountMenuOpen: false
    readonly property bool recentlyAudible: webView.recentlyAudible

    onActiveChanged: {
        if (active && !initialized) {
            initialized = true;
            webView.url = "https://www.youtube.com";
        }
        if (!active) accountMenuOpen = false;
    }

    Connections {
        target: backend
        function onYtReloadRequested(targetUrl) {
            ytTab.accountMenuOpen = false;
            ytTab.videoFullscreen = false;
            ytTab.initialized = true;
            const nextUrl = targetUrl || "https://www.youtube.com";
            if (webView.url.toString() === nextUrl) {
                webView.reloadAndBypassCache();
            } else {
                webView.url = nextUrl;
            }
        }
    }

    Timer {
        id: reinjectTimer
        interval: 600
        repeat: false
        onTriggered: {
            if (ytTab.initialized) {
                webView.runJavaScript(backend.youtubeCleanupJs);
            }
        }
    }

    // Minimal navigation bar: Back | Home | Forward + Accounts import button (hidden during fullscreen).
    Rectangle {
        id: controlBar
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            leftMargin: 10
            rightMargin: 10
            topMargin: ytTab.videoFullscreen ? 0 : 4
        }
        height: ytTab.videoFullscreen ? 0 : 36
        visible: !ytTab.videoFullscreen
        radius: 12
        color: Qt.rgba(ytTab.bgColor.r, ytTab.bgColor.g, ytTab.bgColor.b, 0.78)
        border.width: 1
        border.color: Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.14)

        Row {
            anchors.centerIn: parent
            spacing: 12

            // Browser Back
            Rectangle {
                height: 28; width: 96; radius: 14
                opacity: webView.canGoBack ? 1.0 : 0.4
                color: backTap.pressed && webView.canGoBack
                    ? Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.35)
                    : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.09)
                border.width: 1
                border.color: Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.15)
                Row {
                    anchors.centerIn: parent; spacing: 4
                    MatIcon { anchors.verticalCenter: parent.verticalCenter; icon: "arrow_back"; font.pixelSize: 15; color: ytTab.fgColor }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Back"; font.family: ytTab.fontHeading; font.pixelSize: 12; font.weight: Font.DemiBold; color: ytTab.fgColor }
                }
                TapHandler {
                    id: backTap
                    acceptedDevices: PointerDevice.AllDevices
                    onTapped: if (webView.canGoBack) webView.goBack()
                }
            }

            // YouTube Home
            Rectangle {
                height: 28; width: 98; radius: 14
                color: homeTap.pressed
                    ? Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.90)
                    : ytTab.accentColor
                Row {
                    anchors.centerIn: parent; spacing: 4
                    MatIcon { anchors.verticalCenter: parent.verticalCenter; icon: "home"; font.pixelSize: 15; color: ytTab.bgColor }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Home"; font.family: ytTab.fontHeading; font.pixelSize: 12; font.weight: Font.Bold; color: ytTab.bgColor }
                }
                TapHandler {
                    id: homeTap
                    acceptedDevices: PointerDevice.AllDevices
                    onTapped: {
                        ytTab.videoFullscreen = false;
                        ytTab.accountMenuOpen = false;
                        webView.url = "https://www.youtube.com";
                    }
                }
            }

            // Browser Forward
            Rectangle {
                height: 28; width: 106; radius: 14
                opacity: webView.canGoForward ? 1.0 : 0.4
                color: fwdTap.pressed && webView.canGoForward
                    ? Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.35)
                    : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.09)
                border.width: 1
                border.color: Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.15)
                Row {
                    anchors.centerIn: parent; spacing: 4
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Forward"; font.family: ytTab.fontHeading; font.pixelSize: 12; font.weight: Font.DemiBold; color: ytTab.fgColor }
                    MatIcon { anchors.verticalCenter: parent.verticalCenter; icon: "arrow_forward"; font.pixelSize: 15; color: ytTab.fgColor }
                }
                TapHandler {
                    id: fwdTap
                    acceptedDevices: PointerDevice.AllDevices
                    onTapped: if (webView.canGoForward) webView.goForward()
                }
            }
        }

        // Right-aligned Account / Browser Import button
        Rectangle {
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
                rightMargin: 6
            }
            height: 28
            width: 108
            radius: 14
            color: ytTab.accountMenuOpen
                ? Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.30)
                : (acctTap.pressed ? Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.25) : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.09))
            border.width: 1
            border.color: ytTab.accountMenuOpen ? ytTab.accentColor : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.15)
            Row {
                anchors.centerIn: parent; spacing: 5
                MatIcon { anchors.verticalCenter: parent.verticalCenter; icon: "account_circle"; font.pixelSize: 16; color: ytTab.accountMenuOpen ? ytTab.accentColor : ytTab.fgColor }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Account"; font.family: ytTab.fontHeading; font.pixelSize: 12; font.weight: Font.DemiBold; color: ytTab.accountMenuOpen ? ytTab.accentColor : ytTab.fgColor }
            }
            TapHandler {
                id: acctTap
                acceptedDevices: PointerDevice.AllDevices
                onTapped: {
                    ytTab.accountMenuOpen = !ytTab.accountMenuOpen;
                    if (ytTab.accountMenuOpen) backend.refreshYoutubeSources();
                }
            }
        }
    }

    // Embedded Chromium/QtWebEngine view with multi-browser cookie import + adblock.
    WebEngineView {
        id: webView
        anchors {
            top: ytTab.videoFullscreen ? parent.top : controlBar.bottom
            topMargin: ytTab.videoFullscreen ? 0 : 6
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: ytTab.videoFullscreen ? 0 : 10
            rightMargin: ytTab.videoFullscreen ? 0 : 10
            bottomMargin: ytTab.videoFullscreen ? 0 : 8
        }
        profile: ytProfile
        zoomFactor: 0.82
        backgroundColor: ytTab.bgColor
        lifecycleState: (!ytTab.initialized || ytTab.active || webView.recentlyAudible)
            ? WebEngineView.LifecycleState.Active
            : WebEngineView.LifecycleState.Frozen

        settings.fullScreenSupportEnabled: true
        settings.playbackRequiresUserGesture: false
        settings.forceDarkMode: true

        onLoadingChanged: (loadRequest) => {
            if (loadRequest.status === WebEngineView.LoadSucceededStatus) {
                webView.runJavaScript(backend.youtubeCleanupJs);
                reinjectTimer.restart();
            }
        }
        onUrlChanged: {
            if (ytTab.initialized) {
                reinjectTimer.restart();
            }
        }
        onFullScreenRequested: (request) => {
            request.accept();
            ytTab.videoFullscreen = request.toggleOn;
        }
        onNewWindowRequested: (request) => {
            if (request.requestedUrl.toString().length > 0) {
                webView.url = request.requestedUrl;
            }
        }
    }

    // Frosted-glass Account & Browser Cookie Import overlay
    Rectangle {
        visible: ytTab.accountMenuOpen && !ytTab.videoFullscreen
        anchors {
            top: controlBar.bottom
            topMargin: 6
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: 10
            rightMargin: 10
            bottomMargin: 8
        }
        z: 50
        radius: 14
        color: Qt.rgba(ytTab.bgColor.r, ytTab.bgColor.g, ytTab.bgColor.b, 0.94)
        border.width: 1
        border.color: Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.45)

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
                        text: "YOUTUBE ACCOUNT"
                        font.family: ytTab.fontHeading
                        font.pixelSize: 11
                        font.bold: true
                        font.letterSpacing: 1.4
                        color: ytTab.accentColor
                    }
                    Text {
                        text: "Choose a browser profile from this PC to sign in, or switch accounts."
                        font.family: ytTab.fontHeading
                        font.pixelSize: 11
                        color: Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.65)
                    }
                }
                Rectangle {
                    Layout.preferredHeight: 32; Layout.preferredWidth: 34; radius: 10
                    color: Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.08)
                    MatIcon { anchors.centerIn: parent; icon: "refresh"; font.pixelSize: 17; color: ytTab.fgColor }
                    TapHandler { acceptedDevices: PointerDevice.AllDevices; onTapped: backend.refreshYoutubeSources() }
                }
                Rectangle {
                    Layout.preferredHeight: 32; Layout.preferredWidth: 34; radius: 10
                    color: Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.08)
                    MatIcon { anchors.centerIn: parent; icon: "close"; font.pixelSize: 17; color: ytTab.fgColor }
                    TapHandler { acceptedDevices: PointerDevice.AllDevices; onTapped: ytTab.accountMenuOpen = false }
                }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: backend.ytAccountSources || []

                delegate: Rectangle {
                    id: srcTile
                    required property var modelData
                    readonly property bool isSelected: backend.ytActiveSource === modelData.id
                    width: ListView.view ? ListView.view.width : 0
                    height: 48
                    radius: 11
                    color: isSelected
                        ? Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.22)
                        : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.06)
                    border.width: isSelected ? 1.5 : 1
                    border.color: isSelected ? ytTab.accentColor : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.12)

                    RowLayout {
                        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                        spacing: 10

                        MatIcon {
                            icon: srcTile.modelData.icon || "language"
                            font.pixelSize: 20
                            color: srcTile.modelData.signedIn ? ytTab.accentColor : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.5)
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: srcTile.modelData.label || ""
                                font.family: ytTab.fontHeading
                                font.pixelSize: 13
                                font.bold: true
                                color: ytTab.fgColor
                            }
                            Text {
                                text: srcTile.modelData.sublabel || ""
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 10
                                color: srcTile.modelData.signedIn ? "#a6e3a1" : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.55)
                            }
                        }

                        Rectangle {
                            Layout.preferredHeight: 30
                            Layout.preferredWidth: 88
                            radius: 9
                            color: srcTile.modelData.signedIn
                                ? Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.26)
                                : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.08)
                            border.width: 1
                            border.color: srcTile.modelData.signedIn ? ytTab.accentColor : Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.14)
                            Text {
                                anchors.centerIn: parent
                                text: backend.ytImporting ? "…" : (srcTile.isSelected ? "Re-Import" : "Import")
                                font.family: "JetBrainsMono Nerd Font Mono"
                                font.pixelSize: 11
                                font.bold: true
                                color: srcTile.modelData.signedIn ? ytTab.accentColor : ytTab.fgColor
                            }
                        }
                    }

                    TapHandler {
                        acceptedDevices: PointerDevice.AllDevices
                        onTapped: backend.importYoutubeAccount(srcTile.modelData.id)
                    }
                }
            }

            // Bottom quick actions: Switch Channel | Sign In Manually
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 36; radius: 10
                    color: Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.18)
                    border.width: 1; border.color: Qt.rgba(ytTab.accentColor.r, ytTab.accentColor.g, ytTab.accentColor.b, 0.45)
                    Row {
                        anchors.centerIn: parent; spacing: 6
                        MatIcon { anchors.verticalCenter: parent.verticalCenter; icon: "switch_account"; font.pixelSize: 16; color: ytTab.accentColor }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Switch Channel / Brand Account"; font.family: ytTab.fontHeading; font.pixelSize: 12; font.bold: true; color: ytTab.accentColor }
                    }
                    TapHandler {
                        acceptedDevices: PointerDevice.AllDevices
                        onTapped: {
                            ytTab.accountMenuOpen = false;
                            ytTab.initialized = true;
                            webView.url = "https://www.youtube.com/channel_switcher";
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 184; Layout.preferredHeight: 36; radius: 10
                    color: Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.08)
                    border.width: 1; border.color: Qt.rgba(ytTab.fgColor.r, ytTab.fgColor.g, ytTab.fgColor.b, 0.14)
                    Row {
                        anchors.centerIn: parent; spacing: 6
                        MatIcon { anchors.verticalCenter: parent.verticalCenter; icon: "login"; font.pixelSize: 16; color: ytTab.fgColor }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Sign In Manually"; font.family: ytTab.fontHeading; font.pixelSize: 12; font.bold: true; color: ytTab.fgColor }
                    }
                    TapHandler {
                        acceptedDevices: PointerDevice.AllDevices
                        onTapped: backend.clearYoutubeSession()
                    }
                }
            }
        }
    }
}
