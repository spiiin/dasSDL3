# Stage an SDLActivity application's native library in the android-apk
# install component, which android/dassdl3.gradle packages. Gradle takes
# SDL's Java and native library from this stage, never from a Maven
# repository.
function(dassdl3_android_apk target)
    get_filename_component(root "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/.."
        ABSOLUTE)
    FetchContent_GetProperties(SDL3)
    set(jni "jniLibs/${CMAKE_ANDROID_ARCH_ABI}")
    install(TARGETS ${target} SDL3-shared
        LIBRARY DESTINATION "${jni}" COMPONENT android-apk)
    if(ANDROID_STL STREQUAL "c++_shared")
        set(stl "${CMAKE_SYSROOT}/usr/lib/${CMAKE_LIBRARY_ARCHITECTURE}")
        install(FILES "${stl}/libc++_shared.so"
            DESTINATION "${jni}" COMPONENT android-apk)
    endif()
    set(java "${sdl3_SOURCE_DIR}/android-project/app/src/main/java")
    install(DIRECTORY "${java}/" DESTINATION java COMPONENT android-apk
        FILES_MATCHING PATTERN "*.java")
    install(FILES "${root}/LICENSE"
        DESTINATION assets/notices/dasSDL3 COMPONENT android-apk)
    foreach(dep SDL daScript)
        install(DIRECTORY "${root}/licenses/${dep}/"
            DESTINATION "assets/notices/${dep}" COMPONENT android-apk)
    endforeach()
endfunction()
