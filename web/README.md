# dasSDL3 Web examples

Single-thread wasm32 interpreter profile: Hello, moving square, keyboard/mouse, BMP
textures, streaming texture, render target, indexed geometry and queued audio. Uses the same SDL boost functions and sdl_try as desktop; SDL main
callbacks replace the blocking loop. SDL 3.4.22, daScript pinned submodule,
Emscripten 5.0.3, single thread, SIMD and native Wasm exceptions.

## Build on Windows

Install emsdk separately, then in cmd.exe:

```bat
call C:\src\emsdk\emsdk_env.bat
cd /d C:\src\dasSDL3
web\build.cmd
```

CMake 3.24+, Ninja and Python are needed. If Ninja is not in PATH, pass
`-DCMAKE_MAKE_PROGRAM=C:/path/to/ninja.exe` to build.cmd. The first configure
fetches SDL release-3.4.22 by default. Pass `-DDASSDL3_SDL_SOURCE=spiiin` to build.cmd
for the [SDL fork](../README.md#choosing-the-sdl-source). Supply a local checkout with
`-DFETCHCONTENT_SOURCE_DIR_SDL3=C:/path/to/SDL`. Windows developer binaries are
not required by the web build; LLVM/dasClangBind are not linked into the browser.
Upstream library/runtime output paths are redirected into build/web.
On Windows the post-build step resets only the generated JS file ACL to inherit
from its output directory. Emscripten moves this file from a private temporary
directory; without resetting inheritance another local HTTP-server account may
get access denied (reported as HTTP 404). Repository/source ACLs are unchanged.

```powershell
python -m http.server 8080 --bind 127.0.0.1 --directory build/web/site
```

Open http://localhost:8080/. Do not open HTML through file://. Serve .wasm as
application/wasm. Keep the JS/WASM/data files together. The first profile needs
no SharedArrayBuffer or COOP/COEP. No deployment is performed by build.cmd.

## Bindings

`tools/bindings-web.json` is an explicit subset. It does not claim coverage of
all desktop APIs or HID/GPU. Saved files are web/generated; regenerate with:

```powershell
python web/generate.py --emsdk C:/src/emsdk --sdl-include test-app/build/_deps/sdl3-src/include
python web/generate.py --emsdk C:/src/emsdk --sdl-include test-app/build/_deps/sdl3-src/include --check
```

The shared Python/Clang generator now accepts target/sysroot arguments, policy
and output paths. CppGenBind wasm support and the full platform census remain
follow-ups. The native Windows generator defaults remain unchanged.

## Lifecycle

Each script exports app_init():int, app_frame():int, app_event(event:SDL_Event):int
and app_quit():void. Integer results are host lifecycle signals: 0 continue,
positive finish, negative failure. Script work uses Result/Option; its entry
points report the error once and translate to a lifecycle signal.

The native runner owns Program/Context/ModuleGroup until SDL_AppQuit. Events are
borrowed synchronously. There are no retained stack blocks. app_quit runs also
for partial app_init failure, once valid entry points have been checked.
Resources across frames live in the example's state and are released in quit.
SDL 3.4.16 leaves an AudioContext open after playback closure because its backend
creates an unused recording placeholder. After full SDL_Quit, the web host closes
any remaining context. This host-only compatibility cleanup never closes devices
during a running session and does not modify upstream SDL.
Defer/with_* remain valid inside synchronous operations, not across returned
callbacks. Arbitrary panic/page close is not a defer cleanup guarantee.
Stop requests SDL's next iteration to exit. Restart stops first and reloads the
page, so it creates a new WASM instance. It does not re-enter a shut-down runtime.

No SDL_GPU WebGPU backend exists in pinned SDL. These pages use SDL Renderer
through WebGL; they are not ports of the native GPU examples. Browser
filesystem persistence, full event variants and workers are future work. The example
runner remains interpreted; AOT consumers can use the wasm32 header described below.

## SDL 3.4.22 validation

The wasm32 snapshot and Release build were regenerated with Emscripten 5.0.3.
Headless Edge passed 35 checks across `tests/web/test_browser.py`,
`test_lifecycle.py` and `test_opengl.py` (15, 14 and 6 respectively).
The Firefox results below apply to the previous release.

## SDL 3.4.16 validation (2026-09-26)

Release rebuild passed with Emscripten 5.0.3 and the existing -O1 link profile.
Edge and Firefox each passed the 15 Renderer/audio/lifecycle scenarios below and
six OpenGL scenarios in tests/web/test_opengl.py (42 total). Audio tests retained
the closed-context assertion after Stop and absent-context assertion after a
partial-init error. See [api coverage](../docs/api-coverage.md).

## Initial validation (2026-09-22)

All eight pages passed in Edge/Chromium and Firefox using Playwright: 15 scenarios
per browser (8 pages + 7 injected failures). Tests check foreground pixels,
changing streaming pixels, keyboard/mouse delivery, resize, Stop/Restart,
compile errors, missing BMP, frame errors, render-target restoration on Err,
short RGBA storage and invalid geometry indices. Audio tests inspect nonzero
PCM in the actual Web Audio output buffer, a running AudioContext, closure on
Stop and partial-init failure, and successful restart. No microphone is used.
Normal/failed initialization or frame completion calls script quit once;
compile failure before entry initialization does not call an uninitialized quit.
All four new scripts also compile with the native interpreter (no native I/O).
Firefox required an unsandboxed test launch on the development machine.
Safari/WebKit, physical speaker output, Web GPU and Web AOT remain unvalidated.

Current SDL policy: 66 generated raw functions, 7 opaque types, 11 records, seven enums
and 412 constants. The upstream daScript OpenGL module is linked separately; its
GL declarations do not count as SDL coverage. Necessary ref/copy adapters reuse the desktop headers.
This is a bootstrap subset, not a complete Web declaration census.

The validated local artifact uses Release C++ compilation with the faster
`-DCMAKE_EXE_LINKER_FLAGS=-O1` link setting: approximately 28.5 MB WASM, 4.36 MB
data and 0.52 MB JS before compression. Omit/clear that cache option for the
normal Release (-O3) link; it takes much longer. Size varies with optimization. Serve gzip/Brotli for deployment. No performance
claim is made for large scripts or mobile devices.

```powershell
python -m venv build/web-tests
build/web-tests/Scripts/python -m pip install playwright pillow
build/web-tests/Scripts/python tests/web/test_browser.py --browser edge --url http://localhost:8080
build/web-tests/Scripts/python -m playwright install firefox
build/web-tests/Scripts/python tests/web/test_browser.py --browser firefox --url http://localhost:8080
```

Web source files are independent of the desktop main(smoke) entry points.
Pages 05-08 reuse the desktop pixels, geometry and audio boost modules. Textures,
renderer and playback stream belong to the example until app_quit. Page 06 uses
sdl_scope/sdl_use to restore the previous render target even on a Result error.
The streaming example copies a CPU RGBA buffer every frame; it retains no lock.

Page 08 starts audio from the Start click after the runtime finishes loading.
It queues copied mono S16LE PCM (48 kHz, quiet 440 Hz), replenishing at most once
per frame below a 0.25-second threshold. This bounds queued data even if browser
audio is suspended. No script callback runs on an audio thread. Stop destroys
the stream and closes SDL's Web Audio context; Restart creates a fresh runtime.
If browser policy suspends audio, click the canvas to give another user gesture
or allow sound for this site. The page must not claim audible playback merely
because SDL accepted the queue. Tests inspect actual nonzero Web Audio output;
physical speakers remain a manual check. Recording/microphone access is not used.

Full platform inventory/CppGenBind, a standalone AOT example build workflow and remaining subsystems stay on the roadmap.

## OpenGL examples

[examples/web/opengl](../examples/web/opengl/README.md) adds two pages using the
existing pinned daScript `libDasModuleOpenGL`. The scripts `require opengl`; SDL
provides the ES 3.0 window/context and swap, while raw GL calls draw the image.
The target links with FULL_ES3 and MAX_WEBGL_VERSION=2. GLFW is not needed.
The SDL context subset here does not complete the deferred desktop GL/EGL P8.
Both GL pages and all four failure cases passed in Edge and Firefox (6 scenarios
per browser). Shader/program create/delete counts match on normal and failed
paths. The existing 15 SDL scenarios per browser are the regression suite.

```powershell
build/web-tests/Scripts/python tests/web/test_opengl.py --browser edge --url http://localhost:8080
build/web-tests/Scripts/python tests/web/test_opengl.py --browser firefox --url http://localhost:8080
```

## wasm32 AOT consumers (2026-09-27)

`module_web.cpp` now implements `aotRequire`, with the same adapters and generated
wasm32 types exposed by `sdl3_web_aot.h`. Consumers must generate their AOT C++ in
a wasm32 daScript runtime (for example under Node), then link that generated code
with this module. Windows x64 AOT output must not be reused as wasm32 output.
The existing example runner remains an interpreter; native Windows bindings and
SDK configuration are unchanged.

The Web policy also includes `SDL_Scancode` and `SDL_SetTextureScaleMode` with the
complete SDL 3.4.22 `SDL_ScaleMode` enum. Generated snapshots remain target-specific.
No NES algorithms or application state were added to the binding.

The adjacent dasNES consumer validates strict wasm32 AOT without interpreter
fallback in Edge and Firefox: eight NTSC ROMs, Renderer pixels, ~60 FPS, keyboard,
nonzero PCM in Web Audio output, pause/resume, Stop/Restart and invalid ROM paths.
Its generator includes every imported runtime boost module. See dasNES/web for
the callback frontend and build example. Physical speaker output and Safari are
not established by those browser checks.

The existing 15 Renderer/audio/lifecycle scenarios also passed in both Edge and
Firefox after these changes. Fault injection for target cleanup and invalid
geometry indices was made whitespace-independent, with explicit assertions that
the probes were inserted, so formatting examples does not silently skip tests.

## Shared lifecycle page

`09_lifecycle.html` runs the same `examples/lifecycle/01_square.das` as desktop.
It exports init/update/shutdown and optional exit_code; app_event handles browser
input because SDL's callback loop consumes events before polling. Legacy app_*
pages keep working. See [the lifecycle contract](../docs/lifecycle-and-live.md).
Run `tests/web/test_lifecycle.py --browser edge` (or firefox) with the same Python
environment and local server as the other browser tests.

The shared square also has a [standalone wasm32 AOT build](standalone/README.md):
no runtime compiler or interpreter fallback, host-side GC and separate browser
checks. The general example runner above retains its interpreter workflow.
