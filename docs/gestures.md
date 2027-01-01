# Gestures

`dassdl3/sdl3_gestures` turns SDL's fingers, mice, pens, keys and trackpad
pinches into taps, long presses, swipes, flings and pinches, the same on every
device. It is a pure function of owned events and time: it opens no device,
owns no timer and calls no SDL function.

Keep one `GestureRecognizer` per window, initialized with its SDL `window_id`.
Feed owned `SdlEvent` values to `recognize_gestures` with the logical window
size. Calls append to the output array; drain or clear it after consuming the
gestures.

## Units and settings

Positions and slop are logical window coordinates, not drawable pixels. Finger
coordinates are scaled by the window size; mouse and pen coordinates already
use those units. Delta is displacement from the press, velocity is units per
second, and pinch scale is cumulative from the gesture's begin. Gesture records
retain source, device, contact id, window id and timestamp. Trackpad events
have no SDL contact id.

`GestureSettings` defaults are 8 units of slop, a 500 ms long press, a 100 ms
velocity window, a 40 ms velocity span, 800 units/second minimum fling speed
and a 40-unit arrow-key swipe. Durations use SDL's nanoseconds. Configure
settings before beginning a contact; use nonnegative distances and a positive
long-press duration, velocity window and velocity span.

Velocity is measured to the last sample that moved from the newest one at least
the span and two steps before it, or else from the oldest within the window. A
contact still for longer than the window has none.

## One contact

A release inside slop emits `tap`/`end`. Crossing slop emits `swipe`/`begin`;
later motion emits `swipe`/`update`, and release emits `swipe`/`end`. A release
with recent velocity above the configured minimum also emits `fling`/`end`.
Holding past the deadline emits `long_press`/`begin` exactly once; later motion
emits `long_press`/`update`, and release emits `long_press`/`end`. A long press
consumes that contact: it never becomes a swipe, tap or fling. Movement before
the deadline permanently disqualifies a tap or long press, even if the contact
returns to its origin.

Call `gesture_deadline` after input. Zero means there is no pending timer;
otherwise it is the absolute SDL nanosecond deadline to use with the event
loop's timed wait. On timeout call `advance_gestures` with `SDL_GetTicksNS`.
Advancing emits due long presses with their deadline as timestamp. Feed events
in timestamp order. Older pointer and pinch input and backward clock advances
are ignored.

## Pinches

Two real fingers on one touch device begin a pinch and cancel any active
single-contact gesture they replace. Motion emits `pinch`/`update`; lifting
either finger emits `pinch`/`end`, and canceling either emits `pinch`/`cancel`.
The surviving contact and any additional fingers stay suppressed until lifted.
A zero initial span acquires its baseline on the first nonzero span. Each
window tracks one pinch from finger events at a time. SDL's native pinch stream
is used when no real fingers are held, accumulating its relative scale updates.
Native pinch events arriving while fingers are held are ignored. A real finger
press cancels an already active native pinch. For native pinches with
`window_id` zero, pass the focused window's id as the optional `pinch_window`
argument to `recognize_gestures`; every other recognizer ignores that stream. A
zero routing id ignores unassigned native pinches.

## Mouse, pen and keys

Only the primary mouse button activates. Pen-tip events activate and pen
proximity-out cancels, matching the tracked pen even without a window id. Space
and Return activate at the cursor; arrow-key down emits a discrete
`swipe`/`end`. Repeated key-down is ignored. Escape cancels every active
gesture. SDL's synthetic touch-to-mouse, pen-to-mouse, mouse-to-touch and
pen-to-touch events are ignored.

## Cancellation and limits

Window focus loss, hiding, close request and quit cancel active gestures and
clear contacts. `cancel_gestures` does the same for app teardown. Mouse and
keyboard removal cancels contacts matching the source and device id, preserving
other devices' pending deadlines and gestures. Cancellation emits no tap or
fling. A recognizer holds at most 16 contacts; additional presses are ignored
until a slot is free. Unrelated windows, unmatched releases and duplicate
presses are ignored.

`tests/gestures.das` replays owned SDL event traces without initializing SDL or
accessing a device. `tests/test_daspkg.py` runs it under dastest against the
relocated package.
