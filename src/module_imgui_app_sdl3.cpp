#include "imgui_sdl3.h"
#include "libraries/imgui_sdl.h"
#define SDL_MAIN_HANDLED
#include <SDL3/SDL_main.h>

MAKE_TYPE_FACTORY(SDL_Window, SDL_Window);
MAKE_TYPE_FACTORY(SDL_Renderer, SDL_Renderer);
MAKE_TYPE_FACTORY(SDL_Event, SDL_Event);
MAKE_EXTERNAL_TYPE_FACTORY(ImGuiContext, ImGuiContext);

namespace das {
struct ImguiSDL3App {
    SDL_Window * window = nullptr;
    SDL_Renderer * renderer = nullptr;
    ImGuiContext * context = nullptr;
    ImGuiContext * previous = nullptr;
    bool video = false;
    bool backends = false;
    bool closed = false;
    bool real_input = true;
    bool sync_focus = false;
};

static ImguiSDL3App app;

ImGuiContext * imgui_sdl3_context() { return app.context; }
SDL_Window * imgui_sdl3_window() { return app.window; }
SDL_Renderer * imgui_sdl3_renderer() { return app.renderer; }

void imgui_sdl3_shutdown() {
    const auto current = ImGui::GetCurrentContext();
    if (app.context) {
        ImGui::SetCurrentContext(app.context);
        if (app.backends) {
            ImGui_ImplSDLRenderer3_Shutdown();
            ImGui_ImplSDL3_Shutdown();
        }
        ImGui::DestroyContext(app.context);
    }
    ImGui::SetCurrentContext(current == app.context ? app.previous : current);
    SDL_DestroyRenderer(app.renderer);
    SDL_DestroyWindow(app.window);
    if (app.video) SDL_QuitSubSystem(SDL_INIT_VIDEO);
    app = {};
}

bool imgui_sdl3_init(const char * title, int width, int height) {
    if (app.context) {
        ImGui::SetCurrentContext(app.context);
        return true;
    }
    if (width <= 0 || height <= 0)
        return SDL_SetError("ImGui window dimensions must be positive");
    SDL_SetMainReady();
    if (!SDL_InitSubSystem(SDL_INIT_VIDEO)) return false;
    app.video = true;
    app.previous = ImGui::GetCurrentContext();
    app.window = SDL_CreateWindow(title, width, height,
        SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY);
    if (app.window) app.renderer = SDL_CreateRenderer(app.window, nullptr);
    if (app.renderer) {
        app.context = ImGui::CreateContext();
        ImGui::SetCurrentContext(app.context);
        app.backends = ImGui_SDL3_Init(app.window, app.renderer);
        if (app.backends) return true;
    }
    const auto error = std::string(SDL_GetError());
    imgui_sdl3_shutdown();
    return SDL_SetError("%s", error.c_str());
}

void imgui_sdl3_sync_focus() {
    if (!app.context || (app.real_input && !app.sync_focus)) return;
    ImGui::SetCurrentContext(app.context);
    ImGui::GetIO().AddFocusEvent(!app.real_input
        || (SDL_GetWindowFlags(app.window) & SDL_WINDOW_INPUT_FOCUS));
    app.sync_focus = false;
}

static bool is_input_event(Uint32 type) {
    return (type >= SDL_EVENT_KEY_DOWN && type <= SDL_EVENT_KEYBOARD_REMOVED)
        || (type >= SDL_EVENT_MOUSE_MOTION && type <= SDL_EVENT_MOUSE_REMOVED)
        || (type >= SDL_EVENT_FINGER_DOWN && type <= SDL_EVENT_FINGER_CANCELED)
        || type == SDL_EVENT_WINDOW_FOCUS_GAINED
        || type == SDL_EVENT_WINDOW_FOCUS_LOST;
}

bool imgui_sdl3_begin_frame(bool real_input) {
    if (!app.context || app.closed) return false;
    ImGui::SetCurrentContext(app.context);
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
        if (event.type == SDL_EVENT_QUIT
            || (event.type == SDL_EVENT_WINDOW_CLOSE_REQUESTED
                && event.window.windowID == SDL_GetWindowID(app.window)))
            app.closed = true;
        if (real_input || !is_input_event(event.type))
            ImGui_ImplSDL3_ProcessEvent(&event);
    }
    if (app.closed) return false;
    ImGui_ImplSDLRenderer3_NewFrame();
    ImGui_ImplSDL3_NewFrame();
    if (real_input != app.real_input) {
        app.real_input = real_input;
        app.sync_focus = true;
    }
    imgui_sdl3_sync_focus();
    return true;
}

bool imgui_sdl3_end_frame() {
    if (!app.context || app.closed) return false;
    ImGui::SetCurrentContext(app.context);
    if (!SDL_SetRenderDrawColor(app.renderer, 26, 26, 31, 255)
        || !SDL_RenderClear(app.renderer)) return false;
    ImGui_SDL3_Render(app.renderer);
    return SDL_RenderPresent(app.renderer);
}

bool imgui_sdl3_maximize() {
    return app.window && SDL_MaximizeWindow(app.window);
}

bool imgui_sdl3_toggle_fullscreen() {
    return app.window && SDL_SetWindowFullscreen(app.window,
        !(SDL_GetWindowFlags(app.window) & SDL_WINDOW_FULLSCREEN));
}

class Module_imgui_app_sdl3 : public Module {
    bool initialized = false;
public:
    Module_imgui_app_sdl3() : Module("imgui_app_sdl3") {}
    bool initDependencies() override {
        if (initialized) return true;
        auto sdl = Module::require("sdl3");
        auto imgui = Module::require("imgui");
        if (!sdl || !imgui || !sdl->initDependencies()
            || !imgui->initDependencies()) return false;
        initialized = true;
        ModuleLibrary lib(this);
        lib.addBuiltInModule();
        addBuiltinDependency(lib, sdl);
        addBuiltinDependency(lib, imgui);
#define BIND(F) addExtern<DAS_BIND_FUN(F)>(*this, lib, #F, \
    SideEffects::worstDefault, #F)
        BIND(imgui_sdl3_init);
        BIND(imgui_sdl3_context);
        BIND(imgui_sdl3_window);
        BIND(imgui_sdl3_renderer);
        BIND(imgui_sdl3_begin_frame);
        BIND(imgui_sdl3_sync_focus);
        BIND(imgui_sdl3_end_frame);
        BIND(imgui_sdl3_shutdown);
        BIND(imgui_sdl3_maximize);
        BIND(imgui_sdl3_toggle_fullscreen);
#undef BIND
        addExtern<DAS_BIND_FUN(SDL_GetError)>(*this, lib, "imgui_sdl3_error",
            SideEffects::worstDefault, "SDL_GetError");
        verifyAotReady();
        return true;
    }
    ModuleAotType aotRequire(TextWriter & tw) const override {
        tw << "#include \"imgui_sdl3.h\"\n";
        return ModuleAotType::cpp;
    }
};

}

REGISTER_MODULE_IN_NAMESPACE(Module_imgui_app_sdl3, das);
namespace das {
REGISTER_DYN_MODULE(Module_imgui_app_sdl3, Module_imgui_app_sdl3);
}
