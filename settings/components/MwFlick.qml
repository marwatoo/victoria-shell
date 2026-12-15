import QtQuick

// A vertical Flickable with smooth mouse-wheel and touchpad scrolling.
// Qt's own wheel handling moves the content in hard jumps; here every wheel notch (or touchpad movement) only changes
// a GOAL, and the content glides to it with an ease-out curve. Notches that arrive while it glides add up, so fast
// scrolling still feels continuous. Touch dragging and the keyboard work as usual (they stop the glide).
//
//   scrollTo(y)             glide to y
//   ensureVisible(y, h)     scroll just enough to show the range y .. y + h (used by the sidebar for the selected page)
Flickable {
    id: f

    property real wheelStep: 96         // pixels per wheel notch
    property int smoothMs: 240          // glide time for a mouse wheel
    property real goal: 0               // where the glide ends

    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    maximumFlickVelocity: 3200
    flickDeceleration: 4200

    function maxY() { return Math.max(0, contentHeight - height); }
    function clampY(y) { return Math.max(0, Math.min(maxY(), y)); }

    function scrollTo(y, ms) {
        const to = clampY(y);
        goal = to;
        if (Math.abs(to - contentY) < 0.5) { anim.stop(); return; }
        anim.stop();
        anim.from = contentY;
        anim.to = to;
        anim.duration = ms === undefined ? smoothMs : ms;
        anim.start();
    }

    function ensureVisible(y, h, pad) {
        const p = pad === undefined ? 12 : pad;
        const top = anim.running ? goal : contentY;
        if (y - p < top) scrollTo(y - p);
        else if (y + h + p > top + height) scrollTo(y + h + p - height);
    }

    NumberAnimation { id: anim; target: f; property: "contentY"; easing.type: Easing.OutCubic }

    // a drag or a flick started by touch takes over from the glide
    onMovementStarted: anim.stop()

    WheelHandler {
        parent: f
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const precise = event.pixelDelta.y !== 0;
            const d = precise ? -event.pixelDelta.y : -event.angleDelta.y / 120 * f.wheelStep;
            const base = anim.running ? f.goal : f.contentY;
            f.scrollTo(base + d, precise ? 110 : f.smoothMs);
        }
    }
}
