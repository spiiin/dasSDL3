#include "module_sdl3.h"

void das::Module_dasSDL3::registerPart1(ModuleLibrary & lib) {
    #define DASSDL3_REGISTRATION_PART 1
    #include DASSDL3_REGISTRATION_INCLUDE
}
