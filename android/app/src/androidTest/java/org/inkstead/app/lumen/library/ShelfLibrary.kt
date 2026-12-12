// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.library

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import androidx.test.platform.app.InstrumentationRegistry
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.LocalDate
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.math.sin
import org.inkstead.app.audio.AudioBridge
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.knowledge.knowledge
import org.inkstead.app.looks.LooksBridge
import org.inkstead.app.ui.FlowLibrary

/** A disposable native library shared by the two dashboard tests. */
internal fun FlowLibrary.populateShelf() {
    val lib = repository.library
    lib.attachIndex(dir.resolve("index").apply { mkdirs() }.absolutePath)
    val looks = checkNotNull(LooksBridge.support?.service(lib))
    val colors = mapOf("Physics 201" to "orange", "Journal" to "green", "Thesis" to "blue",
        "Studio sketches" to "pink", "Recipes" to "yellow", "Lab group" to "purple")
    for ((folder, color) in colors) {
        val path = lib.createFolder("", folder).path
        looks.setFolderColor(path, color)
    }
    fun note(parent: String, name: String, text: String): String {
        val item = lib.createNote(parent, name)
        lib.openNote(item.path).apply { setText(text); save() }
        return item.path
    }
    val outline = note("Thesis", "Thesis outline", "# Thesis outline\n\n1. Introduction\n2. Research questions\n3. Methods\n4. Results\n5. Discussion\n6. Bibliography")
    val journal = note("Journal", "Morning pages", "# Morning pages\n\nFirst frost in the orchard. The pears are packed and the leaves are turning.")
    note("Recipes", "Sourdough", "# Sourdough\n\nFeed the starter in the morning. Fold the dough every half hour.")
    note("Physics 201", "Revision", "#flashcards/Physics\n\nWork::Force times distance\n\nPower::Work per unit time\n\nPressure::Force per unit area\n")
    val book = lib.createNotebookIn("Physics 201", "Lecture 14")
    val notebook = lib.openNotebook(checkNotNull(book.notebookId))
    val page = notebook.openPage(notebook.pages().first().id)
    for (n in 0..4) {
        page.addStroke(PenDefaults.defaultStyle(PenTool.Ballpoint), (0..160).map {
            InkPoint(60f + it * 3f, 160f + n * 82f + 32f * sin(it / (7f + n)), .8f, 1.2f, 0f, it * 8)
        })
    }
    page.save()
    // Keep the default jacket for the shelf. The notebook itself still contains real ink.
    val tone = dir.resolve("tone.aac")
    InstrumentationRegistry.getInstrumentation().context.assets.open("voice/tone.aac").use { input ->
        tone.outputStream().use { input.copyTo(it) }
    }
    checkNotNull(AudioBridge.support?.library(lib)).importRecording(notebook.id, tone.path, "Lecture 14 audio")
    val pdf = dir.resolve("Kinetic theory.pdf")
    val document = PdfDocument()
    try {
        val sheet = document.startPage(PdfDocument.PageInfo.Builder(612, 792, 1).create())
        val pen = Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize = 31f; isFakeBoldText = true }
        sheet.canvas.drawText("3. Kinetic theory", 40f, 64f, pen)
        pen.textSize = 19f
        pen.isFakeBoldText = false
        listOf("Pressure arises from collisions with the wall.", "Temperature measures the mean kinetic energy.",
            "The particles move independently in an ideal gas.", "Their speeds follow a distribution.",
            "The average velocity is zero at equilibrium.").forEachIndexed { index, text ->
            sheet.canvas.drawText(text, 40f, 120f + index * 36f, pen)
        }
        pen.color = Color.BLUE
        for (i in 0..150) sheet.canvas.drawCircle(45f + i * 3f, 490f - 115f * sin(i / 48f), 2f, pen)
        document.finishPage(sheet)
        pdf.outputStream().use(document::writeTo)
    } finally {
        document.close()
    }
    val chapter = lib.importFile(pdf.path, "Physics 201")
    val epub = dir.resolve("The Orchard.epub")
    writeBook(epub)
    val novel = lib.importFile(epub.path, "Journal")
    val day = LocalDate.now().toString()
    val knowledge = repository.knowledge
    val daily = knowledge.dailyNote(day)
    lib.openNote(daily.path).apply {
        setText("The lab results finally came in.\nCheck the sign of the change in volume.\nWalk first, then the lecture.\nCall home on Sunday.")
        save()
    }
    knowledge.todoAdd("todo.txt", "(A) Problem set 6, questions 1–4 +Physics due:$day")
    knowledge.todoAdd("todo.txt", "Email the supervisor +Thesis due:$day")
    knowledge.calendarAdd("calendar.txt", day, "09:00-10:30 Lecture 14 · Thermodynamics")
    knowledge.calendarAdd("calendar.txt", day, "13:00-15:00 Lab slot · Optical trap")
    knowledge.calendarAdd("calendar.txt", day, "16:30-17:00 Office hours")
    knowledge.calendarAdd("calendar.txt", day, "19:00 Feed the sourdough starter")
    listOf(outline, journal, novel.path, book.path, chapter.path).forEach(lib::markOpened)
}

private fun writeBook(file: File) = ZipOutputStream(file.outputStream()).use { zip ->
    fun entry(path: String, bytes: ByteArray) {
        zip.putNextEntry(ZipEntry(path))
        zip.write(bytes)
        zip.closeEntry()
    }
    entry("mimetype", "application/epub+zip".toByteArray())
    entry("META-INF/container.xml", """<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
        <rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>""".toByteArray())
    entry("book.opf", """<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
        <dc:identifier id="id">urn:example:orchard</dc:identifier><dc:title>The Orchard</dc:title>
        <dc:language>en</dc:language><meta name="cover" content="cover"/></metadata>
        <manifest><item id="cover" properties="cover-image" href="cover.png" media-type="image/png"/>
        <item id="one" href="one.xhtml" media-type="application/xhtml+xml"/></manifest>
        <spine><itemref idref="one"/></spine></package>""".toByteArray())
    entry("one.xhtml", """<html xmlns="http://www.w3.org/1999/xhtml"><head><title>The Orchard</title></head>
        <body><h1>The Orchard</h1><p>The first frost came on a Thursday.</p></body></html>""".toByteArray())
    val cover = Bitmap.createBitmap(480, 640, Bitmap.Config.ARGB_8888)
    Canvas(cover).apply {
        drawColor(Color.rgb(28, 67, 55))
        val pen = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(245, 220, 147)
            textSize = 52f
            textAlign = Paint.Align.CENTER
        }
        drawText("THE ORCHARD", 240f, 128f, pen)
        pen.style = Paint.Style.STROKE
        pen.strokeWidth = 3f
        for (r in 20..200 step 20) drawCircle(240f, 395f, r.toFloat(), pen)
    }
    entry("cover.png", ByteArrayOutputStream().apply { cover.compress(Bitmap.CompressFormat.PNG, 100, this) }.toByteArray())
    cover.recycle()
}
