import QtQuick

Item {
    id: panel
    required property color bgColor
    required property color fgColor
    required property color accentColor
    required property string fontBody
    required property string fontHeading

    property bool seekDragging: false
    property double localPos: backend.displayPos

    Connections {
        target: backend
        function onMediaChanged() {
            if (!panel.seekDragging) panel.localPos = backend.displayPos;
        }
    }

    function formatTime(secs) {
        const s = Math.max(0, Math.floor(secs || 0));
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const r = s % 60;
        if (h > 0)
            return h + ":" + String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
        return m + ":" + String(r).padStart(2, "0");
    }

    Rectangle {
        id: mediaCard
        anchors {
            fill: parent
            leftMargin: Math.max(18, Math.round(panel.width * 0.03))
            rightMargin: Math.max(18, Math.round(panel.width * 0.03))
            topMargin: Math.max(8, Math.round(panel.height * 0.03))
            bottomMargin: Math.max(14, Math.round(panel.height * 0.04))
        }
        radius: 18
        color: Qt.rgba(panel.bgColor.r, panel.bgColor.g, panel.bgColor.b, 0.72)
        border.width: 1.5
        border.color: Qt.rgba(panel.accentColor.r, panel.accentColor.g, panel.accentColor.b, 0.42)

        readonly property int pad: Math.max(14, Math.round(height * 0.048))
        readonly property int artPx: Math.max(140, Math.min(height - pad * 2, Math.round(width * 0.36)))

        Rectangle {
            id: artFrame
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
                leftMargin: mediaCard.pad
            }
            width: mediaCard.artPx
            height: mediaCard.artPx
            radius: 14
            color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.06)
            border.width: 1
            border.color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.12)
            clip: true

            Image {
                id: artImg
                anchors.fill: parent
                source: backend.artUrl
                fillMode: Image.PreserveAspectCrop
                smooth: true
                asynchronous: true
                visible: status === Image.Ready
            }

            Text {
                anchors.centerIn: parent
                visible: !artImg.visible
                text: "♪"
                font.pixelSize: Math.round(parent.height * 0.36)
                color: panel.accentColor
                opacity: backend.hasMedia ? 0.5 : 0.25
            }
        }

        Item {
            id: rightCol
            anchors {
                left: artFrame.right
                right: parent.right
                top: artFrame.top
                bottom: artFrame.bottom
                leftMargin: Math.max(18, Math.round(mediaCard.width * 0.028))
                rightMargin: mediaCard.pad
            }

            Column {
                id: metaAndControls
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                spacing: Math.max(8, Math.round(rightCol.height * 0.032))

                Row {
                    spacing: 8
                    visible: backend.playerName !== ""

                    Rectangle {
                        height: 22
                        width: playerLabel.implicitWidth + 18
                        radius: 11
                        color: Qt.rgba(panel.accentColor.r, panel.accentColor.g, panel.accentColor.b, 0.20)
                        border.width: 1
                        border.color: Qt.rgba(panel.accentColor.r, panel.accentColor.g, panel.accentColor.b, 0.55)

                        Row {
                            id: playerLabel
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                width: 7; height: 7; radius: 4
                                anchors.verticalCenter: parent.verticalCenter
                                color: backend.isPlaying ? panel.accentColor : Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.45)
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: backend.playerName.split(".")[0].toUpperCase() + (backend.isPlaying ? " · PLAYING" : " · PAUSED")
                                font.family: panel.fontHeading
                                font.pixelSize: 10
                                font.bold: true
                                font.letterSpacing: 0.9
                                color: panel.fgColor
                            }
                        }
                    }
                }

                Column {
                    width: parent.width
                    spacing: 3

                    Text {
                        width: parent.width
                        text: backend.trackTitle || (backend.hasMedia ? "Unknown Track" : "Nothing Playing")
                        font.family: panel.fontHeading
                        font.pixelSize: Math.max(18, Math.min(26, Math.round(rightCol.height * 0.075)))
                        font.bold: true
                        color: panel.fgColor
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        lineHeight: 1.12
                    }

                    Text {
                        width: parent.width
                        visible: backend.trackArtist !== ""
                        text: backend.trackArtist
                        font.family: panel.fontBody
                        font.pixelSize: Math.max(13, Math.min(17, Math.round(rightCol.height * 0.048)))
                        color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.72)
                        elide: Text.ElideRight
                    }
                }

                Column {
                    width: parent.width
                    spacing: 4

                    Item {
                        width: parent.width
                        height: 22

                        Rectangle {
                            id: seekTrack
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            height: 6
                            radius: 3
                            color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.14)

                            Rectangle {
                                width: backend.trackLength > 0
                                    ? parent.width * Math.max(0, Math.min(1, panel.localPos / backend.trackLength))
                                    : 0
                                height: parent.height
                                radius: 3
                                color: panel.accentColor
                                Behavior on width {
                                    enabled: !panel.seekDragging
                                    NumberAnimation { duration: 400; easing.type: Easing.Linear }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: backend.trackLength > 0
                            preventStealing: true
                            onPressed: (m) => {
                                panel.seekDragging = true;
                                panel.localPos = Math.max(0, Math.min(1, m.x / seekTrack.width)) * backend.trackLength;
                            }
                            onPositionChanged: (m) => {
                                if (!pressed) return;
                                panel.localPos = Math.max(0, Math.min(1, m.x / seekTrack.width)) * backend.trackLength;
                            }
                            onReleased: {
                                panel.seekDragging = false;
                                backend.seekTo(panel.localPos);
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: elapsedLabel.implicitHeight

                        Text {
                            id: elapsedLabel
                            anchors.left: parent.left
                            text: panel.formatTime(panel.localPos)
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 12
                            color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.70)
                        }
                        Text {
                            anchors.right: parent.right
                            visible: backend.trackLength > 0
                            text: panel.formatTime(backend.trackLength)
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 12
                            color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.70)
                        }
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 22

                    Rectangle {
                        width: 52; height: 52; radius: 26
                        anchors.verticalCenter: parent.verticalCenter
                        color: prevTap.pressed
                            ? Qt.rgba(panel.accentColor.r, panel.accentColor.g, panel.accentColor.b, 0.30)
                            : Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.09)
                        border.width: 1
                        border.color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.14)
                        scale: prevTap.pressed ? 0.92 : 1.0
                        opacity: backend.hasMedia ? 1.0 : 0.4
                        Behavior on scale { NumberAnimation { duration: 80 } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰒮"
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 24
                            color: panel.fgColor
                        }
                        TapHandler {
                            id: prevTap
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: if (backend.hasMedia) backend.mediaControl("previous")
                        }
                    }

                    Rectangle {
                        width: 66; height: 66; radius: 33
                        anchors.verticalCenter: parent.verticalCenter
                        color: panel.accentColor
                        scale: playTap.pressed ? 0.92 : 1.0
                        opacity: backend.hasMedia ? 1.0 : 0.45
                        Behavior on scale { NumberAnimation { duration: 80 } }

                        Text {
                            anchors.centerIn: parent
                            text: backend.isPlaying ? "󰏤" : "󰐊"
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 30
                            color: panel.bgColor
                        }
                        TapHandler {
                            id: playTap
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: if (backend.hasMedia) backend.mediaControl("play-pause")
                        }
                    }

                    Rectangle {
                        width: 52; height: 52; radius: 26
                        anchors.verticalCenter: parent.verticalCenter
                        color: nextTap.pressed
                            ? Qt.rgba(panel.accentColor.r, panel.accentColor.g, panel.accentColor.b, 0.30)
                            : Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.09)
                        border.width: 1
                        border.color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.14)
                        scale: nextTap.pressed ? 0.92 : 1.0
                        opacity: backend.hasMedia ? 1.0 : 0.4
                        Behavior on scale { NumberAnimation { duration: 80 } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰒭"
                            font.family: "JetBrainsMono Nerd Font Mono"
                            font.pixelSize: 24
                            color: panel.fgColor
                        }
                        TapHandler {
                            id: nextTap
                            acceptedDevices: PointerDevice.AllDevices
                            onTapped: if (backend.hasMedia) backend.mediaControl("next")
                        }
                    }
                }

                Row {
                    width: parent.width
                    visible: backend.appSinkInputIndex >= 0
                    spacing: 10

                    Text {
                        id: volGlyph
                        anchors.verticalCenter: parent.verticalCenter
                        text: backend.appVolume === 0 ? "󰖁" : "󰕾"
                        font.family: "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: 16
                        color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.78)
                    }

                    Item {
                        width: Math.max(40, parent.width - volGlyph.implicitWidth - volPct.implicitWidth - 20)
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            id: volTrack
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            height: 6
                            radius: 3
                            color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.14)

                            Rectangle {
                                width: parent.width * Math.max(0, Math.min(1, backend.appVolume / 100.0))
                                height: parent.height
                                radius: 3
                                color: panel.accentColor
                                Behavior on width { NumberAnimation { duration: 60 } }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            preventStealing: true
                            onPressed: (m) => backend.setAppVolume(Math.round(m.x / volTrack.width * 100))
                            onPositionChanged: (m) => {
                                if (pressed) backend.setAppVolume(Math.round(m.x / volTrack.width * 100));
                            }
                        }
                    }

                    Text {
                        id: volPct
                        anchors.verticalCenter: parent.verticalCenter
                        text: backend.appVolume + "%"
                        font.family: "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: 12
                        color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.72)
                    }
                }
            }

            // Smooth end-4 spectral audio visualizer (tap to cycle Wave / Bars / Mirror).
            Rectangle {
                id: echoSpecBox
                anchors {
                    top: metaAndControls.bottom
                    topMargin: 8
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                visible: height >= 28
                radius: 10
                clip: true
                color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.06)
                border.width: 1
                border.color: Qt.rgba(panel.fgColor.r, panel.fgColor.g, panel.fgColor.b, 0.08)

                readonly property string vizMode: backend.visualizerMode || "wave"
                onVizModeChanged: echoSpecCanvas.requestPaint()

                Canvas {
                    id: echoSpecCanvas
                    anchors.fill: parent
                    anchors.margins: 4
                    property var smoothed: []
                    property var peaks: []

                    Connections {
                        target: backend
                        function onCavaChanged() {
                            if (!echoSpecBox.visible) return;
                            const raw = backend.cavaBars || [];
                            if (raw.length < 2) return;
                            if (echoSpecCanvas.smoothed.length !== raw.length) {
                                echoSpecCanvas.smoothed = raw.map(v => Math.max(0, Math.min(1, v / 100.0)));
                                echoSpecCanvas.peaks = echoSpecCanvas.smoothed.slice();
                            } else {
                                const s = echoSpecCanvas.smoothed;
                                const p = echoSpecCanvas.peaks;
                                for (let i = 0; i < raw.length; i++) {
                                    const t = Math.max(0, Math.min(1, raw[i] / 100.0));
                                    s[i] = t > s[i] ? (s[i] + (t - s[i]) * 0.55) : (s[i] * 0.84 + t * 0.16);
                                    p[i] = s[i] > p[i] ? s[i] : Math.max(0.0, p[i] - 0.015);
                                }
                            }
                            echoSpecCanvas.requestPaint();
                        }
                    }

                    onPaint: {
                        const ctx = getContext("2d");
                        const w = width;
                        const h = height;
                        ctx.clearRect(0, 0, w, h);

                        const vals = echoSpecCanvas.smoothed;
                        const pks = echoSpecCanvas.peaks;
                        const n = vals.length;
                        if (n < 2 || w <= 0 || h <= 0) return;

                        const acc = panel.accentColor;
                        const acc2 = Qt.rgba(
                            Math.min(1, acc.r * 0.85 + 0.20),
                            Math.min(1, acc.g * 0.85 + 0.12),
                            Math.min(1, acc.b * 0.90 + 0.22),
                            1.0
                        );
                        const maxH = h * 0.88;
                        const mode = echoSpecBox.vizMode;

                        if (mode === "wave") {
                            const grad = ctx.createLinearGradient(0, h - maxH, 0, h);
                            grad.addColorStop(0.0, Qt.rgba(acc.r, acc.g, acc.b, 0.45));
                            grad.addColorStop(0.55, Qt.rgba(acc2.r, acc2.g, acc2.b, 0.22));
                            grad.addColorStop(1.0, Qt.rgba(acc.r, acc.g, acc.b, 0.04));

                            const step = w / (n - 1);
                            ctx.beginPath();
                            ctx.moveTo(0, h);
                            let px = 0, py = h - vals[0] * maxH;
                            ctx.lineTo(px, py);
                            for (let i = 1; i < n; i++) {
                                const x = i * step, y = h - vals[i] * maxH;
                                ctx.quadraticCurveTo(px, py, (px + x) * 0.5, (py + y) * 0.5);
                                px = x; py = y;
                            }
                            ctx.lineTo(w, py);
                            ctx.lineTo(w, h);
                            ctx.closePath();
                            ctx.fillStyle = grad;
                            ctx.fill();

                            ctx.beginPath();
                            px = 0; py = h - vals[0] * maxH;
                            ctx.moveTo(px, py);
                            for (let i = 1; i < n; i++) {
                                const x = i * step, y = h - vals[i] * maxH;
                                ctx.quadraticCurveTo(px, py, (px + x) * 0.5, (py + y) * 0.5);
                                px = x; py = y;
                            }
                            ctx.lineTo(w, py);
                            ctx.strokeStyle = Qt.rgba(acc2.r, acc2.g, acc2.b, 0.92);
                            ctx.lineWidth = 2.0;
                            ctx.stroke();
                        } else if (mode === "bars") {
                            const slotW = w / n;
                            const barW = Math.max(2, slotW * 0.60);
                            const rad = Math.min(barW * 0.5, 4);
                            const barGrad = ctx.createLinearGradient(0, h - maxH, 0, h);
                            barGrad.addColorStop(0.0, Qt.rgba(acc2.r, acc2.g, acc2.b, 0.92));
                            barGrad.addColorStop(1.0, Qt.rgba(acc.r, acc.g, acc.b, 0.25));
                            for (let i = 0; i < n; i++) {
                                const bh = Math.max(2, vals[i] * maxH);
                                const bx = i * slotW + (slotW - barW) * 0.5;
                                const by = h - bh;
                                ctx.fillStyle = barGrad;
                                ctx.beginPath();
                                ctx.moveTo(bx, h);
                                ctx.lineTo(bx, by + rad);
                                ctx.quadraticCurveTo(bx, by, bx + rad, by);
                                ctx.lineTo(bx + barW - rad, by);
                                ctx.quadraticCurveTo(bx + barW, by, bx + barW, by + rad);
                                ctx.lineTo(bx + barW, h);
                                ctx.closePath();
                                ctx.fill();
                                const pk = pks[i] || 0;
                                if (pk > 0.05) {
                                    ctx.fillStyle = Qt.rgba(acc2.r, acc2.g, acc2.b, 0.95);
                                    ctx.fillRect(bx, Math.max(2, h - pk * maxH - 3), barW, 2);
                                }
                            }
                        } else {
                            // Centered butterfly mirrored spectrum
                            const half = Math.floor(n / 2);
                            const ordered = [];
                            for (let i = half - 1; i >= 0; i--) ordered.push(vals[i]);
                            for (let i = 0; i < half; i++) ordered.push(vals[i]);
                            const count = ordered.length;
                            const slotW = w / count;
                            const barW = Math.max(2, slotW * 0.56);
                            const midY = h * 0.50;
                            const halfMax = h * 0.44;
                            ctx.fillStyle = Qt.rgba(acc2.r, acc2.g, acc2.b, 0.35);
                            ctx.fillRect(0, midY - 0.5, w, 1);
                            const mGrad = ctx.createLinearGradient(0, midY - halfMax, 0, midY + halfMax);
                            mGrad.addColorStop(0.0, Qt.rgba(acc2.r, acc2.g, acc2.b, 0.92));
                            mGrad.addColorStop(0.5, Qt.rgba(acc.r, acc.g, acc.b, 0.85));
                            mGrad.addColorStop(1.0, Qt.rgba(acc2.r, acc2.g, acc2.b, 0.35));
                            ctx.fillStyle = mGrad;
                            for (let i = 0; i < count; i++) {
                                const span = Math.max(2, ordered[i] * halfMax);
                                const bx = i * slotW + (slotW - barW) * 0.5;
                                ctx.fillRect(bx, midY - span, barW, span * 1.72);
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        const order = ["wave", "bars", "mirror"];
                        const next = order[(order.indexOf(echoSpecBox.vizMode) + 1) % order.length];
                        backend.setVisualizerMode(next);
                    }
                }
            }
        }
    }
}
