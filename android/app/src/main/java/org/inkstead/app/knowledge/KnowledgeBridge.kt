// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.InkLibraryHandle
import java.util.Collections
import java.util.WeakHashMap

/**
 * Picks the M6 part of the core, the same way DocumentBridge picks the documents part.
 *
 * [NATIVE_KNOWLEDGE_CLASS] lives in `src/nativeknowledge/kotlin` and is only compiled when the
 * generated bindings carry the M6 API (see app/build.gradle.kts). With older bindings, or with
 * the stub core, everything here comes from [StubKnowledge].
 */
object KnowledgeBridge {
    internal const val NATIVE_KNOWLEDGE_CLASS = "org.inkstead.app.knowledge.NativeKnowledge"

    val core: KnowledgeCore by lazy { load() }

    private val libraries: MutableMap<InkLibraryHandle, KnowledgeLibrary> = Collections.synchronizedMap(WeakHashMap())

    /** The M6 calls for [library], made once per handle. */
    fun library(library: InkLibraryHandle): KnowledgeLibrary =
        libraries.getOrPut(library) { core.library(library) }

    internal fun load(className: String = NATIVE_KNOWLEDGE_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): KnowledgeCore {
        if (!coreIsNative) return StubKnowledge
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as KnowledgeCore
        } catch (e: ReflectiveOperationException) {
            StubKnowledge
        } catch (e: LinkageError) {
            StubKnowledge
        } catch (e: ClassCastException) {
            StubKnowledge
        }
    }
}
