#pragma once
#include <SDL3/SDL.h>
inline bool SDL_PushWakeEvent(Uint32 type) {
    if (type < SDL_EVENT_USER || type >= SDL_EVENT_LAST) return false;
    SDL_Event event{};
    event.type = type;
    return SDL_PushEvent(&event);
}
//! Native bool(uint32_t) callback; keep its SDL module loaded while registered.
inline void *SDL_GetEventWakeAddress() {
    return reinterpret_cast<void *>(&SDL_PushWakeEvent);
}
inline Uint32 SDLCALL SDL_TimerWakeCallback(void *userdata, SDL_TimerID,
        Uint32) {
    const auto type = reinterpret_cast<uintptr_t>(userdata);
    SDL_PushWakeEvent(static_cast<Uint32>(type));
    return 0;
}
//! Native SDL_TimerCallback pushing the event type its userdata holds, once.
inline void *SDL_GetTimerWakeAddress() {
    return reinterpret_cast<void *>(&SDL_TimerWakeCallback);
}
// Native C function addresses only. Never cast a daScript Func or Block here.
inline bool SDL_AddHintCallbackAddress(const char *name, void *callback, void *userdata) {
    return SDL_AddHintCallback(name, reinterpret_cast<SDL_HintCallback>(callback), userdata);
}
inline void SDL_RemoveHintCallbackAddress(const char *name, void *callback, void *userdata) {
    SDL_RemoveHintCallback(name, reinterpret_cast<SDL_HintCallback>(callback), userdata);
}
inline SDL_TimerID SDL_AddTimerAddress(Uint32 interval, void *callback, void *userdata) {
    return SDL_AddTimer(interval, reinterpret_cast<SDL_TimerCallback>(callback), userdata);
}
inline SDL_TimerID SDL_AddTimerNSAddress(Uint64 interval, void *callback, void *userdata) {
    return SDL_AddTimerNS(interval, reinterpret_cast<SDL_NSTimerCallback>(callback), userdata);
}
inline void *SDL_GetDefaultLogOutputFunctionAddress() {
    return reinterpret_cast<void *>(SDL_GetDefaultLogOutputFunction());
}
inline void SDL_GetLogOutputFunctionAddress(void **callback, void **userdata) {
    SDL_LogOutputFunction native = nullptr;
    SDL_GetLogOutputFunction(callback ? &native : nullptr, userdata);
    if (callback) *callback = reinterpret_cast<void *>(native);
}
inline void SDL_GetLogOutputFunctionRef(void *&callback, void *&userdata) {
    SDL_GetLogOutputFunctionAddress(&callback, &userdata);
}
inline void SDL_SetLogOutputFunctionAddress(void *callback, void *userdata) {
    SDL_SetLogOutputFunction(reinterpret_cast<SDL_LogOutputFunction>(callback), userdata);
}
inline bool SDL_RunOnMainThreadAddress(void *callback, void *userdata, bool wait_complete) {
    return SDL_RunOnMainThread(reinterpret_cast<SDL_MainThreadCallback>(callback), userdata, wait_complete);
}
inline bool SDL_SetPointerPropertyWithCleanupAddress(SDL_PropertiesID props, const char *name,
        void *value, void *cleanup, void *userdata) {
    return SDL_SetPointerPropertyWithCleanup(props, name, value,
        reinterpret_cast<SDL_CleanupPropertyCallback>(cleanup), userdata);
}
