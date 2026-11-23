# SPDX-License-Identifier: GPL-3.0-or-later
# R8 rules for the release build (debug builds are not shrunk). Everything below is reached by
# name, through reflection or from native code, which R8 cannot see.

# Readable stack traces in crash reports; the mapping file decodes the names.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
# Generic signatures, annotations and Kotlin metadata: JNA reads field types and annotations,
# Readium and kotlin-reflect read Kotlin metadata.
-keepattributes Signature,InnerClasses,EnclosingMethod,*Annotation*,AnnotationDefault
-keep class kotlin.Metadata { *; }

# --- The native core: UniFFI bindings over JNA ---------------------------------------------
# JNA binds the native functions to the methods of the binding interfaces by name
# (Native.register), builds Structure layouts from field names and order, and calls Callback
# objects from native code. Nothing of it may be renamed or removed.
-keep class com.sun.jna.** { *; }
-keep class * implements com.sun.jna.Library { *; }
-keep class * implements com.sun.jna.Callback { *; }
-keep class * extends com.sun.jna.Structure { *; }
-keepclassmembers class * extends com.sun.jna.Structure { <fields>; <methods>; }
-dontwarn java.awt.**
-dontwarn com.sun.jna.**
# The generated bindings (scripts/build-core.sh), their callback interfaces and everything the
# app implements for the core to call back (LibraryObserver, LanAdapter, ...).
-keep class org.inkstead.core.** { *; }
-keep interface org.inkstead.core.** { *; }
-keep class * implements org.inkstead.core.** { *; }
-keep class uniffi.** { *; }
-keep class * implements uniffi.** { *; }
# CoreBridge, DocumentBridge, KnowledgeBridge and CanvasBridge load the adapters by name
# ("…INSTANCE" field), and read coreVersion() from the bindings' file class by name. libinkstead_ffi.so and libpdfium.so are
# loaded by JNA by library name; R8 does not touch jniLibs.
-keep class org.inkstead.app.core.NativeCore { *; }
-keep class org.inkstead.app.core.NativeDocuments { *; }
# M8: NotebookImportBridge loads the notebook importer by name.
-keep class org.inkstead.app.core.NativeNotebookImport { *; }
-keep class org.inkstead.app.core.NativeCanvas { *; }
# AudioBridge and SpeechBridge (M5) load theirs the same way.
-keep class org.inkstead.app.core.NativeAudio { *; }
-keep class org.inkstead.app.core.NativeSpeech { *; }
-keep class org.inkstead.app.knowledge.NativeKnowledge { *; }
# M5: SearchMathBridge loads these by name too.
-keep class org.inkstead.app.core.NativeSourceSearch { *; }
-keep class org.inkstead.app.core.NativeMath { *; }

# AiBridge loads the M5 AI adapter the same way.
-keep class org.inkstead.app.core.NativeAi { *; }
# BackupBridge loads the M8 backup adapter the same way.
-keep class org.inkstead.app.core.NativeBackup { *; }
# EncryptionBridge loads the M8 encryption adapter the same way.
-keep class org.inkstead.app.core.NativeEncryption { *; }
# AppLockBridge loads the M9 app lock adapter the same way.
-keep class org.inkstead.app.core.NativeAppLock { *; }
# CrashBridge loads the M9 crash reports adapter the same way.
-keep class org.inkstead.app.core.NativeCrash { *; }

# HistoryBridge loads the M8 version history adapter the same way.
-keep class org.inkstead.app.history.NativeHistory { *; }
# GraphBridge loads the M9 local graph adapter the same way.
-keep class org.inkstead.app.graph.NativeGraph { *; }
-keep class org.inkstead.app.core.** implements org.inkstead.app.ink.InkCore { *; }
# Every adapter the bridges load by name (Class.forName(...).getField("INSTANCE")), kept whole.
# Without a rule R8 removes them as unused and a release build silently runs on the stubs: in
# November 2026 that hid NativePageTouch (page flow), NativePaper (notebook settings), NativeInkTools,
# NativePageHistory, NativeWorkspace, GeminiNano and eight more. ReflectiveKeepRulesTest checks that each
# name the app loads matches one of these.
-keep class org.inkstead.app.**.Native* { *; }
-keep class org.inkstead.app.**.MlKit* { *; }
# NativeAi loads the Gemini Nano adapter (system model) by name too.
-keep class org.inkstead.app.core.GeminiNano { *; }
-keep class org.inkstead.app.core.** implements org.inkstead.app.document.DocumentSupport { *; }

# --- Readium (EPUB, DOC-08) --------------------------------------------------------------
# The navigator is a Fragment that Android recreates by class name, talks to its WebView
# through @JavascriptInterface methods, and Readium parses manifests and preferences with
# reflection. Kept whole: it is a small part of the app, and a missing member only shows up
# when a book opens.
-keep class org.readium.** { *; }
-keep interface org.readium.** { *; }
-dontwarn org.readium.**
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
# Readium's dependencies that are reached reflectively.
-keep class kotlinx.serialization.** { *; }
-dontwarn kotlinx.serialization.**
-keepclassmembers class * {
    @kotlinx.serialization.Serializable *;
}
-dontwarn org.joda.**
-dontwarn javax.annotation.**
-dontwarn org.jsoup.**

# --- The app ----------------------------------------------------------------------------
# PdfPrinter lives in android.print to reach package-private framework constructors; it must
# stay in that package.
-keep class android.print.** { *; }
# Fragments and Activities named in the manifest or restored by class name keep their names
# (AAPT rules cover the manifest); enums used through valueOf (saved state, settings).
-keepclassmembers enum org.inkstead.app.** {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# WorkManager's Room database is made by reflection through its no-argument constructor. R8's
# full mode (AGP 9) removed that constructor and the release build crashed at launch with
# NoSuchMethodException: androidx.work.impl.WorkDatabase_Impl.<init>.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
