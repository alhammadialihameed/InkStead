// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.StubCore

/**
 * The one place the app decides which core it talks to.
 *
 * The Rust core is reached through the Kotlin bindings that UniFFI generates, which load
 * `libinkstead_ffi.so` through JNA. Their package is set in core/crates/inkstead-ffi/uniffi.toml
 * (`org.inkstead.core`). [NativeCore] adapts them to [InkCore]; it lives in `src/native/kotlin`
 * and is only compiled when scripts/build-core.sh has generated bindings with the M1 API.
 *
 * Both are optional at build time. When NativeCore was not compiled, or the library is not
 * packaged for this ABI, the app uses [StubCore], an in-memory stand-in, instead of crashing.
 * Everything is looked up by name so that the app compiles without them.
 */
object CoreBridge {

    /** The core version, and whether it came from the native library. */
    data class Version(val value: String, val isNative: Boolean)

    /** Shown when the native core is not available. */
    const val STUB_VERSION = StubCore.STUB_VERSION

    /** The adapter in src/native/kotlin, compiled only with the bindings. */
    internal const val NATIVE_CORE_CLASS = "org.inkstead.app.core.NativeCore"

    /** JVM classes that can hold the top-level functions of the generated `inkstead_ffi.kt`. */
    internal val BINDINGS_CLASSES = listOf(
        "org.inkstead.core.Inkstead_ffiKt",
        "uniffi.inkstead_ffi.Inkstead_ffiKt",
    )

    /** The core for the editor and the library: native when packaged, the stub otherwise. */
    val core: InkCore by lazy { loadCore() }

    val version: Version by lazy {
        if (core.isNative) Version(core.version, isNative = true) else loadVersion()
    }

    internal fun loadCore(className: String = NATIVE_CORE_CLASS): InkCore =
        try {
            val instance = Class.forName(className).getField("INSTANCE").get(null) as InkCore
            // Touch the native library now, so a missing .so falls back here and not later.
            instance.version
            instance
        } catch (e: ReflectiveOperationException) {
            StubCore()
        } catch (e: LinkageError) {
            // JNA could not load libinkstead_ffi.so, or the bindings failed to initialise.
            StubCore()
        } catch (e: RuntimeException) {
            // The bindings threw while starting, for example a checksum mismatch between the
            // generated Kotlin and the packaged library.
            StubCore()
        }

    internal fun loadVersion(): Version =
        BINDINGS_CLASSES.firstNotNullOfOrNull { name -> loadVersion(name).takeIf { it.isNative } }
            ?: Version(STUB_VERSION, isNative = false)

    internal fun loadVersion(bindingsClass: String): Version =
        try {
            val value = Class.forName(bindingsClass).getMethod("coreVersion").invoke(null) as String
            Version(value, isNative = true)
        } catch (e: ReflectiveOperationException) {
            // Bindings missing, or the call threw (InvocationTargetException).
            Version(STUB_VERSION, isNative = false)
        } catch (e: LinkageError) {
            // JNA could not load libinkstead_ffi.so, or the bindings failed to initialise.
            Version(STUB_VERSION, isNative = false)
        }
}
