import QtQuick
import "../../config"
import "../../services"

// Glowing media wave: a few translucent, overlapping humps that rise from the bottom edge.
// Tinted from the cover art (tones). While playing it follows the music's spectrum (CavaService: bass in the
// middle, highs toward the edges, back layers trailing the front one); paused, it settles into low resting humps.
// Without cava it falls back to a synthetic drift.
Canvas {
    id: root
    property var tones: []                  // colours, front to back
    property bool live: false               // animate (playing and on screen)
    property real amp: 0.85                 // peak height as a share of the canvas height
    property real level: live ? 1 : 0.35
    Behavior on level { NumberAnimation { duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] } }
    // 0 = synthetic shape, 1 = spectrum: blends in once cava sends data, back out on pause
    property real react: live && CavaService.ready ? 1 : 0
    Behavior on react { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
    property real t: 0

    onLevelChanged: requestPaint()
    onReactChanged: requestPaint()
    onTonesChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    // keep cava running only while this wave is playing and on screen
    property bool listening: false
    function sync() {
        const want = live && visible;
        if (want === listening) return;
        listening = want;
        CavaService.clients += want ? 1 : -1;
    }
    onLiveChanged: sync()
    onVisibleChanged: sync()
    Component.onCompleted: sync()
    Component.onDestruction: if (listening) CavaService.clients--

    Connections {
        target: CavaService
        enabled: root.listening
        function onFrame() { root.requestPaint(); }
    }

    // synthetic drift (~30 fps) only until the spectrum has fully taken over
    Timer {
        interval: 33; repeat: true
        running: root.live && root.visible && root.react < 1
        onTriggered: { root.t += 0.033; root.requestPaint(); }
    }

    // smooth (Catmull-Rom) reading of the bars at u in 0..1
    function spec(b, u) {
        const n = b.length;
        if (n < 2) return n ? b[0] : 0;
        const p = Math.max(0, Math.min(1, u)) * (n - 1), k = Math.min(n - 2, Math.floor(p)), f = p - k;
        const p0 = b[Math.max(0, k - 1)], p1 = b[k], p2 = b[k + 1], p3 = b[Math.min(n - 1, k + 2)];
        const v = 0.5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f * f * f);
        return Math.max(0, Math.min(1, v));
    }

    function css(c, a) {
        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")";
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const w = width, h = height, n = tones.length;
        if (w <= 0 || h <= 0 || n === 0) return;
        const frames = CavaService.frames, r = frames.length ? react : 0;
        for (let i = n - 1; i >= 0; i--) {
            const c = tones[i];
            // each layer: its own centre, width, ripple and drift speed, so the crests never line up
            const cx = 0.5 + (i - (n - 1) / 2) * 0.13 + 0.06 * Math.sin(t * (0.35 + 0.1 * i) + i * 2.1);
            const sig = 0.2 + 0.05 * ((i * 7) % 3);
            const freq = 2.2 + 0.9 * i;
            const speed = 1.1 + 0.45 * i;
            const peak = h * amp * level * (1 - 0.12 * i);
            const bars = r > 0 ? frames[Math.min(frames.length - 1, 2 * i)] : [];   // back layers lag behind
            const shift = (i - (n - 1) / 2) * 0.04;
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
                const taper = Math.pow(Math.sin(Math.PI * u), 0.7);
                const synth = Math.exp(-Math.pow((u - cx) / sig, 2)) * (0.62 + 0.38 * Math.sin(u * freq * 6.283 + t * speed + i * 1.7));
                const audio = r > 0 ? 0.06 + 0.94 * Math.pow(spec(bars, u + shift), 0.7) : 0;
                ctx.lineTo(x, h - peak * taper * ((1 - r) * synth + r * audio));
            }
            ctx.lineTo(w, h);
            ctx.closePath();
            ctx.fill();
        }
    }
}
