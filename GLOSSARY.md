# Inkstead

A note app for handwriting, typed notes and documents on tablets, phones and desktops. This glossary fixes the
words for the things people do with the app.

## Touch input

**Pen**:
A stylus the device reports as one (Apple Pencil, an Android or HarmonyOS stylus). The pen always applies the
current tool and never scrolls or zooms.
_Avoid_: stylus, pencil (except when naming a product)

**Finger drawing**:
The per-device choice that one finger draws instead of scrolling. On by default until a pen has been seen on the
device; then off, and switchable from the toolbar.
_Avoid_: draw with finger mode, touch drawing

**Drawing stroke**:
A stroke made with the current tool by the pen, or by one finger while finger drawing is on.
_Avoid_: line, scribble

**Scroll**:
Moving the page or canvas with one finger (finger drawing off) or two fingers. A scroll never makes a stroke.
_Avoid_: pan, swipe (for this gesture)

**Pinch zoom**:
Changing the zoom with two fingers, around the point between them.
_Avoid_: magnify

**Hold to shape**:
Keeping a drawing stroke still at its end for a moment, which turns it into a straight line or a recognised shape.
Only drawing strokes can do this.
_Avoid_: straight line mode, shape snapping, ruler (the ruler is a separate tool)

**Held finger**:
A still finger resting on the page while the pen writes, or is about to; it changes the pen's stroke (by
default into a straight line). A finger on its own is never a held finger.
_Avoid_: finger modifier, modifier finger

**Palm**:
A large touch, or a finger touch while the pen is down or just lifted that is not a held finger. A palm is
ignored.
_Avoid_: accidental touch

**Object**:
Something placed on a page that is not ink: a text box, table, image, link, checkbox, tape or sticker. A finger
tap acts on an object even while one finger scrolls.
_Avoid_: element, item, widget

**Undo tap**:
A tap with two fingers; it undoes the last change. A tap with three fingers redoes.
_Avoid_: two-finger gesture

**Page width**:
The zoom at which a notebook page fills the width of the view. A double tap with one finger (two while finger
drawing is on) switches between page width and the previous zoom; on a whiteboard it fits everything.
_Avoid_: fit, zoom to fit (for notebooks)

**Page flow**:
How a notebook's pages follow each other: vertical (pages below each other, scrolling continuously) by default,
or horizontal (one page at a time, like a book).
_Avoid_: scroll mode, paging

## Design system

**Element**:
One finished piece of the design system that the apps show: a button, a switch, a flashcard, the recording bar.
Apps use elements; they never draw their own.
_Avoid_: widget, custom control, component (for app-made pieces)

**Part**:
One drawn piece of an element, with its own color: track, knob, label, edge, fill.
_Avoid_: layer, sub-element

**State**:
How an element looks at a moment: rest, hover, pressed, selected (or on), disabled, focused.
_Avoid_: mode, variant (a variant is a different element style, such as primary or quiet)

**Finished element**:
An element described and drawn for every part, every state, all six themes, left-to-right and Arabic, large text,
motion and reduced motion, what a screen reader says, and the native control it becomes on each platform.
_Avoid_: done, complete (without this meaning)

**Element page**:
The one description of a finished element, read top to bottom: purpose, parts, each part by state and theme,
Arabic, large text, motion, what a screen reader says, and each platform. Kept in the repository; any other copy
is a view of it.
_Avoid_: spec sheet, component page, design system page (for a copy)

**Selection mark**:
The sign, besides color, that shows an element is selected or on: a check, a bar, an edge, a raised thumb.
A colored fill alone never shows selection.
_Avoid_: highlight, selected fill (as the only sign)

**Element token**:
A named color for one part of one element in one state, such as the switch's off track. It points to a shared
token, so one element can change without touching the others.
_Avoid_: component token, local color

**Native control**:
The platform's own control that an element becomes on that platform: the iOS switch, the Material 3 button, the
HarmonyOS toggle. An element uses it, in our colors, whenever it meets the contrast rules.
_Avoid_: system widget, stock control

**Own style**:
Our drawing of a native control's parts while the control keeps its platform behaviour (tap, drag, haptics, what
the screen reader says). Used only when the native control can't meet the contrast rules.
_Avoid_: custom control (that is a control we build ourselves, the last resort)

**Layout**:
How elements are placed together on a screen, such as the Recent shelf: a row of notebook tiles. A layout is not an
element and has no element page.
_Avoid_: composite element, container (for a layout)
