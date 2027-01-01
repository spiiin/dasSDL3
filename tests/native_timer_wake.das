options gen2
require sdl3

// The tick a wake event ended a wait at, or 0 if none came before until.
def next_wake(wake : uint; until : uint64) : uint64 {
    var event = SDL_MakeEvent()
    var now = SDL_GetTicks()
    while (now < until) {
        var waited = false
        unsafe {
            waited = SDL_WaitEventTimeout(addr(event), int(until - now))
        }
        now = SDL_GetTicks()
        if (waited && event.event_type == wake) {
            return now
        }
    }
    return 0ul
}

[export]
def main(smoke : bool) : int {
    verify(SDL_Init(SDL_INIT_EVENTS))
    let wake = SDL_RegisterEvents(1)
    verify(wake != 0u)
    let armed = SDL_GetTicks()
    let timer = SDL_AddTimer(50u, SDL_GetTimerWakeAddress(),
        unsafe(reinterpret<void?>(uint64(wake))))
    verify(timer != 0u)
    let woke = next_wake(wake, armed + 5000ul)
    verify(woke >= armed + 50ul)
    // Ten more intervals: a timer that rescheduled would wake again.
    verify(next_wake(wake, woke + 500ul) == 0ul)
    SDL_Quit()
    print("Native timer wake: one event at its deadline passed\n")
    return 0
}

[export]
def installed_main() : int {
    return main(true)
}
