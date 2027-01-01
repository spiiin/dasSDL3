#include "bundle_scripts.h"
#include <jni.h>

#define SDL_MAIN_USE_CALLBACKS 1
#include <SDL3/SDL_main.h>

DECLARE_MODULE(Module_dasSDL3);

namespace {
struct App {
    SDL_Window *window = nullptr;
    SDL_Renderer *renderer = nullptr;
};

bool checkScript() {
    using namespace das;
    auto access = make_smart<dassdl3_mobile::BundleAccess>();
    access->addFileSystem(new dassdl3_mobile::BundleScripts("app/"),
                          true, false);
    TextWriter log;
    ModuleGroup modules;
    CodeOfPolicies policy;
    policy.aot = policy.fail_on_no_aot = policy.tune_frozen = true;
    auto program = compileDaScript("app/hello.das", access, log, modules,
                                   policy);
    Context context(program->failed() ? 0 : program->getContextStackSize());
    if (program->failed() || !program->simulate(context, log)) {
        for (const auto &error : program->errors)
            log << reportError(error.at, error.what, error.extra,
                               error.fixme, error.cerr);
        return SDL_SetError("%s", log.str().c_str());
    }
    auto *entry = context.findFunction("check_platform");
    if (!entry || !entry->aot ||
        !verifyCall<bool>(entry->debugInfo, modules))
        return SDL_SetError("Missing strict AOT entry check_platform");
    const auto result = context.evalWithCatch(entry, nullptr);
    if (const auto *error = context.getException())
        return SDL_SetError("%s", error);
    return cast<bool>::to(result) ||
        SDL_SetError("check_platform returned false");
}

// The running activity is HelloActivity, from this application's own Java.
bool checkJava() {
    auto *env = static_cast<JNIEnv *>(SDL_GetAndroidJNIEnv());
    auto activity = static_cast<jobject>(SDL_GetAndroidActivity());
    if (!env || !activity) return false;
    jclass type = env->GetObjectClass(activity);
    jmethodID greeting =
        env->GetMethodID(type, "greeting", "()Ljava/lang/String;");
    jstring text = nullptr;
    if (greeting)
        text = static_cast<jstring>(env->CallObjectMethod(activity, greeting));
    bool ok = false;
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
    } else if (text) {
        const char *chars = env->GetStringUTFChars(text, nullptr);
        ok = chars && SDL_strcmp(chars, "Hello from Java") == 0;
        if (chars) env->ReleaseStringUTFChars(text, chars);
    }
    if (text) env->DeleteLocalRef(text);
    env->DeleteLocalRef(type);
    env->DeleteLocalRef(activity);
    return ok || SDL_SetError("HelloActivity.greeting() did not answer");
}
}

SDL_AppResult SDL_AppInit(void **state, int, char **) {
    auto *app = new App;
    *state = app;
    das::setDasRoot("app");
    NEED_ALL_DEFAULT_MODULES;
    NEED_MODULE(Module_dasSDL3);
    das::Module::Initialize();
    if (!SDL_Init(SDL_INIT_VIDEO) ||
        !SDL_CreateWindowAndRenderer("Hello dasSDL3", 640, 480, 0,
                                     &app->window, &app->renderer)) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "%s", SDL_GetError());
        return SDL_APP_FAILURE;
    }
    if (!checkScript() || !checkJava()) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION,
                     "dasSDL3 Android consumer FAIL: %s", SDL_GetError());
        return SDL_APP_FAILURE;
    }
    SDL_Log("dasSDL3 Android consumer PASS");
    return SDL_APP_CONTINUE;
}

SDL_AppResult SDL_AppIterate(void *state) {
    const auto &app = *static_cast<App *>(state);
    if (!SDL_SetRenderDrawColor(app.renderer, 24, 96, 192, 255) ||
        !SDL_RenderClear(app.renderer) || !SDL_RenderPresent(app.renderer)) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "%s", SDL_GetError());
        return SDL_APP_FAILURE;
    }
    return SDL_APP_CONTINUE;
}

SDL_AppResult SDL_AppEvent(void *, SDL_Event *event) {
    return event->type == SDL_EVENT_QUIT ? SDL_APP_SUCCESS : SDL_APP_CONTINUE;
}

void SDL_AppQuit(void *state, SDL_AppResult) {
    std::unique_ptr<App> app(static_cast<App *>(state));
    if (app) {
        if (app->renderer) SDL_DestroyRenderer(app->renderer);
        if (app->window) SDL_DestroyWindow(app->window);
        das::Module::Shutdown();
    }
    SDL_Quit();
}
