#pragma once
#include "daScript/daScript.h"
#include "daScript/ast/ast_handle.h"
#include "sdl3_adapters.h"
#include "sdl3_input.h"
#include "sdl3_controller_events.h"
#include "sdl3_peripherals.h"
#include "sdl3_keyboard_mouse.h"
#include "sdl3_joystick_gamepad.h"
#include "sdl3_event_queue.h"
#include "sdl3_event_lists.h"
#include "sdl3_filesystem.h"
#include "sdl3_iostream.h"
#include "sdl3_storage.h"
#include "sdl3_asyncio.h"
#include "sdl3_event_callbacks.h"
#include "sdl3_native_callbacks.h"
#include "sdl3_audio.h"
#include "sdl3_audio_devices.h"
#include "sdl3_audio_stream_controls.h"
#include "sdl3_audio_final.h"
#include "sdl3_camera.h"
#include "sdl3_synchronization.h"
#include "sdl3_thread_atomic.h"
#include "sdl3_process_loadso.h"
#include "sdl3_platform_services.h"
#include "sdl3_common_api.h"
#include "sdl3_gl_egl.h"
#include "sdl3_vulkan_metal.h"
#include "sdl3_pixels.h"
#include "sdl3_geometry.h"
#include "sdl3_gpu.h"
#include "sdl3_gpu_swapchain.h"
#include "sdl3_gpu_transfer.h"
#include "sdl3_gpu_texture_transfer.h"
#include "sdl3_gpu_image.h"
#include "sdl3_gpu_recording.h"
#include "sdl3_gpu_utilities.h"
#include "sdl3_gpu_volume.h"
#include "sdl3_gpu_fences.h"
#include "sdl3_gpu_native.h"
#include "sdl3_gpu_native_data.h"
#include "sdl3_properties.h"
#include "sdl3_init_hints.h"
#include "sdl3_diagnostics.h"
#include "sdl3_video.h"
#include "sdl3_window.h"
#include "sdl3_window_io.h"
#include "sdl3_renderer_primitives.h"
#include "sdl3_renderer_state.h"
#include "sdl3_renderer_presentation.h"
#include "sdl3_texture_state.h"
#include "sdl3_texture_transfer.h"
#include "sdl3_pixel_views.h"
#include "sdl3_renderer_yuv_blend.h"
#include "sdl3_renderer_operations.h"
#include "sdl3_renderer_final_api.h"
#include "sdl3_surface_state.h"
#include "sdl3_surface_pixels.h"
#include "sdl3_render_surface_34.h"
#include "sdl3_remaining_34.h"
#include "sdl3_rect.h"
#include "sdl3_callback_types.h"
#ifndef DASSDL3_TYPES_INCLUDE
#define DASSDL3_TYPES_INCLUDE "generated/sdl3_types.inc"
#endif
#ifndef DASSDL3_REGISTRATION_INCLUDE
#define DASSDL3_REGISTRATION_INCLUDE "generated/sdl3_functions.inc"
#endif
#include DASSDL3_TYPES_INCLUDE
#include "sdl3_texture_load.h"
#include "sdl3_clipboard_hittest.h"
#include "sdl3_result_adapters.h"
#include "generated/gpu_handle_adapters.h"
static_assert(SDL_VERSION == 3004016, "Regenerate and test bindings when updating SDL3");

namespace das {
// Compilers take far longer over one function of every registration than over
// several, so each member registers a part, in the order the constructor calls.
class Module_dasSDL3 : public Module {
public:
    #ifdef DASSDL3_AOT_HEADER
    ModuleAotType aotRequire(TextWriter & tw) const override {
        tw << "#include \"" << DASSDL3_AOT_HEADER << "\"\n";
        return ModuleAotType::cpp;
    }
    #endif
    Module_dasSDL3();
private:
    // The generated registration, a part compiled by each module_sdl3_part*.cpp.
    void registerPart0(ModuleLibrary & lib);
    void registerPart1(ModuleLibrary & lib);
    void registerPart2(ModuleLibrary & lib);
    void registerPart3(ModuleLibrary & lib);
    void registerPart4(ModuleLibrary & lib);
    void registerPart5(ModuleLibrary & lib);
    // The adapters' registration.
    void registerRendering(ModuleLibrary & lib);
    void registerSystem(ModuleLibrary & lib);
    void registerGpu(ModuleLibrary & lib);
    void registerDevices(ModuleLibrary & lib);
    void registerStorage(ModuleLibrary & lib);
    void registerProbes(ModuleLibrary & lib);
    void registerEvents(ModuleLibrary & lib);
};
}
