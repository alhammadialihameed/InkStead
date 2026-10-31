// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.InkLibraryHandle
import java.util.Collections
import java.util.WeakHashMap

/**
 * Picks the M7 part of the core, the same way KnowledgeBridge picks the M6 part.
 *
 * [NATIVE_STUDY_CLASS] lives in `src/nativestudy/kotlin` and is only compiled when the generated
 * bindings carry the M7 API (see app/build.gradle.kts). With older bindings, or with the stub
 * core, everything here comes from [StubStudy].
 */
object StudyBridge {
    internal const val NATIVE_STUDY_CLASS = "org.inkstead.app.study.NativeStudy"

    val core: StudyCore by lazy { load() }

    private val libraries: MutableMap<InkLibraryHandle, StudyLibrary> = Collections.synchronizedMap(WeakHashMap())

    /** The M7 calls for [library], made once per handle. */
    fun library(library: InkLibraryHandle): StudyLibrary =
        libraries.getOrPut(library) { core.library(library) }

    internal fun load(className: String = NATIVE_STUDY_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): StudyCore {
        if (!coreIsNative) return StubStudy
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as StudyCore
        } catch (e: ReflectiveOperationException) {
            StubStudy
        } catch (e: LinkageError) {
            StubStudy
        } catch (e: ClassCastException) {
            StubStudy
        }
    }
}

/** The M7 calls for the repository's library. Touches the library, so not on the main thread. */
val InkRepository.study: StudyLibrary get() = StudyBridge.library(library)

/** Runs [block] on the M7 calls off the main thread, like [InkRepository.io]. */
suspend fun <T> InkRepository.studying(block: StudyLibrary.() -> T): T =
    withContext(Dispatchers.IO) { StudyBridge.library(library).block() }
