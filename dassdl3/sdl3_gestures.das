options gen2
module sdl3_gestures shared public
require dassdl3/sdl3_events public
require math

enum GestureKind { tap, long_press, swipe, fling, pinch }
enum GesturePhase { begin, update, end, cancel }
enum GestureSource { finger, mouse, pen, key, trackpad }

//! Positions and distances use logical window coordinates; time uses SDL ns.
struct GestureSettings {
    slop = 8.0
    long_press_ns = 500000000ul
    velocity_window_ns = 100000000ul
    velocity_span_ns = 40000000ul
    fling_speed = 800.0
    key_step = 40.0
}

//! Delta is total displacement; velocity is units/second; scale is cumulative.
struct Gesture {
    kind : GestureKind
    phase : GesturePhase
    source : GestureSource
    timestamp : uint64
    window_id : uint
    device, id : uint64
    position, delta, velocity : float2
    scale = 1.0
}

let private SAMPLES = 8

struct private GestureContact {
    active, suppressed, swiping, holding : bool
    source : GestureSource
    device, id, started, moved : uint64
    start, position, velocity : float2
    // The newest samples that moved, the press first, sample n at n % SAMPLES;
    // all but the last pair far enough apart to reach back over the span.
    kept : int
    times : uint64[SAMPLES]
    places : float2[SAMPLES]
}

//! One recognizer per window. At most 16 contacts are tracked at once.
struct GestureRecognizer {
    window_id : uint
    settings = GestureSettings()
    now : uint64
    cursor : float2
    contacts : GestureContact[16]
    pinching : bool
    first, second : int
    pinch_span, pinch_scale : float
    pinch_position : float2
    trackpad : bool
    trackpad_scale : float
}

def private emit_contact(contact : GestureContact; window : uint;
                         kind : GestureKind; phase : GesturePhase;
                         time : uint64; var output : array<Gesture>) {
    push(output, Gesture(kind = kind, phase = phase, source = contact.source,
        timestamp = time, window_id = window, device = contact.device,
        id = contact.id, position = contact.position,
        delta = contact.position - contact.start, velocity = contact.velocity))
}

//! Returns the absolute SDL ns deadline, or zero when no timer is pending.
def public gesture_deadline(state : GestureRecognizer) : uint64 {
    var deadline = 0ul
    for (contact in state.contacts) {
        if (!contact.active || contact.suppressed || contact.swiping
            || contact.holding) { continue }
        let due = contact.started + state.settings.long_press_ns
        if (deadline == 0ul || due < deadline) { deadline = due }
    }
    return deadline
}

//! Appends due long presses, even when the event queue is empty.
def public advance_gestures(var state : GestureRecognizer; time : uint64;
                            var output : array<Gesture>) {
    if (time < state.now) { return }
    state.now = time
    for (contact in state.contacts) {
        if (!contact.active || contact.suppressed || contact.swiping
            || contact.holding) { continue }
        let due = contact.started + state.settings.long_press_ns
        if (time >= due) {
            contact.holding = true
            emit_contact(contact, state.window_id, GestureKind.long_press,
                GesturePhase.begin, due, output)
        }
    }
}

def private emit_pinch(state : GestureRecognizer; phase : GesturePhase;
                       time : uint64; var output : array<Gesture>) {
    let contact = state.contacts[state.first]
    push(output, Gesture(kind = GestureKind.pinch, phase = phase,
        source = GestureSource.finger, timestamp = time,
        window_id = state.window_id, device = contact.device, id = contact.id,
        position = state.pinch_position, scale = state.pinch_scale))
}

def private cancel_contact(var contact : GestureContact; window : uint;
                           time : uint64; var output : array<Gesture>) {
    if (contact.swiping) {
        emit_contact(contact, window, GestureKind.swipe, GesturePhase.cancel,
            time, output)
    }
    if (contact.holding) {
        emit_contact(contact, window, GestureKind.long_press,
            GesturePhase.cancel, time, output)
    }
    contact.swiping = false
    contact.holding = false
    contact.suppressed = true
}

def private cancel_native_pinch(var state : GestureRecognizer; time : uint64;
                                var output : array<Gesture>) {
    if (state.trackpad) {
        push(output, Gesture(kind = GestureKind.pinch,
            phase = GesturePhase.cancel, source = GestureSource.trackpad,
            timestamp = time, window_id = state.window_id,
            position = state.cursor, scale = state.trackpad_scale))
        state.trackpad = false
    }
}

//! Cancels active gestures and clears contacts on focus loss or teardown.
def public cancel_gestures(var state : GestureRecognizer; time : uint64;
                           var output : array<Gesture>) {
    let current = max(time, state.now)
    if (state.pinching) {
        emit_pinch(state, GesturePhase.cancel, current, output)
    }
    cancel_native_pinch(state, current, output)
    for (contact in state.contacts) {
        if (contact.active) {
            cancel_contact(contact, state.window_id, current, output)
            contact.active = false
        }
    }
    state.pinching = false
    state.now = current
}

def private cancel_device_gestures(var state : GestureRecognizer;
                                   source : GestureSource; device : uint;
                                   time : uint64; var output : array<Gesture>) {
    if (time < state.now) { return }
    var removed : int[16]
    var count = 0
    for (index in range(16)) {
        let contact = state.contacts[index]
        if (contact.active && contact.source == source
            && contact.device == uint64(device)) {
            removed[count] = index
            count++
            state.contacts[index].active = false
        }
    }
    advance_gestures(state, time, output)
    for (index in range(count)) {
        cancel_contact(state.contacts[removed[index]], state.window_id,
            time, output)
    }
}

def private begin_finger_pinch(var state : GestureRecognizer; index : int;
                               time : uint64; var output : array<Gesture>) {
    let incoming = state.contacts[index]
    for (other in range(16)) {
        let contact = state.contacts[other]
        if (other == index || !contact.active || contact.suppressed
            || contact.source != GestureSource.finger
            || contact.device != incoming.device) { continue }
        state.first = other
        state.second = index
        state.pinch_span = length(contact.position - incoming.position)
        state.pinch_scale = 1.0
        state.pinch_position = (contact.position + incoming.position) * 0.5
        cancel_contact(state.contacts[other], state.window_id, time, output)
        cancel_contact(state.contacts[index], state.window_id, time, output)
        state.pinching = true
        emit_pinch(state, GesturePhase.begin, time, output)
        return
    }
}

def private update_finger_pinch(var state : GestureRecognizer;
                                phase : GesturePhase; time : uint64;
                                var output : array<Gesture>) {
    let first = state.contacts[state.first].position
    let second = state.contacts[state.second].position
    let span = length(first - second)
    if (state.pinch_span > 0.0) {
        state.pinch_scale = span / state.pinch_span
    } elif (span > 0.0) {
        state.pinch_span = span
    }
    state.pinch_position = (first + second) * 0.5
    emit_pinch(state, phase, time, output)
    if (phase == GesturePhase.end || phase == GesturePhase.cancel) {
        state.pinching = false
    }
}

struct private GesturePointer {
    source : GestureSource
    phase : GesturePhase
    device, id, timestamp : uint64
    position : float2
}

def private keep_sample(var contact : GestureContact; input : GesturePointer;
                        settings : GestureSettings) {
    if (contact.kept > 1 && contact.moved
        - contact.times[(contact.kept - 2) % SAMPLES]
        < settings.velocity_span_ns / uint64(SAMPLES - 2)) {
        contact.kept--
    }
    let at = contact.kept % SAMPLES
    contact.times[at] = input.timestamp
    contact.places[at] = input.position
    contact.kept++
    contact.moved = input.timestamp
    contact.position = input.position
}

// The velocity since the newest sample velocity_span_ns and two steps before
// the last, or else the oldest within velocity_window_ns of it: a system
// that predicts a contact's motion can place its next sample behind.
def private sampled_velocity(contact : GestureContact;
                             settings : GestureSettings) : float2 {
    var place = contact.position
    var elapsed = 0ul
    for (back in range(2, min(contact.kept, SAMPLES) + 1)) {
        let at = (contact.kept - back) % SAMPLES
        let before = contact.moved - contact.times[at]
        if (before > settings.velocity_window_ns) { break }
        place = contact.places[at]
        elapsed = before
        if (back > 2 && before >= settings.velocity_span_ns) { break }
    }
    return (elapsed > 0ul
        ? (contact.position - place) * (1000000000.0 / float(elapsed))
        : float2(0.0))
}

def private move_contact(var contact : GestureContact; input : GesturePointer;
                         settings : GestureSettings) {
    if (input.position != contact.position) {
        keep_sample(contact, input, settings)
        contact.velocity = sampled_velocity(contact, settings)
    } elif (input.timestamp - contact.moved > settings.velocity_window_ns) {
        contact.velocity = float2(0.0)
    }
}

def private begin_contact(var state : GestureRecognizer;
                          input : GesturePointer; index : int;
                          var output : array<Gesture>) {
    state.contacts[index] = GestureContact(active = true,
        source = input.source, device = input.device, id = input.id,
        started = input.timestamp, start = input.position)
    keep_sample(state.contacts[index], input, state.settings)
    if (input.source == GestureSource.finger) {
        cancel_native_pinch(state, input.timestamp, output)
        if (state.pinching) {
            state.contacts[index].suppressed = true
        } else {
            begin_finger_pinch(state, index, input.timestamp, output)
        }
    }
}

def private pointer_gesture(var state : GestureRecognizer;
                            input : GesturePointer;
                            var output : array<Gesture>) {
    if (input.timestamp < state.now) { return }
    advance_gestures(state, input.timestamp, output)
    var index = -1
    var free_index = -1
    for (ii in range(16)) {
        let contact = state.contacts[ii]
        if (!contact.active) { free_index = ii; continue }
        if (contact.source == input.source && contact.device == input.device
            && contact.id == input.id) { index = ii }
    }
    if (input.phase == GesturePhase.begin) {
        if (index >= 0 || free_index < 0) { return }
        begin_contact(state, input, free_index, output)
        return
    }
    if (index < 0) { return }
    var contact = state.contacts[index]
    if (input.phase != GesturePhase.cancel
        && input.source != GestureSource.key) {
        move_contact(contact, input, state.settings)
    }
    state.contacts[index] = contact
    if (state.pinching && (index == state.first || index == state.second)) {
        update_finger_pinch(state, input.phase, input.timestamp, output)
    } elif (input.phase == GesturePhase.cancel) {
        cancel_contact(contact, state.window_id, input.timestamp, output)
    } elif (!contact.suppressed) {
        if (!contact.swiping && !contact.holding
            && length(contact.position - contact.start) > state.settings.slop) {
            contact.swiping = true
            emit_contact(contact, state.window_id, GestureKind.swipe,
                GesturePhase.begin, input.timestamp, output)
        } elif ((contact.swiping || contact.holding)
            && input.phase == GesturePhase.update) {
            emit_contact(contact, state.window_id, (contact.holding
                ? GestureKind.long_press : GestureKind.swipe),
                GesturePhase.update, input.timestamp, output)
        }
        if (input.phase == GesturePhase.end) {
            let kind = (contact.holding ? GestureKind.long_press
                : (contact.swiping ? GestureKind.swipe : GestureKind.tap))
            emit_contact(contact, state.window_id, kind, GesturePhase.end,
                input.timestamp, output)
            if (contact.swiping
                && length(contact.velocity) >= state.settings.fling_speed) {
                emit_contact(contact, state.window_id, GestureKind.fling,
                    GesturePhase.end, input.timestamp, output)
            }
        }
    }
    if (input.phase == GesturePhase.end || input.phase == GesturePhase.cancel) {
        contact.active = false
    }
    state.contacts[index] = contact
}

def private recognize_finger(var state : GestureRecognizer;
                             event : TouchFingerEvent; phase : GesturePhase;
                             size : float2; var output : array<Gesture>) {
    if (event.window_id != state.window_id || size.x <= 0.0 || size.y <= 0.0
        || event.touch_id == SDL_MOUSE_TOUCHID
        || event.touch_id == SDL_PEN_TOUCHID) { return }
    pointer_gesture(state, GesturePointer(source = GestureSource.finger,
        phase = phase, device = event.touch_id, id = event.finger_id,
        timestamp = event.timestamp, position = event.position * size), output)
}

def private recognize_mouse(var state : GestureRecognizer;
                            event : MouseButtonEvent; phase : GesturePhase;
                            var output : array<Gesture>) {
    if (event.window_id != state.window_id
        || event.timestamp < state.now
        || uint(event.button) != SDL_BUTTON_LEFT
        || event.which == SDL_TOUCH_MOUSEID
        || event.which == SDL_PEN_MOUSEID) { return }
    state.cursor = event.position
    pointer_gesture(state, GesturePointer(source = GestureSource.mouse,
        phase = phase, device = uint64(event.which), timestamp = event.timestamp,
        position = event.position), output)
}

def private recognize_pen(var state : GestureRecognizer;
                          event : PenTouchEvent; phase : GesturePhase;
                          var output : array<Gesture>) {
    if (event.window_id != state.window_id || event.timestamp < state.now) {
        return
    }
    state.cursor = event.position
    pointer_gesture(state, GesturePointer(source = GestureSource.pen,
        phase = phase, device = uint64(event.which), timestamp = event.timestamp,
        position = event.position), output)
}

def private recognize_key(var state : GestureRecognizer;
                          event : KeyEvent; phase : GesturePhase;
                          var output : array<Gesture>) {
    if (event.window_id != state.window_id || event.repeat
        || event.timestamp < state.now) { return }
    advance_gestures(state, event.timestamp, output)
    if (event.keycode == SDLK_ESCAPE && phase == GesturePhase.begin) {
        cancel_gestures(state, event.timestamp, output)
    } elif (event.keycode == SDLK_SPACE || event.keycode == SDLK_RETURN) {
        pointer_gesture(state, GesturePointer(source = GestureSource.key,
            phase = phase, device = uint64(event.which), id = uint64(event.keycode),
            timestamp = event.timestamp, position = state.cursor), output)
    } elif (phase == GesturePhase.begin) {
        var direction = float2(0.0)
        if (event.keycode == SDLK_LEFT) { direction.x = -1.0 }
        if (event.keycode == SDLK_RIGHT) { direction.x = 1.0 }
        if (event.keycode == SDLK_UP) { direction.y = -1.0 }
        if (event.keycode == SDLK_DOWN) { direction.y = 1.0 }
        if (direction != float2(0.0)) {
            push(output, Gesture(kind = GestureKind.swipe,
                phase = GesturePhase.end, source = GestureSource.key,
                timestamp = event.timestamp, window_id = state.window_id,
                device = uint64(event.which), id = uint64(event.keycode),
                position = state.cursor, delta = direction * state.settings.key_step))
        }
    }
}

def private recognize_pinch(var state : GestureRecognizer;
                            event : PinchEvent; phase : GesturePhase;
                            pinch_window : uint;
                            var output : array<Gesture>) {
    let window = event.window_id != 0u ? event.window_id : pinch_window
    if (window == 0u || window != state.window_id || event.timestamp < state.now) {
        return
    }
    for (contact in state.contacts) {
        if (contact.active && contact.source == GestureSource.finger) { return }
    }
    advance_gestures(state, event.timestamp, output)
    if (phase == GesturePhase.begin) {
        if (state.trackpad) { return }
        state.trackpad = true
        state.trackpad_scale = 1.0
    } elif (!state.trackpad) { return }
    if (phase == GesturePhase.update && event.scale > 0.0) {
        state.trackpad_scale *= event.scale
    }
    push(output, Gesture(kind = GestureKind.pinch, phase = phase,
        source = GestureSource.trackpad, timestamp = event.timestamp,
        window_id = state.window_id, position = state.cursor,
        scale = state.trackpad_scale))
    if (phase == GesturePhase.end) { state.trackpad = false }
}

def private recognize_motion(var state : GestureRecognizer;
                             mouse : MouseMotionEvent;
                             var output : array<Gesture>) {
    if (mouse.window_id != state.window_id || mouse.timestamp < state.now
        || mouse.which == SDL_TOUCH_MOUSEID
        || mouse.which == SDL_PEN_MOUSEID) { return }
    state.cursor = mouse.position
    pointer_gesture(state, GesturePointer(source = GestureSource.mouse,
        phase = GesturePhase.update, device = uint64(mouse.which),
        timestamp = mouse.timestamp, position = mouse.position), output)
}

def private recognize_motion(var state : GestureRecognizer;
                             pen : PenMotionEvent;
                             var output : array<Gesture>) {
    if (pen.window_id != state.window_id || pen.timestamp < state.now) { return }
    state.cursor = pen.position
    pointer_gesture(state, GesturePointer(source = GestureSource.pen,
        phase = GesturePhase.update, device = uint64(pen.which),
        timestamp = pen.timestamp, position = pen.position), output)
}

def private recognize_window(var state : GestureRecognizer;
                             window : WindowEvent;
                             var output : array<Gesture>) {
    if (window.window_id == state.window_id
        && (window.event_type == SDL_EVENT_WINDOW_FOCUS_LOST
            || window.event_type == SDL_EVENT_WINDOW_HIDDEN
            || window.event_type == SDL_EVENT_WINDOW_CLOSE_REQUESTED)) {
        cancel_gestures(state, window.timestamp, output)
    }
}

def private recognize_device_exit(var state : GestureRecognizer;
                                  event : SdlEvent;
                                  var output : array<Gesture>) : bool {
    if (event is mouse_removed) {
        let device = event as mouse_removed
        cancel_device_gestures(state, GestureSource.mouse,
            device.which, device.timestamp, output)
        return true
    }
    if (event is keyboard_removed) {
        let device = event as keyboard_removed
        cancel_device_gestures(state, GestureSource.key,
            device.which, device.timestamp, output)
        return true
    }
    if (event is pen_proximity_out) {
        let pen = event as pen_proximity_out
        if (pen.window_id == state.window_id || pen.window_id == 0u) {
            pointer_gesture(state, GesturePointer(source = GestureSource.pen,
                phase = GesturePhase.cancel, device = uint64(pen.which),
                timestamp = pen.timestamp, position = state.cursor), output)
        }
        return true
    }
    return false
}

//! Appends gestures from owned SDL events. Size is the logical window size.
//! Space/Return activate at cursor; arrows swipe; Escape cancels.
//! Synthetic pointer events are ignored; finger pinches supersede SDL pinches.
//! Route windowless native pinches with the focused window's pinch_window id.
def public recognize_gestures(var state : GestureRecognizer; event : SdlEvent;
                              size : float2; var output : array<Gesture>;
                              pinch_window : uint = 0u) {
    if (recognize_device_exit(state, event, output)) { return }
    if (event is finger_down) {
        recognize_finger(state, event as finger_down, GesturePhase.begin, size, output)
    } elif (event is finger_motion) {
        recognize_finger(state, event as finger_motion, GesturePhase.update, size, output)
    } elif (event is finger_up) {
        recognize_finger(state, event as finger_up, GesturePhase.end, size, output)
    } elif (event is finger_canceled) {
        recognize_finger(state, event as finger_canceled, GesturePhase.cancel, size, output)
    } elif (event is mouse_button_down) {
        recognize_mouse(state, event as mouse_button_down, GesturePhase.begin, output)
    } elif (event is mouse_button_up) {
        recognize_mouse(state, event as mouse_button_up, GesturePhase.end, output)
    } elif (event is mouse_motion) {
        recognize_motion(state, event as mouse_motion, output)
    } elif (event is pen_down) {
        recognize_pen(state, event as pen_down, GesturePhase.begin, output)
    } elif (event is pen_up) {
        recognize_pen(state, event as pen_up, GesturePhase.end, output)
    } elif (event is pen_motion) {
        recognize_motion(state, event as pen_motion, output)
    } elif (event is key_down) {
        recognize_key(state, event as key_down, GesturePhase.begin, output)
    } elif (event is key_up) {
        recognize_key(state, event as key_up, GesturePhase.end, output)
    } elif (event is pinch_begin) {
        recognize_pinch(state, event as pinch_begin, GesturePhase.begin, pinch_window, output)
    } elif (event is pinch_update) {
        recognize_pinch(state, event as pinch_update, GesturePhase.update, pinch_window, output)
    } elif (event is pinch_end) {
        recognize_pinch(state, event as pinch_end, GesturePhase.end, pinch_window, output)
    } elif (event is window) {
        recognize_window(state, event as window, output)
    } elif (event is quit) {
        cancel_gestures(state, (event as quit).timestamp, output)
    }
}
