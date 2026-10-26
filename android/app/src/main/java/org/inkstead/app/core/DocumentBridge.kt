// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.document.DocumentSupport
import org.inkstead.app.document.StubDocuments

/**
 * Picks the documents part of the core (M3), the same way [CoreBridge] picks the core.
 *
 * [NATIVE_DOCUMENTS_CLASS] lives in `src/nativedoc/kotlin` and is only compiled when the
 * generated bindings carry the M3 document API (see app/build.gradle.kts), so older bindings
 * keep the M1 and M2 features native while PDFs fall back to [StubDocuments]. The native
 * adapter only works on a library the native core opened; with the stub core, documents are
 * stubs too.
 */
object DocumentBridge {
    internal const val NATIVE_DOCUMENTS_CLASS = "org.inkstead.app.core.NativeDocuments"

    val documents: DocumentSupport by lazy { load() }

    internal fun load(className: String = NATIVE_DOCUMENTS_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): DocumentSupport {
        if (!coreIsNative) return StubDocuments()
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as DocumentSupport
        } catch (e: ReflectiveOperationException) {
            StubDocuments()
        } catch (e: LinkageError) {
            StubDocuments()
        } catch (e: ClassCastException) {
            StubDocuments()
        }
    }
}
