import QtQuick
import Quickshell
import Quickshell.Wayland

// Fullscreen star-rain + clock screensaver for a headless Echo Show 5 output.
PanelWindow {
    id: saverWindow
    required property var modelData
    screen: modelData

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.layer: WlrLayershell.Background
    WlrLayershell.namespace: "quickshell-echo-screensaver"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    readonly property var symbols: ["✦", "★", "•", "✧"]
    readonly property int starCount: 40

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#090a1a" }
            GradientStop { position: 1.0; color: "#1a183b" }
        }
    }

    Repeater {
        model: saverWindow.starCount
        Text {
            id: star
            property real startX: Math.random() * saverWindow.width
            property real fallDuration: (Math.random() * 4 + 3) * 1000
            property real startDelay: Math.random() * fallDuration

            text: saverWindow.symbols[Math.floor(Math.random() * saverWindow.symbols.length)]
            color: "#fff8dc"
            font.pixelSize: Math.random() * 14 + 8
            opacity: Math.random() * 0.7 + 0.3
            x: startX
            y: -30
            rotation: 0

            SequentialAnimation {
                running: true
                loops: Animation.Infinite
                PauseAnimation { duration: star.startDelay }
                ParallelAnimation {
                    NumberAnimation { target: star; property: "y"; from: -30; to: saverWindow.height * 1.1; duration: star.fallDuration }
                    NumberAnimation { target: star; property: "rotation"; from: 0; to: 180; duration: star.fallDuration }
                }
                ScriptAction {
                    script: {
                        star.startX = Math.random() * saverWindow.width;
                        star.fallDuration = (Math.random() * 4 + 3) * 1000;
                        star.x = star.startX;
                        star.y = -30;
                        star.rotation = 0;
                        star.opacity = Math.random() * 0.7 + 0.3;
                        star.font.pixelSize = Math.random() * 14 + 8;
                        star.text = saverWindow.symbols[Math.floor(Math.random() * saverWindow.symbols.length)];
                    }
                }
            }
        }
    }

    Text {
        id: clockText
        anchors.centerIn: parent
        color: "#fff6d6"
        font.family: "Courier New"
        font.pixelSize: 72
        font.letterSpacing: 4

        function formatNow() {
            const now = new Date();
            let hours = now.getHours() % 12 || 12;
            const minutes = String(now.getMinutes()).padStart(2, "0");
            return hours + ":" + minutes;
        }

        text: formatNow()

        Timer {
            interval: 1000
            running: true
            repeat: true
            onTriggered: clockText.text = clockText.formatNow()
        }
    }
}
