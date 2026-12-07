import QtQuick
import "../../config"

// Glowing media wave: a few translucent, overlapping humps that rise from the bottom edge and swell
// toward the middle. Tinted from the cover art (tones), it drifts while playing and settles low when paused.
Canvas {
    id: root
    property var tones: []                  // colours, front to back
    property bool live: false               // animate (playing and on screen)
    property real amp: 0.85                 // peak height as a share of the canvas height
    property real level: live ? 1 : 0.35
    Behavior on level { NumberAnimation { duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] } }
    property real t: 0

    onLevelChanged: requestPaint()
    onTonesChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    // ~30 fps only while live; the canvas is small, so this stays cheap
    Timer {
        interval: 33; repeat: true
        running: root.live && root.visible
        onTriggered: { root.t += 0.033; root.requestPaint(); }
    }

    function css(c, a) {
        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")";
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const w = width, h = height, n = tones.length;
        if (w <= 0 || h <= 0 || n === 0) return;
        for (let i = n - 1; i >= 0; i--) {
            const c = tones[i];
            // each layer: its own centre, width, ripple and drift speed, so the crests never line up
            const cx = 0.5 + (i - (n - 1) / 2) * 0.13 + 0.06 * Math.sin(t * (0.35 + 0.1 * i) + i * 2.1);
            const sig = 0.2 + 0.05 * ((i * 7) % 3);
            const freq = 2.2 + 0.9 * i;
            const speed = 1.1 + 0.45 * i;
            const peak = h * amp * level * (1 - 0.12 * i);
            const g = ctx.createLinearGradient(0, h - peak, 0, h);
            g.addColorStop(0, css(c, 0.78));
            g.addColorStop(1, css(c, 0.32));
            ctx.fillStyle = g;
            ctx.shadowColor = css(c, 0.55);
            ctx.shadowBlur = 6;
            ctx.beginPath();
            ctx.moveTo(0, h);
            for (let x = 0; x <= w + 2; x += 3) {
                const u = Math.min(1, x / w);
                const env = Math.exp(-Math.pow((u - cx) / sig, 2)) * Math.pow(Math.sin(Math.PI * u), 0.7);
                const osc = 0.62 + 0.38 * Math.sin(u * freq * 6.283 + t * speed + i * 1.7);
                ctx.lineTo(x, h - peak * env * osc);
            }
            ctx.lineTo(w, h);
            ctx.closePath();
            ctx.fill();
        }
    }
}
