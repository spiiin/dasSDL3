# Native callbacks: Hints, Timer, Log, Init and Properties

Nine declarations are generated from pinned SDL 3.4.16. Callback parameters and
returned function addresses use `void?` in daScript, with native address casts for
AOT. These are C callbacks supplied by the host, **never script Func/Block values**.
Their code and userdata must outlive registration, queued work and in-flight calls.
No script Context is entered on SDL worker threads. Raw return values are unchanged.

## C callback signatures

The host must supply the exact SDL typedef and `SDLCALL` calling convention.
`void?` does not statically verify the pointed-to function's signature.

| SDL typedef | Return | Parameters |
| --- | --- | --- |
| SDL_HintCallback | void | userdata, const char *name, const char *oldValue, const char *newValue |
| SDL_TimerCallback | Uint32 | userdata, SDL_TimerID, Uint32 interval_ms |
| SDL_NSTimerCallback | Uint64 | userdata, SDL_TimerID, Uint64 interval_ns |
| SDL_LogOutputFunction | void | userdata, int category, SDL_LogPriority, const char *message |
| SDL_MainThreadCallback | void | userdata |
| SDL_CleanupPropertyCallback | void | userdata, void *value |

All userdata arguments are `void *`. String arguments are borrowed. Native
callbacks must not throw C++ exceptions across SDL or enter a shared script Context.

## Lifetime and threading

- Hints: Add invokes synchronously with the current value as both old/new values;
  later calls run on the thread changing the hint, under the hint lock. Strings
  are borrowed for the call. Remove uses the same name/address/userdata triple.
  Re-adding the same triple replaces registration and invokes it once immediately.
- Timers: AddTimer uses milliseconds, AddTimerNS nanoseconds. Callbacks run on a
  worker, may precede Add's return, and return the next interval (0 stops).
  **RemoveTimer does not join an in-flight callback.** Cancellation alone does not
  permit freeing userdata. The host must synchronize completion separately; no
  lexical timer owner or script callback scope is provided.
- Log: callbacks receive borrowed message text and may run on any logging thread.
  GetLogOutputFunctionRef returns both native address and userdata through refs;
  save and restore both. Set changes global output. Synchronize host shutdown with
  log producers before releasing callback code/data. Example 92 uses only SDL's
  built-in callback, so it needs no external native fixture.
- RunOnMainThread: on the main thread this invokes immediately; workers queue work
  while events are initialized. With wait_complete=true the worker waits while
  the main thread must keep pumping events. Do not block the main thread joining
  that worker. False means enqueued, not completed; keep userdata alive. Shutdown
  may cancel queued work. With events uninitialized the pinned implementation
  calls immediately on the calling thread. NULL callback is not accepted by the
  binding contract (the pinned immediate path dereferences it).
- Properties: cleanup runs on replacement, clear or destruction, **and on setter
  failure**, including a NULL value. Do not free the value twice on false. The
  cleanup receives userdata and the value; synchronization belongs to the host.
  CopyProperties does not copy pointer properties carrying cleanup ownership.

## Timer wake

`SDL_GetTimerWakeAddress()` answers a native `SDL_TimerCallback` that pushes
an SDL event and returns 0, so it fires once. Its userdata is the event's
type from `SDL_RegisterEvents`, carried as a value. A loop waiting on SDL's
events wakes with that event at the deadline:

```das
let wake = SDL_RegisterEvents(1)
let timer = SDL_AddTimer(ms, SDL_GetTimerWakeAddress(),
    unsafe(reinterpret<void?>(uint64(wake))))
```

The userdata owns nothing, so removing the timer, even while its callback
runs, frees nothing. A wake arriving after the script stopped wanting it is
the script's to ignore. tests/native_timer_wake.das receives the event once
at its deadline and no second one.

`SDL_GetEventWakeAddress()` answers the address of the native
`bool(uint32_t)` behind it, which pushes an event of the type it is given, for
a native library that reports from a thread of its own and takes such a
callback. Keep the module that holds it loaded while it is registered.

Tests use native static-lifetime fixtures (no retained script state), assert raw
calls, callback arguments, registration/removal, cleanup on failure and success,
log restoration, both timer units/rescheduling and cancellation during a blocked
callback, and worker-to-main dispatch with both waiting modes. The tests run in interpreter, CppGenBind and strict AOT.
`va_list` APIs remain outside this package.
