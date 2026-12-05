import QtQuick

Item {
    id: saver
    required property bool active
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    signal wakeRequested()

    anchors.fill: parent
    z: 999
    opacity: active ? 1.0 : 0.0
    visible: opacity > 0.01

    Behavior on opacity {
        NumberAnimation {
            duration: saver.active ? 500 : 200
            easing.type: Easing.InOutQuad
        }
    }

    readonly property var symbols: ["✦", "★", "•", "✧"]
    readonly property int starCount: 28
    property date now: new Date()
    property real driftX: 0
    property real driftY: 0
    property int _minuteKey: -1

    onActiveChanged: {
        if (active) saver.now = new Date();
    }

    // 1 Hz clock update + gentle once-per-minute anti-burn-in shift
    Timer {
        interval: 1000
        running: saver.visible
        repeat: true
        onTriggered: {
            const d = new Date();
            saver.now = d;
            const mk = d.getMinutes();
            if (mk !== saver._minuteKey) {
                saver._minuteKey = mk;
                const a = (mk / 60.0) * Math.PI * 2;
                saver.driftX = Math.round(Math.sin(a) * 14);
                saver.driftY = Math.round(Math.cos(a) * 9);
            }
        }
    }

    // Deep midnight gradient subtly tinted by the active Vibe palette
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: Qt.rgba(
                    Math.min(1, saver.bgColor.r * 0.42 + 0.02),
                    Math.min(1, saver.bgColor.g * 0.42 + 0.02),
                    Math.min(1, saver.bgColor.b * 0.55 + 0.06),
                    1.0
                )
            }
            GradientStop {
                position: 0.55
                color: Qt.rgba(
                    Math.min(1, saver.bgColor.r * 0.65 + saver.accentColor.r * 0.04 + 0.03),
                    Math.min(1, saver.bgColor.g * 0.65 + saver.accentColor.g * 0.04 + 0.03),
                    Math.min(1, saver.bgColor.b * 0.80 + saver.accentColor.b * 0.06 + 0.09),
                    1.0
                )
            }
            GradientStop {
                position: 1.0
                color: Qt.rgba(
                    Math.min(1, saver.bgColor.r * 0.50 + saver.accentColor.r * 0.08 + 0.05),
                    Math.min(1, saver.bgColor.g * 0.50 + saver.accentColor.g * 0.08 + 0.04),
                    Math.min(1, saver.bgColor.b * 0.72 + saver.accentColor.b * 0.12 + 0.13),
                    1.0
                )
            }
        }
    }

    // Soft static ambient glow behind the clock (auto-sized so text never clips)
    Rectangle {
        anchors.centerIn: clockWrap
        width: Math.max(460, clockWrap.width + 110)
        height: Math.max(220, clockWrap.height + 70)
        radius: height / 2
        color: saver.accentColor
        opacity: 0.11
    }

    // Lightweight 20 FPS star-rain layer: uses Qt Quick's dirty-rect updates so
    // only the tiny 16x16 glyph bounding boxes repaint each tick (~1% CPU).
    Item {
        id: starField
        anchors.fill: parent

        Repeater {
            id: starRepeater
            model: saver.starCount
            delegate: Text {
                id: star
                required property int index
                property real vx: (Math.random() - 0.5) * 0.35
                property real vy: 1.4 + Math.random() * 2.0
                property real vrot: (index % 2 === 0 ? 1 : -1) * (1.2 + Math.random() * 1.8)
                property bool tinted: (index % 5 === 0)

                text: saver.symbols[index % saver.symbols.length]
                color: tinted ? saver.accentColor : "#fff8dc"
                font.pixelSize: Math.round(9 + Math.random() * 12)
                opacity: 0.28 + Math.random() * 0.62
                x: Math.random() * Math.max(960, saver.width)
                y: Math.random() * Math.max(480, saver.height)
                rotation: Math.random() * 180
            }
        }

        Timer {
            interval: 50  // 20 FPS smooth gentle star-rain
            running: saver.visible
            repeat: true
            onTriggered: {
                const w = Math.max(960, saver.width);
                const h = Math.max(480, saver.height);
                for (let i = 0; i < starRepeater.count; i++) {
                    const s = starRepeater.itemAt(i);
                    if (!s) continue;
                    let ny = s.y + s.vy;
                    let nx = s.x + s.vx;
                    if (ny > h + 24) {
                        ny = -24;
                        nx = Math.random() * w;
                        s.vy = 1.4 + Math.random() * 2.0;
                    }
                    s.x = nx;
                    s.y = ny;
                    s.rotation = (s.rotation + s.vrot) % 360;
                }
            }
        }
    }

    // Center clock block with smooth once-per-minute anti-burn-in drift
    Item {
        id: clockWrap
        anchors.centerIn: parent
        width: clockCol.implicitWidth
        height: clockCol.implicitHeight

        transform: Translate {
            x: saver.driftX
            y: saver.driftY
            Behavior on x { NumberAnimation { duration: 1200; easing.type: Easing.InOutSine } }
            Behavior on y { NumberAnimation { duration: 1200; easing.type: Easing.InOutSine } }
        }

        Column {
            id: clockCol
            anchors.centerIn: parent
            spacing: 8

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(saver.now, "dddd · MMMM d")
                font.family: saver.fontHeading
                font.pixelSize: 18
                font.letterSpacing: 2.2
                font.weight: Font.Medium
                color: Qt.rgba(saver.fgColor.r, saver.fgColor.g, saver.fgColor.b, 0.72)
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12

                Text {
                    id: timeText
                    text: {
                        let h = saver.now.getHours();
                        if (!backend.use24Hour) {
                            h = h % 12;
                            if (h === 0) h = 12;
                        }
                        const hh = String(h).padStart(2, "0");
                        const mm = String(saver.now.getMinutes()).padStart(2, "0");
                        return hh + ":" + mm;
                    }
                    font.family: "JetBrainsMono Nerd Font Mono"
                    font.pixelSize: 96
                    font.bold: true
                    font.letterSpacing: 3
                    color: "#fff6d6"
                }

                // Seconds (and AM/PM underneath in 12-hour mode), scaled to 22px
                Column {
                    anchors.bottom: timeText.bottom
                    anchors.bottomMargin: 16
                    spacing: 4

                    Text {
                        text: String(saver.now.getSeconds()).padStart(2, "0")
                        font.family: "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: 22
                        font.bold: true
                        font.letterSpacing: 1.5
                        color: Qt.rgba(1.0, 0.965, 0.839, 0.78)
                    }

                    Text {
                        visible: !backend.use24Hour
                        text: saver.now.getHours() >= 12 ? "PM" : "AM"
                        font.family: saver.fontHeading
                        font.pixelSize: 22
                        font.bold: true
                        font.letterSpacing: 1.5
                        color: saver.accentColor
                    }
                }
            }
        }
    }

    // Minimal Now Playing whisper pill at bottom when media is playing
    Rectangle {
        visible: backend.isPlaying && backend.trackTitle !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        height: 34
        width: Math.min(parent.width - 80, npRow.implicitWidth + 28)
        radius: 17
        color: Qt.rgba(saver.bgColor.r, saver.bgColor.g, saver.bgColor.b, 0.52)
        border.width: 1
        border.color: Qt.rgba(saver.accentColor.r, saver.accentColor.g, saver.accentColor.b, 0.40)

        Row {
            id: npRow
            anchors.centerIn: parent
            spacing: 8
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "♪"
                font.pixelSize: 14
                color: saver.accentColor
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, saver.width - 140)
                elide: Text.ElideRight
                text: backend.trackTitle + (backend.trackArtist ? (" — " + backend.trackArtist) : "")
                font.family: saver.fontBody
                font.pixelSize: 13
                color: Qt.rgba(saver.fgColor.r, saver.fgColor.g, saver.fgColor.b, 0.82)
            }
        }
    }

    // Subtle wake hint when no media is playing
    Text {
        visible: !(backend.isPlaying && backend.trackTitle !== "")
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 22
        text: "Tap anywhere to wake"
        font.family: saver.fontBody
        font.pixelSize: 12
        font.letterSpacing: 1.2
        color: Qt.rgba(saver.fgColor.r, saver.fgColor.g, saver.fgColor.b, 0.32)
    }

    MouseArea {
        anchors.fill: parent
        enabled: saver.active
        onPressed: saver.wakeRequested()
    }
}
