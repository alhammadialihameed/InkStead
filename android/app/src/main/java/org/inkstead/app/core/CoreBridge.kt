// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

/**
 * The one place the app talks to the Rust core.
 *
 * The core is reached through the Kotlin bindings that UniFFI generates, which load
 * `libinkstead_ffi.so` through JNA. Their package is set in core/crates/inkstead-ffi/uniffi.toml
 * (`org.inkstead.core`); UniFFI's default, `uniffi.inkstead_ffi`, is tried as well.
 *
 * Both are optional at build time. When the bindings were not generated, or the library is not
 * packaged for this ABI, the bridge reports a stub version instead of crashing. The bindings are
 * looked up by name so that the app compiles without them.
 */
object CoreBridge {

    /** The core version, and whether it came from the native library. */
    data class Version(val value: String, val isNative: Boolean)

    /** Shown when the native core is not available. */
    const val STUB_VERSION = "0.0.0"

    /** JVM classes that can hold the top-level functions of the generated `inkstead_ffi.kt`. */
    internal val BINDINGS_CLASSES = listOf(
        "org.inkstead.core.Inkstead_ffiKt",
        "uniffi.inkstead_ffi.Inkstead_ffiKt",
    )

    val version: Version by lazy { loadVersion() }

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
