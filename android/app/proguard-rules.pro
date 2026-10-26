# JNA and the UniFFI bindings are reached through reflection and from native code.
-keep class com.sun.jna.** { *; }
-keep class * implements com.sun.jna.** { *; }
-keep class org.inkstead.core.** { *; }
-keep class uniffi.inkstead_ffi.** { *; }
-dontwarn java.awt.**
# CoreBridge loads the adapter by name.
-keep class org.inkstead.app.core.NativeCore { *; }
