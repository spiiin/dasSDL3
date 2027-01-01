options gen2
require dassdl3/sdl3_gestures
require math
require dastest/testing_boost public

def finger(kind : uint; time : uint64; id : uint64; x, y : float;
           device : uint64 = 7ul; window : uint = 42u) : SdlEvent {
    let value = TouchFingerEvent(timestamp = time, window_id = window,
        touch_id = device, finger_id = id, position = float2(x, y))
    if (kind == SDL_EVENT_FINGER_DOWN) {
        return <- SdlEvent(finger_down = value)
    }
    if (kind == SDL_EVENT_FINGER_UP) {
        return <- SdlEvent(finger_up = value)
    }
    if (kind == SDL_EVENT_FINGER_CANCELED) {
        return <- SdlEvent(finger_canceled = value)
    }
    return <- SdlEvent(finger_motion = value)
}

def replay(var state : GestureRecognizer; events : array<SdlEvent>;
           var output : array<Gesture>) {
    for (event in events) {
        state |> recognize_gestures(event, float2(1000.0, 500.0), output)
    }
}

[test]
def taps_and_deadlines(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let events <- [
        <- finger(SDL_EVENT_FINGER_DOWN, 1000000000ul,
        1ul, 0.1, 0.2),
        <- finger(SDL_EVENT_FINGER_UP, 1100000000ul,
        1ul, 0.103, 0.204)
    ]
    replay(state, events, output)
    t |> success(length(output) == 1)
    t |> success(output[0].kind == GestureKind.tap)
    t |> success(length(output[0].position - float2(103.0, 102.0)) < 0.001)
    t |> success(output[0].source == GestureSource.finger)
    t |> success(gesture_deadline(state) == 0ul)
    clear(output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        2000000000ul, 2ul, 0.2, 0.2), float2(1000.0, 500.0), output)
    t |> success(gesture_deadline(state) == 2500000000ul)
    state |> advance_gestures(2499999999ul, output)
    t |> success(empty(output))
    state |> advance_gestures(2500000000ul, output)
    state |> advance_gestures(2600000000ul, output)
    t |> success(length(output) == 1)
    t |> success(output[0].kind == GestureKind.long_press)
    t |> success(output[0].phase == GesturePhase.begin)
    t |> success(gesture_deadline(state) == 0ul)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        2700000000ul, 2ul, 0.2, 0.2), float2(1000.0, 500.0), output)
    t |> success(length(output) == 2)
    t |> success(output[1].kind == GestureKind.long_press)
    t |> success(output[1].phase == GesturePhase.end)
}

[test]
def swipes_and_flings(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let events <- [
        <- finger(SDL_EVENT_FINGER_DOWN, 1000000000ul,
        1ul, 0.1, 0.2),
        <- finger(SDL_EVENT_FINGER_MOTION, 1020000000ul,
        1ul, 0.12, 0.2),
        <- finger(SDL_EVENT_FINGER_MOTION, 1040000000ul,
        1ul, 0.14, 0.2),
        <- finger(SDL_EVENT_FINGER_UP, 1050000000ul,
        1ul, 0.14, 0.2)
    ]
    replay(state, events, output)
    t |> success(length(output) == 4)
    t |> success(output[0].kind == GestureKind.swipe)
    t |> success(output[0].phase == GesturePhase.begin)
    t |> success(output[1].phase == GesturePhase.update)
    t |> success(output[2].phase == GesturePhase.end)
    t |> success(output[2].delta == float2(40.0, 0.0))
    t |> success(output[3].kind == GestureKind.fling)
    t |> success(abs(output[3].velocity.x - 1000.0) < 0.1)
    clear(output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        2000000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_MOTION,
        2020000000ul, 1ul, 0.15, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        2400000000ul, 1ul, 0.15, 0.2), float2(1000.0, 500.0), output)
    t |> success(length(output) == 2)
    t |> success(output[1].kind == GestureKind.swipe)
    t |> success(output[1].velocity == float2(0.0))
}

struct Sampled {
    after : uint64
    x : float
}

// The velocity a finger lifts at, its first sample the press and its last
// the release, each at its time in microseconds after the press.
def lifted_at(t : T?; samples : array<Sampled>) : float {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    for (index, sample in count(), samples) {
        let kind = (index == 0 ? SDL_EVENT_FINGER_DOWN
            : index == length(samples) - 1 ? SDL_EVENT_FINGER_UP
            : SDL_EVENT_FINGER_MOTION)
        state |> recognize_gestures(finger(kind,
            1000000000ul + sample.after * 1000ul, 1ul, sample.x / 1000.0, 0.2),
            float2(1000.0, 500.0), output)
    }
    if (empty(output)) {
        t |> success(false, "the finger made no gesture")
        return 0.0
    }
    return output[length(output) - 1].velocity.x
}

[test]
def velocity_outlasts_a_stray_sample(t : T?) {
    // Two units a millisecond, stopping at 212.
    t |> run("the last sample behind a predicted one") <| @(t : T?) {
        let speed = lifted_at(t, [Sampled(after = 0ul, x = 100.0),
            Sampled(after = 14000ul, x = 144.0),
            Sampled(after = 31000ul, x = 178.0),
            Sampled(after = 48000ul, x = 213.0),
            Sampled(after = 65000ul, x = 212.0),
            Sampled(after = 66000ul, x = 212.0)])
        t |> success(speed > 1300.0 && speed < 2000.0, "{speed}")
    }
    t |> run("the last of few samples behind a predicted one") <| @(t : T?) {
        let speed = lifted_at(t, [Sampled(after = 0ul, x = 100.0),
            Sampled(after = 30000ul, x = 219.0),
            Sampled(after = 75000ul, x = 212.0),
            Sampled(after = 76000ul, x = 212.0)])
        t |> success(speed > 1400.0 && speed < 2000.0, "{speed}")
    }
    t |> run("two samples bunched together") <| @(t : T?) {
        let speed = lifted_at(t, [Sampled(after = 0ul, x = 100.0),
            Sampled(after = 20000ul, x = 140.0),
            Sampled(after = 40000ul, x = 180.0),
            Sampled(after = 58000ul, x = 216.0),
            Sampled(after = 58500ul, x = 220.0),
            Sampled(after = 59000ul, x = 220.0)])
        t |> success(speed > 1900.0 && speed < 2100.0, "{speed}")
    }
    t |> run("no sample but the last within 40 ms") <| @(t : T?) {
        let speed = lifted_at(t, [Sampled(after = 0ul, x = 100.0),
            Sampled(after = 60000ul, x = 220.0),
            Sampled(after = 61000ul, x = 220.0)])
        t |> success(abs(speed - 2000.0) < 0.1, "{speed}")
    }
    t |> run("speeding up") <| @(t : T?) {
        let speed = lifted_at(t, [Sampled(after = 0ul, x = 100.0),
            Sampled(after = 50000ul, x = 110.0),
            Sampled(after = 70000ul, x = 150.0),
            Sampled(after = 90000ul, x = 190.0),
            Sampled(after = 91000ul, x = 190.0)])
        t |> success(abs(speed - 2000.0) < 0.1, "{speed}")
    }
    t |> run("more samples than are kept") <| @(t : T?) {
        var samples <- [for (at in 0..100);
            Sampled(after = uint64(at) * 1000ul, x = 100.0 + float(at) * 2.0)]
        let speed = lifted_at(t, samples)
        t |> success(abs(speed - 2000.0) < 0.1, "{speed}")
    }
}

def held_drag(t : T?; events : array<SdlEvent>; source : GestureSource) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    replay(state, events, output)
    t |> strictEqual(length(output), 4)
    let phases = [GesturePhase.begin, GesturePhase.update,
        GesturePhase.update, GesturePhase.end]
    let times = [1500000000ul, 1600000000ul, 1610000000ul, 1620000000ul]
    let start = float2(100.0)
    let places = [start, float2(120.0, 100.0), float2(150.0, 100.0),
        float2(150.0, 100.0)]
    for (gesture, phase, time, place in output, phases, times, places) {
        t |> equal(gesture.kind, GestureKind.long_press)
        t |> equal(gesture.phase, phase)
        t |> equal(gesture.source, source)
        t |> equal(gesture.timestamp, time)
        t |> success(length(gesture.position - place) < 0.001)
        t |> success(length(gesture.delta - place + start) < 0.001)
    }
    t |> success(abs(output[2].velocity.x - 3000.0) < 0.1)
}

[test]
def long_presses_report_motion(t : T?) {
    let fingers <- [
        <- finger(SDL_EVENT_FINGER_DOWN, 1000000000ul, 1ul, 0.1, 0.2),
        <- finger(SDL_EVENT_FINGER_MOTION, 1600000000ul, 1ul, 0.12, 0.2),
        <- finger(SDL_EVENT_FINGER_MOTION, 1610000000ul, 1ul, 0.15, 0.2),
        <- finger(SDL_EVENT_FINGER_UP, 1620000000ul, 1ul, 0.15, 0.2)
    ]
    held_drag(t, fingers, GestureSource.finger)
    let button = MouseButtonEvent(timestamp = 1000000000ul,
        window_id = 42u, which = 3u, button = uint8(SDL_BUTTON_LEFT),
        position = float2(100.0))
    var released = button
    released.timestamp = 1620000000ul
    released.position = float2(150.0, 100.0)
    let mice <- [
        <- SdlEvent(mouse_button_down = button),
        <- SdlEvent(mouse_motion = MouseMotionEvent(timestamp = 1600000000ul,
            window_id = 42u, which = 3u, buttons = SDL_BUTTON_LMASK,
            position = float2(120.0, 100.0))),
        <- SdlEvent(mouse_motion = MouseMotionEvent(timestamp = 1610000000ul,
            window_id = 42u, which = 3u, buttons = SDL_BUTTON_LMASK,
            position = float2(150.0, 100.0))),
        <- SdlEvent(mouse_button_up = released)
    ]
    held_drag(t, mice, GestureSource.mouse)
    let pen = PenTouchEvent(timestamp = 1000000000ul, window_id = 42u,
        which = 8u, position = float2(100.0))
    var lifted = pen
    lifted.timestamp = 1620000000ul
    lifted.position = float2(150.0, 100.0)
    let pens <- [
        <- SdlEvent(pen_down = pen),
        <- SdlEvent(pen_motion = PenMotionEvent(timestamp = 1600000000ul,
            window_id = 42u, which = 8u, position = float2(120.0, 100.0))),
        <- SdlEvent(pen_motion = PenMotionEvent(timestamp = 1610000000ul,
            window_id = 42u, which = 8u, position = float2(150.0, 100.0))),
        <- SdlEvent(pen_up = lifted)
    ]
    held_drag(t, pens, GestureSource.pen)
}

[test]
def finger_pinches(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let events <- [
        <- finger(SDL_EVENT_FINGER_DOWN, 1000000000ul,
        1ul, 0.1, 0.2),
        <- finger(SDL_EVENT_FINGER_DOWN, 1010000000ul,
        2ul, 0.2, 0.2),
        <- finger(SDL_EVENT_FINGER_MOTION, 1020000000ul,
        2ul, 0.3, 0.2),
        <- finger(SDL_EVENT_FINGER_UP, 1030000000ul,
        2ul, 0.3, 0.2),
        <- finger(SDL_EVENT_FINGER_UP, 1040000000ul,
        1ul, 0.1, 0.2)
    ]
    replay(state, events, output)
    t |> success(length(output) == 3)
    t |> success(output[0].kind == GestureKind.pinch)
    t |> success(output[0].phase == GesturePhase.begin)
    t |> success(output[1].phase == GesturePhase.update)
    t |> success(abs(output[1].scale - 2.0) < 0.001)
    t |> success(output[1].position == float2(200.0, 100.0))
    t |> success(output[2].phase == GesturePhase.end)
    t |> success(gesture_deadline(state) == 0ul)
}

[test]
def pointer_and_key_taps(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let button = MouseButtonEvent(timestamp = 1000000000ul,
        window_id = 42u, which = 3u, button = uint8(SDL_BUTTON_LEFT),
        position = float2(10.0, 20.0))
    state |> recognize_gestures(SdlEvent(mouse_button_down = button),
        float2(1000.0, 500.0), output)
    var released = button
    released.timestamp += 100000000ul
    state |> recognize_gestures(SdlEvent(mouse_button_up = released),
        float2(1000.0, 500.0), output)
    t |> success(length(output) == 1 && output[0].source == GestureSource.mouse)
    let pen = PenTouchEvent(timestamp = 2000000000ul, window_id = 42u,
        which = 8u, position = float2(30.0, 40.0))
    state |> recognize_gestures(SdlEvent(pen_down = pen),
        float2(1000.0, 500.0), output)
    var pen_up = pen
    pen_up.timestamp += 100000000ul
    state |> recognize_gestures(SdlEvent(pen_up = pen_up),
        float2(1000.0, 500.0), output)
    t |> success(length(output) == 2 && output[1].source == GestureSource.pen)
    let key = KeyEvent(timestamp = 3000000000ul, window_id = 42u,
        which = 4u, keycode = SDLK_SPACE)
    state |> recognize_gestures(SdlEvent(key_down = key),
        float2(1000.0, 500.0), output)
    var key_up = key
    key_up.timestamp += 100000000ul
    state |> recognize_gestures(SdlEvent(key_up = key_up),
        float2(1000.0, 500.0), output)
    t |> success(length(output) == 3 && output[2].source == GestureSource.key)
}

[test]
def cancellation_and_duplicates(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1000000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_CANCELED,
        1100000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> advance_gestures(2000000000ul, output)
    t |> success(empty(output))
    let button = MouseButtonEvent(timestamp = 2100000000ul,
        window_id = 42u, which = SDL_TOUCH_MOUSEID,
        button = uint8(SDL_BUTTON_LEFT))
    state |> recognize_gestures(SdlEvent(mouse_button_down = button),
        float2(1000.0, 500.0), output)
    state |> recognize_gestures(SdlEvent(mouse_button_up = button),
        float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        2200000000ul, 2ul, 0.1, 0.2, SDL_MOUSE_TOUCHID),
        float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        2300000000ul, 2ul, 0.1, 0.2, SDL_MOUSE_TOUCHID),
        float2(1000.0, 500.0), output)
    t |> success(empty(output) && gesture_deadline(state) == 0ul)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        2400000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_MOTION,
        2420000000ul, 1ul, 0.2, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(SdlEvent(window = WindowEvent(
        timestamp = 2430000000ul, window_id = 42u,
        event_type = SDL_EVENT_WINDOW_FOCUS_LOST)),
        float2(1000.0, 500.0), output)
    t |> success(length(output) == 2)
    t |> success(output[1].phase == GesturePhase.cancel)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        2440000000ul, 1ul, 0.2, 0.2), float2(1000.0, 500.0), output)
    t |> success(length(output) == 2)
}

[test]
def native_pinches(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let orphan = PinchEvent(timestamp = 900000000ul, window_id = 42u,
        scale = 3.0)
    state |> recognize_gestures(SdlEvent(pinch_update = orphan), float2(1.0), output)
    state |> recognize_gestures(SdlEvent(pinch_end = orphan), float2(1.0), output)
    t |> success(empty(output))
    let begin = PinchEvent(timestamp = 1000000000ul, window_id = 42u,
        scale = 1.0)
    state |> recognize_gestures(SdlEvent(pinch_begin = begin), float2(1.0), output)
    state |> recognize_gestures(SdlEvent(pinch_begin = begin), float2(1.0), output)
    let update = PinchEvent(timestamp = 1010000000ul, window_id = 42u,
        scale = 1.5)
    state |> recognize_gestures(SdlEvent(pinch_update = update), float2(1.0), output)
    let next = PinchEvent(timestamp = 1020000000ul, window_id = 42u,
        scale = 2.0)
    state |> recognize_gestures(SdlEvent(pinch_update = next), float2(1.0), output)
    let end = PinchEvent(timestamp = 1030000000ul, window_id = 42u,
        scale = 1.0)
    state |> recognize_gestures(SdlEvent(pinch_end = end), float2(1.0), output)
    t |> success(length(output) == 4)
    t |> success(output[0].source == GestureSource.trackpad)
    t |> success(output[1].scale == 1.5 && output[2].scale == 3.0)
    t |> success(output[3].scale == 3.0 && output[3].phase == GesturePhase.end)
    clear(output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        2000000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    let duplicate = PinchEvent(timestamp = 2010000000ul, window_id = 42u,
        scale = 1.0)
    state |> recognize_gestures(SdlEvent(pinch_begin = duplicate), float2(1.0), output)
    t |> success(empty(output))
    state |> cancel_gestures(2020000000ul, output)
    let restarted = PinchEvent(timestamp = 2030000000ul, window_id = 42u,
        scale = 1.0)
    state |> recognize_gestures(SdlEvent(pinch_begin = restarted), float2(1.0), output)
    state |> cancel_gestures(2040000000ul, output)
    t |> success(length(output) == 2 && output[1].phase == GesturePhase.cancel)
}

[test]
def window_device_and_timestamp_isolation(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1000000000ul, 1ul, 0.1, 0.2, 7ul, 43u),
        float2(1000.0, 500.0), output)
    t |> success(gesture_deadline(state) == 0ul)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1000000000ul, 1ul, 0.1, 0.2), float2(0.0), output)
    t |> success(gesture_deadline(state) == 0ul)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        1000000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1100000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1110000000ul, 1ul, 0.8, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        1000000000ul, 1ul, 0.9, 0.2), float2(1000.0, 500.0), output)
    state |> advance_gestures(1000000000ul, output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1120000000ul, 1ul, 0.3, 0.2, 8ul),
        float2(1000.0, 500.0), output)
    t |> success(empty(output))
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        1130000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        1140000000ul, 1ul, 0.3, 0.2, 8ul),
        float2(1000.0, 500.0), output)
    t |> success(length(output) == 2)
    t |> success(output[0].device == 7ul && output[1].device == 8ul)
    t |> success(output[0].kind == GestureKind.tap && output[1].kind == GestureKind.tap)
}

[test]
def swipe_and_hold_cancellation(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1000000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_MOTION,
        1010000000ul, 1ul, 0.2, 0.2), float2(1000.0, 500.0), output)
    t |> success(gesture_deadline(state) == 0ul)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_CANCELED,
        1020000000ul, 1ul, 0.2, 0.2), float2(1000.0, 500.0), output)
    t |> success(length(output) == 2 && output[1].phase == GesturePhase.cancel)
    clear(output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        2000000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        2600000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    t |> success(length(output) == 2 && output[0].kind == GestureKind.long_press)
    t |> success(output[0].timestamp == 2500000000ul)
    clear(output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        3000000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> advance_gestures(3500000000ul, output)
    state |> cancel_gestures(3400000000ul, output)
    t |> success(length(output) == 2 && output[1].kind == GestureKind.long_press)
    t |> success(output[1].phase == GesturePhase.cancel)
    t |> success(output[1].timestamp == 3500000000ul)
}

[test]
def mouse_and_pen_swipes(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let mouse = MouseButtonEvent(timestamp = 1000000000ul,
        window_id = 42u, which = 3u, button = uint8(SDL_BUTTON_LEFT),
        position = float2(10.0, 20.0))
    state |> recognize_gestures(SdlEvent(mouse_button_down = mouse), float2(1.0), output)
    let motion = MouseMotionEvent(timestamp = 1010000000ul,
        window_id = 42u, which = 3u, buttons = SDL_BUTTON_LMASK,
        position = float2(30.0, 20.0))
    state |> recognize_gestures(SdlEvent(mouse_motion = motion), float2(1.0), output)
    var up = mouse
    up.timestamp = 1020000000ul
    up.position = motion.position
    state |> recognize_gestures(SdlEvent(mouse_button_up = up), float2(1.0), output)
    t |> success(length(output) == 3 && output[2].kind == GestureKind.fling)
    t |> success(output[0].source == GestureSource.mouse)
    clear(output)
    let pen = PenTouchEvent(timestamp = 2000000000ul, window_id = 42u,
        which = 8u, position = float2(30.0, 40.0))
    state |> recognize_gestures(SdlEvent(pen_down = pen), float2(1.0), output)
    let moved = PenMotionEvent(timestamp = 2010000000ul, window_id = 42u,
        which = 8u, position = float2(30.0, 60.0))
    state |> recognize_gestures(SdlEvent(pen_motion = moved), float2(1.0), output)
    let out = PenProximityEvent(timestamp = 2020000000ul, window_id = 42u,
        which = 8u)
    state |> recognize_gestures(SdlEvent(pen_proximity_out = out), float2(1.0), output)
    t |> success(length(output) == 2 && output[1].phase == GesturePhase.cancel)
    t |> success(output[0].source == GestureSource.pen)
}

[test]
def native_to_finger_handoff(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let begin = PinchEvent(timestamp = 1000000000ul, window_id = 42u,
        scale = 1.0)
    state |> recognize_gestures(SdlEvent(pinch_begin = begin), float2(1.0), output)
    let update = PinchEvent(timestamp = 1010000000ul, window_id = 42u,
        scale = 2.0)
    state |> recognize_gestures(SdlEvent(pinch_update = update), float2(1.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1020000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    t |> success(length(output) == 3 && output[2].phase == GesturePhase.cancel)
    let end = PinchEvent(timestamp = 1030000000ul, window_id = 42u)
    state |> recognize_gestures(SdlEvent(pinch_end = end), float2(1.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        1040000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    clear(output)
    let next = PinchEvent(timestamp = 1050000000ul, window_id = 42u,
        scale = 1.0)
    state |> recognize_gestures(SdlEvent(pinch_begin = next), float2(1.0), output)
    let moved = PinchEvent(timestamp = 1060000000ul, window_id = 42u,
        scale = 1.5)
    state |> recognize_gestures(SdlEvent(pinch_update = moved), float2(1.0), output)
    t |> success(length(output) == 2 && output[1].scale == 1.5)
}

[test]
def stale_cursors_and_keyboard_positions(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let mouse = MouseMotionEvent(timestamp = 2000000000ul,
        window_id = 42u, which = 3u, position = float2(100.0))
    state |> recognize_gestures(SdlEvent(mouse_motion = mouse), float2(1.0), output)
    var stale = mouse
    stale.timestamp = 1000000000ul
    stale.position = float2(900.0)
    state |> recognize_gestures(SdlEvent(mouse_motion = stale), float2(1.0), output)
    let button = MouseButtonEvent(timestamp = 1000000000ul,
        window_id = 42u, which = 3u, button = uint8(SDL_BUTTON_LEFT),
        position = float2(800.0))
    state |> recognize_gestures(SdlEvent(mouse_button_down = button), float2(1.0), output)
    let pen = PenTouchEvent(timestamp = 1000000000ul, window_id = 42u,
        which = 8u, position = float2(700.0))
    state |> recognize_gestures(SdlEvent(pen_down = pen), float2(1.0), output)
    let pen_motion = PenMotionEvent(timestamp = 1000000000ul, window_id = 42u,
        which = 8u, position = float2(600.0))
    state |> recognize_gestures(SdlEvent(pen_motion = pen_motion), float2(1.0), output)
    t |> equal(state.cursor, float2(100.0))
    t |> equal(gesture_deadline(state), 0ul)
    let down = KeyEvent(timestamp = 3000000000ul, window_id = 42u,
        keycode = SDLK_SPACE)
    state |> recognize_gestures(SdlEvent(key_down = down), float2(1.0), output)
    let moved = MouseMotionEvent(timestamp = 3010000000ul,
        window_id = 42u, which = 3u, position = float2(200.0))
    state |> recognize_gestures(SdlEvent(mouse_motion = moved), float2(1.0), output)
    var up = down
    up.timestamp = 3100000000ul
    state |> recognize_gestures(SdlEvent(key_up = up), float2(1.0), output)
    t |> success(length(output) == 1 && output[0].kind == GestureKind.tap)
    t |> success(output[0].position == float2(100.0))
}

[test]
def pen_cancellation_keeps_its_own_position(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let pen = PenTouchEvent(timestamp = 1000000000ul, window_id = 42u,
        which = 8u, position = float2(10.0))
    state |> recognize_gestures(SdlEvent(pen_down = pen), float2(1.0), output)
    let motion = PenMotionEvent(timestamp = 1010000000ul, window_id = 42u,
        which = 8u, position = float2(30.0, 10.0))
    state |> recognize_gestures(SdlEvent(pen_motion = motion), float2(1.0), output)
    let mouse = MouseMotionEvent(timestamp = 1020000000ul,
        window_id = 42u, which = 3u, position = float2(500.0))
    state |> recognize_gestures(SdlEvent(mouse_motion = mouse), float2(1.0), output)
    let out = PenProximityEvent(timestamp = 1030000000ul, window_id = 42u,
        which = 8u)
    state |> recognize_gestures(SdlEvent(pen_proximity_out = out), float2(1.0), output)
    t |> success(length(output) == 2 && output[1].phase == GesturePhase.cancel)
    t |> success(output[1].position == float2(30.0, 10.0))
    t |> success(output[1].delta == float2(20.0, 0.0))
}

[test]
def unassigned_native_pinches(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var other = GestureRecognizer(window_id = 43u)
    var output : array<Gesture>
    var ignored : array<Gesture>
    let begin = PinchEvent(timestamp = 1000000000ul, scale = 1.0)
    state |> recognize_gestures(SdlEvent(pinch_begin = begin), float2(1.0), output)
    t |> success(empty(output))
    state |> recognize_gestures(SdlEvent(pinch_begin = begin), float2(1.0), output, 42u)
    other |> recognize_gestures(SdlEvent(pinch_begin = begin), float2(1.0), ignored, 42u)
    let update = PinchEvent(timestamp = 1010000000ul, scale = 1.5)
    state |> recognize_gestures(SdlEvent(pinch_update = update), float2(1.0), output, 42u)
    other |> recognize_gestures(SdlEvent(pinch_update = update), float2(1.0), ignored, 42u)
    let end = PinchEvent(timestamp = 1020000000ul)
    state |> recognize_gestures(SdlEvent(pinch_end = end), float2(1.0), output, 42u)
    other |> recognize_gestures(SdlEvent(pinch_end = end), float2(1.0), ignored, 42u)
    t |> strictEqual(length(output), 3)
    t |> success(output[1].scale == 1.5 && output[1].window_id == 42u)
    t |> success(empty(ignored))
}

[test]
def keyboard_timing_and_repeats(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1000000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    let arrow = KeyEvent(timestamp = 1600000000ul, window_id = 42u,
        keycode = SDLK_RIGHT)
    state |> recognize_gestures(SdlEvent(key_down = arrow), float2(1.0), output)
    t |> strictEqual(length(output), 2)
    t |> success(output[0].kind == GestureKind.long_press)
    t |> success(output[1].delta == float2(40.0, 0.0))
    var repeated = arrow
    repeated.repeat = true
    state |> recognize_gestures(SdlEvent(key_down = repeated), float2(1.0), output)
    var stale = arrow
    stale.timestamp = 900000000ul
    state |> recognize_gestures(SdlEvent(key_down = stale), float2(1.0), output)
    t |> success(length(output) == 2)
    let escape = KeyEvent(timestamp = 1700000000ul, window_id = 42u,
        keycode = SDLK_ESCAPE)
    state |> recognize_gestures(SdlEvent(key_down = escape), float2(1.0), output)
    t |> success(length(output) == 3 && output[2].phase == GesturePhase.cancel)
    t |> success(gesture_deadline(state) == 0ul)
}

[test]
def source_filters(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    for (which in [SDL_TOUCH_MOUSEID, SDL_PEN_MOUSEID]) {
        let mouse = MouseButtonEvent(timestamp = 1000000000ul,
            window_id = 42u, which = which, button = uint8(SDL_BUTTON_LEFT))
        state |> recognize_gestures(SdlEvent(mouse_button_down = mouse), float2(1.0), output)
        state |> recognize_gestures(SdlEvent(mouse_button_up = mouse), float2(1.0), output)
        let motion = MouseMotionEvent(timestamp = 1000000000ul,
            window_id = 42u, which = which, position = float2(900.0))
        state |> recognize_gestures(SdlEvent(mouse_motion = motion), float2(1.0), output)
    }
    for (device in [SDL_MOUSE_TOUCHID, SDL_PEN_TOUCHID]) {
        state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
            1000000000ul, 1ul, 0.1, 0.2, device), float2(1.0), output)
        state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
            1100000000ul, 1ul, 0.1, 0.2, device), float2(1.0), output)
    }
    for (window in [42u, 43u]) {
        let mouse = MouseButtonEvent(timestamp = 1200000000ul,
            window_id = window, which = 3u, button = uint8(SDL_BUTTON_RIGHT))
        state |> recognize_gestures(SdlEvent(mouse_button_down = mouse), float2(1.0), output)
        state |> recognize_gestures(SdlEvent(mouse_button_up = mouse), float2(1.0), output)
    }
    let pen = PenTouchEvent(timestamp = 1300000000ul,
        window_id = 43u, which = 8u, position = float2(700.0))
    state |> recognize_gestures(SdlEvent(pen_down = pen), float2(1.0), output)
    state |> recognize_gestures(SdlEvent(pen_up = pen), float2(1.0), output)
    let key = KeyEvent(timestamp = 1400000000ul, window_id = 43u,
        keycode = SDLK_RETURN)
    state |> recognize_gestures(SdlEvent(key_down = key), float2(1.0), output)
    state |> recognize_gestures(SdlEvent(key_up = key), float2(1.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        1500000000ul, 1ul, 0.1, 0.2), float2(10.0, 0.0), output)
    state |> advance_gestures(2000000000ul, output)
    t |> success(empty(output) && gesture_deadline(state) == 0ul)
    t |> equal(state.cursor, float2(0.0))
}

[test]
def keyboard_directions(t : T?) {
    var state = GestureRecognizer(window_id = 42u,
        settings = GestureSettings(key_step = 25.0))
    var output : array<Gesture>
    let keys = [SDLK_LEFT, SDLK_RIGHT, SDLK_UP, SDLK_DOWN]
    let directions = [float2(-25.0, 0.0), float2(25.0, 0.0),
        float2(0.0, -25.0), float2(0.0, 25.0)]
    for (keycode, direction in keys, directions) {
        let key = KeyEvent(timestamp = 1000000000ul, window_id = 42u,
            keycode = keycode)
        state |> recognize_gestures(SdlEvent(key_down = key), float2(1.0), output)
        t |> equal(output[length(output) - 1].delta, direction)
        state |> recognize_gestures(SdlEvent(key_up = key), float2(1.0), output)
    }
    let unrelated = KeyEvent(timestamp = 1100000000ul, window_id = 42u,
        keycode = SDLK_A)
    state |> recognize_gestures(SdlEvent(key_down = unrelated), float2(1.0), output)
    state |> recognize_gestures(SdlEvent(key_up = unrelated), float2(1.0), output)
    t |> equal(length(output), 4)
}

[test]
def window_termination(t : T?) {
    for (kind in [SDL_EVENT_WINDOW_HIDDEN, SDL_EVENT_WINDOW_CLOSE_REQUESTED,
        SDL_EVENT_QUIT]) {
        var state = GestureRecognizer(window_id = 42u)
        var output : array<Gesture>
        state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
            1000000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
        state |> advance_gestures(1500000000ul, output)
        let foreign = WindowEvent(timestamp = 1510000000ul, window_id = 43u,
            event_type = kind)
        state |> recognize_gestures(SdlEvent(window = foreign), float2(1.0), output)
        let resized = WindowEvent(timestamp = 1510000000ul, window_id = 42u,
            event_type = SDL_EVENT_WINDOW_RESIZED)
        state |> recognize_gestures(SdlEvent(window = resized), float2(1.0), output)
        t |> equal(length(output), 1)
        if (kind == SDL_EVENT_QUIT) {
            state |> recognize_gestures(SdlEvent(quit = QuitEvent(
                timestamp = 1520000000ul)), float2(1.0), output)
        } else {
            let window = WindowEvent(timestamp = 1520000000ul,
                window_id = 42u, event_type = kind)
            state |> recognize_gestures(SdlEvent(window = window), float2(1.0), output)
        }
        t |> strictEqual(length(output), 2)
        t |> equal(output[1].phase, GesturePhase.cancel)
        state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
            1530000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
        t |> equal(length(output), 2)
    }
}

[test]
def pinch_cancellation_and_extra_fingers(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    for (id in [1ul, 2ul, 3ul]) {
        state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
            1000000000ul, id, 0.1, 0.2), float2(1000.0, 500.0), output)
    }
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_MOTION,
        1010000000ul, 2ul, 0.2, 0.2), float2(1000.0, 500.0), output)
    t |> strictEqual(length(output), 2)
    t |> equal(output[1].scale, 1.0)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_MOTION,
        1020000000ul, 2ul, 0.3, 0.2), float2(1000.0, 500.0), output)
    t |> success(abs(output[2].scale - 2.0) < 0.001)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_CANCELED,
        1030000000ul, 1ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    t |> equal(output[3].phase, GesturePhase.cancel)
    for (id in [2ul, 3ul]) {
        state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
            1040000000ul, id, 0.3, 0.2), float2(1000.0, 500.0), output)
    }
    state |> advance_gestures(2000000000ul, output)
    t |> equal(length(output), 4)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_DOWN,
        2100000000ul, 4ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    state |> recognize_gestures(finger(SDL_EVENT_FINGER_UP,
        2200000000ul, 4ul, 0.1, 0.2), float2(1000.0, 500.0), output)
    t |> success(length(output) == 5 && output[4].kind == GestureKind.tap)
}

[test]
def bounded_contacts_and_equal_timestamps(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    for (which in range(17)) {
        let mouse = MouseButtonEvent(timestamp = 1000000000ul,
            window_id = 42u, which = uint(which),
            button = uint8(SDL_BUTTON_LEFT))
        state |> recognize_gestures(SdlEvent(mouse_button_down = mouse), float2(1.0), output)
    }
    for (which in range(17)) {
        let mouse = MouseButtonEvent(timestamp = 1000000000ul,
            window_id = 42u, which = uint(which),
            button = uint8(SDL_BUTTON_LEFT), position = float2(100.0, 0.0))
        state |> recognize_gestures(SdlEvent(mouse_button_up = mouse), float2(1.0), output)
    }
    t |> equal(length(output), 32)
    for (gesture in output) {
        t |> success(gesture.kind == GestureKind.swipe)
        t |> success(gesture.velocity == float2(0.0))
        t |> success(gesture.device < 16ul)
    }
    t |> equal(gesture_deadline(state), 0ul)
}

[test]
def windowless_pen_exit_matches_the_contact(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var other = GestureRecognizer(window_id = 43u)
    var output, ignored : array<Gesture>
    let pen = PenTouchEvent(timestamp = 1000000000ul, window_id = 42u,
        which = 8u, position = float2(10.0))
    state |> recognize_gestures(SdlEvent(pen_down = pen), float2(1.0), output)
    let second = PenTouchEvent(timestamp = 1000000000ul, window_id = 43u,
        which = 9u, position = float2(20.0))
    other |> recognize_gestures(SdlEvent(pen_down = second), float2(1.0), ignored)
    let motion = PenMotionEvent(timestamp = 1010000000ul, window_id = 42u,
        which = 8u, position = float2(40.0, 10.0))
    state |> recognize_gestures(SdlEvent(pen_motion = motion), float2(1.0), output)
    let foreign = PenProximityEvent(timestamp = 1020000000ul,
        window_id = 43u, which = 8u)
    state |> recognize_gestures(SdlEvent(pen_proximity_out = foreign), float2(1.0), output)
    t |> equal(length(output), 1)
    let exited = PenProximityEvent(timestamp = 1030000000ul, which = 8u)
    state |> recognize_gestures(SdlEvent(pen_proximity_out = exited), float2(1.0), output)
    other |> recognize_gestures(SdlEvent(pen_proximity_out = exited), float2(1.0), ignored)
    t |> strictEqual(length(output), 2)
    t |> equal(output[1].phase, GesturePhase.cancel)
    t |> equal(output[1].position, float2(40.0, 10.0))
    t |> equal(gesture_deadline(state), 0ul)
    t |> equal(gesture_deadline(other), 1500000000ul)
    t |> success(empty(ignored))
    state |> advance_gestures(2000000000ul, output)
    t |> equal(length(output), 2)
}

[test]
def device_removal_preserves_other_sources(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    for (which in [3u, 4u]) {
        let mouse = MouseButtonEvent(timestamp = 1000000000ul,
            window_id = 42u, which = which,
            button = uint8(SDL_BUTTON_LEFT), position = float2(10.0))
        state |> recognize_gestures(SdlEvent(mouse_button_down = mouse), float2(1.0), output)
    }
    let key = KeyEvent(timestamp = 1000000000ul, window_id = 42u,
        which = 3u, keycode = SDLK_SPACE)
    state |> recognize_gestures(SdlEvent(key_down = key), float2(1.0), output)
    let mouse_removed = MouseDeviceEvent(timestamp = 1100000000ul, which = 3u)
    state |> recognize_gestures(SdlEvent(mouse_removed = mouse_removed), float2(1.0), output)
    t |> success(empty(output))
    state |> advance_gestures(1500000000ul, output)
    t |> strictEqual(length(output), 2)
    for (gesture in output) {
        t |> success(gesture.kind == GestureKind.long_press)
        t |> success(gesture.source != GestureSource.mouse || gesture.device != 3ul)
    }
    let key_removed = KeyboardDeviceEvent(timestamp = 1600000000ul, which = 3u)
    state |> recognize_gestures(SdlEvent(keyboard_removed = key_removed), float2(1.0), output)
    t |> strictEqual(length(output), 3)
    t |> equal(output[2].source, GestureSource.key)
    t |> equal(output[2].phase, GesturePhase.cancel)
    let other_removed = MouseDeviceEvent(timestamp = 1700000000ul, which = 4u)
    state |> recognize_gestures(SdlEvent(mouse_removed = other_removed), float2(1.0), output)
    t |> strictEqual(length(output), 4)
    t |> equal(output[3].source, GestureSource.mouse)
    t |> equal(output[3].phase, GesturePhase.cancel)
    state |> advance_gestures(2000000000ul, output)
    t |> equal(length(output), 4)
    t |> equal(gesture_deadline(state), 0ul)
}

[test]
def removed_mouse_cancels_swipe_and_retires_contact(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    let mouse = MouseButtonEvent(timestamp = 1000000000ul,
        window_id = 42u, which = 3u, button = uint8(SDL_BUTTON_LEFT),
        position = float2(10.0))
    state |> recognize_gestures(SdlEvent(mouse_button_down = mouse), float2(1.0), output)
    let key = KeyEvent(timestamp = 1000000000ul, window_id = 42u,
        which = 4u, keycode = SDLK_SPACE)
    state |> recognize_gestures(SdlEvent(key_down = key), float2(1.0), output)
    let motion = MouseMotionEvent(timestamp = 1010000000ul,
        window_id = 42u, which = 3u, position = float2(40.0, 10.0))
    state |> recognize_gestures(SdlEvent(mouse_motion = motion), float2(1.0), output)
    let unknown = MouseDeviceEvent(timestamp = 1020000000ul, which = 4u)
    state |> recognize_gestures(SdlEvent(mouse_removed = unknown), float2(1.0), output)
    let stale = MouseDeviceEvent(timestamp = 900000000ul, which = 3u)
    state |> recognize_gestures(SdlEvent(mouse_removed = stale), float2(1.0), output)
    t |> equal(length(output), 1)
    let removed = MouseDeviceEvent(timestamp = 1600000000ul, which = 3u)
    state |> recognize_gestures(SdlEvent(mouse_removed = removed), float2(1.0), output)
    t |> strictEqual(length(output), 3)
    t |> equal(output[1].kind, GestureKind.long_press)
    t |> equal(output[1].timestamp, 1500000000ul)
    t |> equal(output[2].phase, GesturePhase.cancel)
    t |> equal(output[2].position, float2(40.0, 10.0))
    var up = mouse
    up.timestamp = 1700000000ul
    state |> recognize_gestures(SdlEvent(mouse_button_up = up), float2(1.0), output)
    t |> equal(length(output), 3)
    var fresh = mouse
    fresh.timestamp = 2000000000ul
    state |> recognize_gestures(SdlEvent(mouse_button_down = fresh), float2(1.0), output)
    fresh.timestamp = 2100000000ul
    state |> recognize_gestures(SdlEvent(mouse_button_up = fresh), float2(1.0), output)
    t |> success(length(output) == 4 && output[3].kind == GestureKind.tap)
}

[test]
def removed_keyboard_retires_all_its_keys(t : T?) {
    var state = GestureRecognizer(window_id = 42u)
    var output : array<Gesture>
    for (keycode in [SDLK_SPACE, SDLK_RETURN]) {
        let key = KeyEvent(timestamp = 1000000000ul, window_id = 42u,
            which = 3u, keycode = keycode)
        state |> recognize_gestures(SdlEvent(key_down = key), float2(1.0), output)
    }
    let other = KeyEvent(timestamp = 1000000000ul, window_id = 42u,
        which = 4u, keycode = SDLK_SPACE)
    state |> recognize_gestures(SdlEvent(key_down = other), float2(1.0), output)
    let removed = KeyboardDeviceEvent(timestamp = 1100000000ul, which = 3u)
    state |> recognize_gestures(SdlEvent(keyboard_removed = removed), float2(1.0), output)
    state |> advance_gestures(1500000000ul, output)
    t |> strictEqual(length(output), 1)
    t |> equal(output[0].device, 4ul)
    t |> equal(output[0].kind, GestureKind.long_press)
    var up = other
    up.which = 3u
    up.timestamp = 1600000000ul
    state |> recognize_gestures(SdlEvent(key_up = up), float2(1.0), output)
    t |> equal(length(output), 1)
}
