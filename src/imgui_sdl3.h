#pragma once

#include "daScript/daScript.h"
#include <imgui.h>
#include <SDL3/SDL.h>
#include <backends/imgui_impl_sdl3.h>
#include <backends/imgui_impl_sdlrenderer3.h>

namespace das {
DAS_MOD_API bool imgui_sdl3_init(const char * title, int width, int height);
DAS_MOD_API ImGuiContext * imgui_sdl3_context();
DAS_MOD_API SDL_Window * imgui_sdl3_window();
DAS_MOD_API SDL_Renderer * imgui_sdl3_renderer();
DAS_MOD_API bool imgui_sdl3_begin_frame(bool real_input);
DAS_MOD_API void imgui_sdl3_sync_focus();
DAS_MOD_API bool imgui_sdl3_end_frame();
DAS_MOD_API void imgui_sdl3_shutdown();
DAS_MOD_API bool imgui_sdl3_maximize();
DAS_MOD_API bool imgui_sdl3_toggle_fullscreen();
}
