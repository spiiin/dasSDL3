#pragma once
#include <SDL3/SDL.h>
#include "daScript/daScript.h"
struct SDL_HitTestBinding {
    SDL_Window * window=nullptr;
    const das::Block * callback=nullptr;
    das::Context * context=nullptr;
    das::LineInfoArg * at=nullptr;
    bool active=false;
};
