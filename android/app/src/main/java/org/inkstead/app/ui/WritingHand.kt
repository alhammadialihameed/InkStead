// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

/*
 * The writing hand of flow 11 (UI-06) and the first run's steps. No Android imports, so the
 * rules are tested on the JVM.
 */

/**
 * Settings › Pen and handwriting › Writing hand. Stays on this device. Not set means right, and
 * the editor keeps the layout it always had.
 */
enum class WritingHand(val stored: String) {
    Left("left"),
    Right("right"),
    ;

    companion object {
        fun fromStored(value: String?): WritingHand? = entries.firstOrNull { it.stored == value }
    }
}

/** Where the pen box and the other pop-ups over the page sit. */
enum class PopoverSide { Left, Center, Right }

/**
 * What opens beside the page moves away from the writing hand: the side panel (pages, outline,
 * layers) and the pop-ups over the page. Sides are physical, so they mean the same in Arabic.
 */
object HandSides {
    /**
     * Whether the side panel sits on the physical right. Not set keeps today's layout: the panel
     * at the start of the reading direction.
     */
    fun panelOnRight(hand: WritingHand?, rtl: Boolean): Boolean = when (hand) {
        null -> rtl
        WritingHand.Right -> false
        WritingHand.Left -> true
    }

    /** Whether the panel comes after the page in a row laid out in the reading direction. */
    fun panelAtEnd(hand: WritingHand?, rtl: Boolean): Boolean = panelOnRight(hand, rtl) != rtl

    /** The pen box and tool pop-ups: away from the hand, in the middle when not set. */
    fun popover(hand: WritingHand?): PopoverSide = when (hand) {
        null -> PopoverSide.Center
        WritingHand.Right -> PopoverSide.Left
        WritingHand.Left -> PopoverSide.Right
    }
}

/**
 * The first run's palm guess (flow 11): a resting palm lies on the side of the hand that holds
 * the pen. [penX] and [palmX] are physical x positions on the screen.
 */
object PalmGuess {
    fun hand(penX: Float, palmX: Float): WritingHand = if (palmX >= penX) WritingHand.Right else WritingHand.Left
}

/** The first run's steps (flow 11): what the header says, and which steps can be skipped. */
enum class FirstRunStep { Welcome, Library, Hand, Sync }

object FirstRunSteps {
    /**
     * "Step n of m": the welcome and the library choice are step 1, hand and pen step 2, sync
     * step 3. A library in a folder or from another device has no sync step here.
     */
    fun label(step: FirstRunStep, withSync: Boolean): Pair<Int, Int> {
        val total = if (withSync) 3 else 2
        return when (step) {
            FirstRunStep.Welcome, FirstRunStep.Library -> 1 to total
            FirstRunStep.Hand -> 2 to total
            FirstRunStep.Sync -> 3 to total
        }
    }

    /** Every step but the library choice can be skipped; the welcome only goes on. */
    fun canSkip(step: FirstRunStep): Boolean = step == FirstRunStep.Hand || step == FirstRunStep.Sync
}

/**
 * The name of a stylus as the first run shows it (flow 11): the system's device name, when it is
 * one a person would know. A pen paired over Bluetooth or USB keeps its name ("Galaxy S Pen Pro");
 * a screen's own digitizer is named for the driver ("sec_e-pen", "uinput-goodix", "Wacom HID
 * 52B9 Pen"), and then the app says "Your pen" instead.
 */
object PenNames {
    private val technical = Regex("""(?i)(^uinput|^virtual|_|hid\b|touch|digitizer|\bi2c\b|\bspi\b|^input|ts$|\d{3,}|0x)""")

    fun shown(name: String?, external: Boolean): String? {
        val clean = name?.trim()?.replace(Regex("\\s+"), " ").orEmpty()
        if (clean.length !in 2..40) return null
        if (!clean.any { it.isLetter() }) return null
        if (technical.containsMatchIn(clean)) return null
        // A built-in digitizer needs a word that says it is a pen and a name of more than one word.
        if (!external && (!clean.contains(' ') || !Regex("(?i)pen|stylus|pencil").containsMatchIn(clean))) return null
        return clean
    }
}
