// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.inkstead.app.exchange.ImportFinding
import org.inkstead.app.exchange.ImportReport

/*
 * The logic behind the empty library and the import sheet of flow 1 (Empty library A1, Choose
 * app A1, Choose backup A1, Importing A2, Report A2): which apps the sheet lists, the search over
 * them, the "Get started" checklist, the progress line and what the report counts. No Android
 * here, so it is tested on the JVM; the words live in the string files.
 */

/** How an app's export is picked and read. */
enum class ImportPick {
    /** Files, read one by one like the library's Import always did (notebooks, PDFs, anything). */
    Files,

    /** A folder of Markdown notes, read by the core as a vault. */
    Folder,

    /** An Evernote `.enex` or a OneNote `.one`, `.onepkg` or `.mht`, one core import each. */
    AppExport,

    /** An Inkstead `.zip` from Export library or Export folder. */
    Archive,
}

/** What an import needs from this build. */
enum class ImportNeeds { Nothing, NotebookImporter, Exchange }

/**
 * The apps of the import sheet, in the order of the prototype's groups. [title] is the app's own
 * name (not translated); [initial] fills its tile.
 */
enum class ImportApp(
    val title: String,
    val initial: String,
    val group: ImportGroup,
    val pick: ImportPick,
    val needs: ImportNeeds,
    /** MIME types for the document picker; empty for a folder. */
    val types: List<String> = emptyList(),
) {
    Goodnotes("Goodnotes", "G", ImportGroup.Handwriting, ImportPick.Files, ImportNeeds.NotebookImporter, ANY),
    Notability("Notability", "N", ImportGroup.Handwriting, ImportPick.Files, ImportNeeds.NotebookImporter, ANY),
    OneNote("OneNote", "O", ImportGroup.Handwriting, ImportPick.AppExport, ImportNeeds.Exchange, ANY),
    Noteful("Noteful", "N", ImportGroup.Handwriting, ImportPick.Files, ImportNeeds.Nothing, PDF),
    StarNote("StarNote", "S", ImportGroup.Handwriting, ImportPick.Files, ImportNeeds.Nothing, PDF),
    Obsidian("Obsidian", "O", ImportGroup.Text, ImportPick.Folder, ImportNeeds.Exchange),
    Evernote("Evernote", "E", ImportGroup.Text, ImportPick.AppExport, ImportNeeds.Exchange, ANY),
    Niman("Niman", "N", ImportGroup.Text, ImportPick.Folder, ImportNeeds.Exchange),
    Other("Other files", "+", ImportGroup.Other, ImportPick.Files, ImportNeeds.Nothing),
    Inkstead("Inkstead", "I", ImportGroup.Other, ImportPick.Archive, ImportNeeds.Exchange, ANY),
    ;

    fun available(exchange: Boolean, notebookImporter: Boolean): Boolean = when (needs) {
        ImportNeeds.Nothing -> true
        ImportNeeds.NotebookImporter -> notebookImporter
        ImportNeeds.Exchange -> exchange
    }

    /** What comes in: notebooks from the handwriting apps, even as PDFs (Noteful, StarNote). */
    val bringsNotebooks: Boolean get() = group == ImportGroup.Handwriting

    /** Other-app export flows offer "I only have PDFs" as a direct shortcut to PDF import (flow 1). */
    val offersPdfFallback: Boolean get() = this != Other && this != Inkstead
}

// Goodnotes, Notability, OneNote and Evernote files have no MIME type most file managers know.
private val ANY = listOf("*/*")
private val PDF = listOf("application/pdf")
private val ZIP = listOf("application/zip", "application/x-zip-compressed")

enum class ImportGroup { Handwriting, Text, Other }

data class ImportAppGroup(val group: ImportGroup, val apps: List<ImportApp>)

object ImportApps {
    /**
     * The groups with the apps whose name, what-line or accepts-line holds [query] (any case,
     * spaces at the ends ignored); groups left empty are dropped. [words] gives an app's
     * translated what-line and accepts-line.
     */
    fun groups(query: String, apps: List<ImportApp>, words: (ImportApp) -> String): List<ImportAppGroup> {
        val needle = query.trim().lowercase()
        fun matches(app: ImportApp) = needle.isEmpty() || (app.title + " " + words(app)).lowercase().contains(needle)
        return ImportGroup.entries
            .map { g -> ImportAppGroup(g, apps.filter { it.group == g && matches(it) }) }
            .filter { it.apps.isNotEmpty() }
    }
}

/**
 * The "Get started" card of the empty library: where the library lives (done, it always lives
 * somewhere), bring notes over, write a first page, and use the notes on other devices (done
 * when sync or a cloud folder is on). Steps 2 and 3 are done once the library holds something,
 * and then the card is no longer shown.
 */
data class GetStarted(val hasNotes: Boolean, val syncOrFolder: Boolean) {
    val done: List<Boolean> get() = listOf(true, hasNotes, hasNotes, syncOrFolder)
    val doneCount: Int get() = done.count { it }
    val total: Int get() = done.size
    val fraction: Float get() = doneCount.toFloat() / total
}

/** The progress of a running import, item by item. */
data class ImportProgress(val done: Int, val total: Int) {
    /** The item being read now, from 1: "Notebook 3 of 12". */
    val current: Int get() = if (total <= 0) 0 else (done + 1).coerceAtMost(total)
    val percent: Int get() = if (total <= 0) 0 else (done * 100 / total).coerceIn(0, 100)

    /** One import call with no steps inside it: the line says "Reading the export" instead. */
    val counted: Boolean get() = total > 1

    /**
     * The sidebar's "Importing, 62%" while the import runs: never 100 before it is done (the
     * last item is still being written), and null for one import call with no steps inside it.
     */
    val runningPercent: Int? get() = if (counted) percent.coerceAtMost(99) else null
}

/** What the report's headline counts. */
enum class ImportUnit { Notebooks, Notes, Items }

/** A number in the report's tiles and what it counts. */
enum class StatKind { Notebooks, Notes, Items, Files, Pages, Strokes, Links }

data class ImportStat(val kind: StatKind, val count: Int, val skipped: Int = 0)

/**
 * What an import brought in, from the core's reports: notebook imports ([notebooks]), the core's
 * vault, archive and app-export imports ([exchange]) and plain files ([files]). [failed] are the
 * names of files that could not be read at all.
 */
data class ImportOutcome(
    val app: ImportApp,
    /** The folder the import went into: the new folder of a core import, else where Import was. */
    val folder: String,
    val notebooks: List<NotebookImportReport> = emptyList(),
    val exchange: List<ImportReport> = emptyList(),
    /** Every item that came in, in order, for the shelf. */
    val items: List<LibraryItem> = emptyList(),
    /** Plain files copied as they are (not notebooks). */
    val files: Int = 0,
    val failed: List<String> = emptyList(),
    /** Office files that could not be turned into PDFs, already as text; null when none. */
    val officeNote: String? = null,
    /** Duplicate items the user chose to skip during batch import. */
    val skippedDuplicates: List<String> = emptyList(),
    /** Password-protected archives skipped via "I don't know it". */
    val skippedPasswordArchives: List<String> = emptyList(),
    /** True when the user stopped the import early. */
    val stopped: Boolean = false,
    /** Recovered PDF ink stays on a PDF, even for handwriting app exports. */
    val includesPdf: Boolean = false,
) {
    private val notes get() = exchange.sumOf { it.notes }
    private val exchangeNotebooks get() = exchange.sumOf { it.notebooks }

    val unit: ImportUnit
        get() = when {
            exchange.isNotEmpty() -> when {
                exchangeNotebooks > 0 && notes == 0 -> ImportUnit.Notebooks
                notes > 0 && exchangeNotebooks == 0 -> ImportUnit.Notes
                else -> ImportUnit.Items
            }
            includesPdf -> ImportUnit.Items
            app.bringsNotebooks || (notebooks.isNotEmpty() && files == 0) -> ImportUnit.Notebooks
            else -> ImportUnit.Items
        }

    /** The headline's number: "12 notebooks are here". */
    val count: Int
        get() = when {
            exchange.isNotEmpty() -> when (unit) {
                ImportUnit.Notebooks -> exchangeNotebooks
                ImportUnit.Notes -> notes
                ImportUnit.Items -> notes + exchangeNotebooks + exchange.sumOf { it.files }
            }
            else -> notebooks.size + files
        }

    val stats: List<ImportStat>
        get() = buildList {
            if (exchange.isNotEmpty()) {
                add(ImportStat(StatKind.Notes, notes))
                if (exchangeNotebooks > 0) add(ImportStat(StatKind.Notebooks, exchangeNotebooks))
                add(ImportStat(StatKind.Files, exchange.sumOf { it.files }))
                val links = exchange.sumOf { it.relinked }
                if (links > 0) add(ImportStat(StatKind.Links, links))
                return@buildList
            }
            if (unit == ImportUnit.Notebooks) {
                add(ImportStat(StatKind.Notebooks, notebooks.size + files, failed.size))
            } else {
                add(ImportStat(StatKind.Items, notebooks.size + files, failed.size))
            }
            if (notebooks.isNotEmpty()) {
                add(ImportStat(StatKind.Pages, notebooks.sumOf { it.pages }))
                add(ImportStat(StatKind.Strokes, notebooks.sumOf { it.strokes }))
            }
        }

    /** The core's findings of every vault, archive and app export, merged by kind. */
    val findings: List<ImportFinding>
        get() = exchange.flatMap { ImportFinding.list(it) }
            .groupBy { it.id }
            .map { (id, list) -> ImportFinding(id, list.sumOf { it.count }, list.flatMap { it.entries }) }

    /** The notebooks that came over with something to look at. */
    val notebooksWithIssues: List<NotebookImportReport> get() = notebooks.filter { it.issues.isNotEmpty() }

    /** "N things need a look": one row per finding, per notebook with issues, for the failures, skipped items and Office files. */
    val lookCount: Int
        get() = findings.size +
            notebooksWithIssues.size +
            (if (failed.isNotEmpty()) 1 else 0) +
            (if (skippedDuplicates.isNotEmpty()) 1 else 0) +
            (if (skippedPasswordArchives.isNotEmpty()) 1 else 0) +
            (if (officeNote != null) 1 else 0)
}

/** User choice when an imported item matches one already in the target folder (flow 1). */
enum class ImportDuplicateChoice { Skip, ImportAnyway }

/** Pending duplicate question during batch import. */
data class ImportDuplicatePrompt(
    val name: String,
    /** How many other duplicates remain in the current batch after this item. */
    val remainingDuplicates: Int,
)

/** Applies a duplicate decision to one item and optionally remembers it for the rest of the batch. */
class ImportDuplicateBatchState {
    var rememberedChoice: ImportDuplicateChoice? = null
        private set

    fun resolve(prompt: () -> Pair<ImportDuplicateChoice, Boolean>): ImportDuplicateChoice {
        rememberedChoice?.let { return it }
        val (choice, applyToRest) = prompt()
        if (applyToRest) rememberedChoice = choice
        return choice
    }

    suspend fun resolveAsync(prompt: suspend () -> Pair<ImportDuplicateChoice, Boolean>): ImportDuplicateChoice {
        rememberedChoice?.let { return it }
        val (choice, applyToRest) = prompt()
        if (applyToRest) rememberedChoice = choice
        return choice
    }
}

/** Pure duplicate name matching for batch imports (case-insensitive stem or full file name). */
object ImportDuplicateMatcher {
    fun normalize(name: String): String {
        val trimmed = name.trim()
        val stem = trimmed.substringBeforeLast('.', trimmed)
        return (if (stem.isNotEmpty()) stem else trimmed).lowercase()
    }

    fun isDuplicate(name: String, existingNormalized: Set<String>): Boolean =
        normalize(name) in existingNormalized || name.trim().lowercase() in existingNormalized

    fun existingSet(names: Iterable<String>): Set<String> = buildSet {
        for (n in names) {
            val trimmed = n.trim().lowercase()
            if (trimmed.isNotEmpty()) {
                add(trimmed)
                add(normalize(n))
            }
        }
    }

    /** Counts how many items strictly after [index] in [incomingNames] also match [existingNormalized]. */
    fun remainingDuplicatesAfter(index: Int, incomingNames: List<String>, existingNormalized: Set<String>): Int {
        var count = 0
        for (j in (index + 1) until incomingNames.size) {
            if (isDuplicate(incomingNames[j], existingNormalized)) count++
        }
        return count
    }
}

/** User response to a password-protected archive prompt (flow 1). */
sealed interface ArchivePasswordDecision {
    data class Submit(val password: String) : ArchivePasswordDecision
    /** "I don't know it": skip this archive and continue importing the remaining files. */
    data object SkipUnknown : ArchivePasswordDecision
    data object Cancel : ArchivePasswordDecision
}

/** Detects encrypted standard `.zip` archives by inspecting local file header general purpose bit 0. */
object ZipEncryptionDetector {
    private const val LOCAL_HEADER_SIG_0: Byte = 0x50 // 'P'
    private const val LOCAL_HEADER_SIG_1: Byte = 0x4B // 'K'
    private const val LOCAL_HEADER_SIG_2: Byte = 0x03
    private const val LOCAL_HEADER_SIG_3: Byte = 0x04

    fun isPasswordProtectedZip(file: java.io.File): Boolean {
        if (!file.isFile || !file.name.lowercase().endsWith(".zip")) return false
        return runCatching {
            file.inputStream().use { input ->
                val head = ByteArray(30)
                val read = input.read(head)
                if (read < 8) false else isPasswordProtectedZipBytes(head.copyOf(read))
            }
        }.getOrDefault(false)
    }

    fun isPasswordProtectedZipBytes(bytes: ByteArray): Boolean {
        if (bytes.size < 8) return false
        if (bytes[0] != LOCAL_HEADER_SIG_0 ||
            bytes[1] != LOCAL_HEADER_SIG_1 ||
            bytes[2] != LOCAL_HEADER_SIG_2 ||
            bytes[3] != LOCAL_HEADER_SIG_3
        ) {
            return false
        }
        val flags = (bytes[6].toInt() and 0xFF) or ((bytes[7].toInt() and 0xFF) shl 8)
        return (flags and 0x0001) != 0
    }
}

/** Primary action shown on the active import banner: Decide when paused for user input, else Show progress. */
enum class ImportBannerAction { ShowProgress, Decide }

/** Snapshot of an in-progress import for the app-level progress banner (flow 1). */
data class ActiveImportBannerState(
    val progress: ImportProgress,
    val needsDecision: Boolean,
    val stopping: Boolean = false,
) {
    val action: ImportBannerAction
        get() = if (needsDecision) ImportBannerAction.Decide else ImportBannerAction.ShowProgress
}
