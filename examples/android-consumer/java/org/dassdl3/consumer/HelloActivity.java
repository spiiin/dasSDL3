package org.dassdl3.consumer;

import org.libsdl.app.SDLActivity;

public final class HelloActivity extends SDLActivity {
    // main.cpp calls this through JNI.
    public String greeting() {
        return "Hello from Java";
    }
}
