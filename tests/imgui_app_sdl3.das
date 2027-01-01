options gen2
require sdl3
require imgui
require imgui_app_sdl3

def check(ok : bool; what : string) {
    if (!ok) { panic("{what}: {imgui_sdl3_error()}") }
}

def draw_frame() {
    check(imgui_sdl3_begin_frame(true), "begin frame")
    NewFrame()
    if (Begin("App host")) { Text("Drawn by SDL3") }
    End()
    Render()
    check(imgui_sdl3_end_frame(), "end frame")
}

[export]
def installed_main() : int {
    check(!imgui_sdl3_init("No size", 0, 240), "an empty window is refused")
    check(imgui_sdl3_window() == null, "a refused start leaves nothing open")
    check(imgui_sdl3_init("App host", 320, 240), "start")
    let window = imgui_sdl3_window()
    check(window != null && imgui_sdl3_renderer() != null, "window and renderer")
    check(GetCurrentContext() == imgui_sdl3_context(), "the host's context is current")
    check(imgui_sdl3_init("Again", 640, 480) && imgui_sdl3_window() == window,
          "a second start keeps the window")
    for (_ in range(3)) { draw_frame() }
    check(GetFrameCount() == 3, "three frames")
    var event = SDL_MakeEvent()
    event.event_type = SDL_EVENT_QUIT
    unsafe { check(SDL_PushEvent(addr(event)), "push quit") }
    check(!imgui_sdl3_begin_frame(true), "quit ends the frames")
    imgui_sdl3_shutdown()
    check(imgui_sdl3_window() == null && GetCurrentContext() == null, "shutdown")
    print("ImGui SDL3 app host: window, frames, quit and shutdown passed.\n")
    return 0
}
