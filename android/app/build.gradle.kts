// SPDX-License-Identifier: GPL-3.0-or-later

import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.UUID

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.ksp)
}

/**
 * True when scripts/build-core.sh has generated bindings with the API NativeCore uses: the M1 ink
 * API, the M2 library, Markdown and search API, and the M2b sync API. Older bindings fall back
 * to the stub.
 */
val hasCoreBindings: Boolean = providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf(
            "strokeOutline", "markdownSpans", "listFolder", "quickSwitch",
            "openLibraryWith", "startJoin", "answerPairing", "syncStatus", "takeRemoteEdits",
            // M2b part 2: LAN and own cloud sync.
            "setLanAdapter", "cloudAuthStart", "startJoinFromCloud",
            // Post-M4: a new note takes its first heading as its name.
            "titleFromHeading",
            // SYN-19: folder sync over WebDAV.
            "enableWebdavSync", "startJoinFromWebdav",
        ).all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/** A Gradle property as a Java string literal for BuildConfig; "" when it is not set. */
fun buildConfigString(property: String): String {
    val value = providers.gradleProperty(property).orNull.orEmpty().trim()
    return "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"") + "\""
}
/**
 * True when the bindings also carry the M3 document API (InkLibrary.openDocument and
 * InkDocument). NativeDocuments then compiles; without it, PDFs open in the stub.
 */
val hasDocumentBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("openDocument", "renderTile", "pageText", "importWebPage", "importOffice", "epubPosition").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M8 notebook import (InkLibrary.importNotebook).
 * NativeNotebookImport then compiles; without it, Goodnotes and Notability files are copied.
 */
val hasImportBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.contains(Regex("fun `?importNotebook`?\\(")) == true

/**
 * True when the bindings also carry the M6 knowledge API (rich blocks, templates, bases, tasks,
 * slides, quick capture). NativeKnowledge then compiles; without it, KnowledgeBridge uses the stub.
 */
val hasKnowledgeBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("markdownBlocks", "highlightCode", "expandTemplate", "baseQuery", "calendarDays", "slides", "quickCapture").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M4 canvas API (objects, layers, shapes, planners and
 * handwriting blocks). NativeCanvas then compiles; without it, CanvasBridge uses the stub.
 */
val hasCanvasBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("recognizeShape", "toggleCheckbox", "templateArt", "createInkBlock", "stickerPacks", "addWhiteboardPage").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M5 audio API (recording, taps on stamped ink, replay,
 * time links and the partial outline for Build up). NativeAudio then compiles; without it the
 * app has no audio (AudioBridge.support is null).
 */
val hasAudioBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("startRecording", "nextRecordingChunk", "repairRecordings", "audioHit", "audioReplay", "partialOutline", "parseAudioTimeLink").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M5 speech API (voice notes, the transcription queue,
 * transcripts and speech models). NativeSpeech then compiles; without it Voice notes shows its
 * placeholder (SpeechBridge.support is null).
 */
val hasSpeechBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("voiceInbox", "startVoiceNote", "runSpeechJob", "speechModels", "transcriptRange", "startLiveTranscript", "speakerModels").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M5 search and math API (search in handwriting, scans,
 * PDF text and transcripts; formulas and graphs). NativeSearchMath then compiles; without it
 * search finds typed text only and the formula and graph tools stay hidden.
 */
val hasSearchMathBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("searchAll", "refreshSearchSources", "mathEvaluate", "mathSolve", "graphPlot", "graphTrace").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M5 AI API (engines, summaries, questions, consent and
 * the AI log) with the local models (llama.cpp). NativeAi then compiles; without it the app has no AI (AiBridge.support is null).
 */
val hasAiBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("aiAssistant", "prepareSummary", "prepareAsk", "aiKeyId", "loadLocalModels").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M8 backup API (WebDAV and Nextcloud, SYN-19 and SYN-22)
 * with encrypted backups. NativeBackup then compiles; without it Settings has no Backup row
 * (BackupBridge.support is null).
 */
val hasBackupBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf(
            "webdavCheck", "listWebdavBackups", "restoreWebdavBackup", "connectWebdav", "backUpNow", "backupDue",
            "setBackupEncryption", "checkWebdavBackupPassword", "restoreWebdavBackupWithPassword",
            // SYN-19: backups to a folder and Nextcloud Login Flow v2.
            "setBackupFolder", "makeBackupIn", "finishBackup", "nextcloudLoginStart",
        ).all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M7 study API (flashcards, the FSRS schedule, quizzes and
 * the study timer). NativeStudy then compiles; without it, StudyBridge uses the stub.
 */
val hasStudyBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("studyOverview", "studyRate", "cardMarks", "quizFromDeck", "timerTick").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry version history per note (M8, ORG-12). NativeHistory then
 * compiles; without it HistoryBridge falls back to its in-memory stub.
 */
val hasHistoryBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("noteVersions", "versionChanges", "restoreVersion", "checkpointNote").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry version history of notebook pages and of PDF annotations and
 * ink (M8, ORG-12). NativePageHistory then compiles; without it notebooks and documents show no
 * version history.
 */
val hasPageHistoryBindings: Boolean = hasHistoryBindings && hasDocumentBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("pageVersions", "pageVersionPng", "checkpointPages", "annotationsVersionText").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M9 local graph (MD-22). NativeGraph then compiles; without
 * it GraphBridge falls back to its stub, which walks the links in the app.
 */
val hasGraphBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings -> bindings.contains(Regex("fun `?localGraph`?\\(")) } == true

/**
 * True when the bindings also carry paper options, the notebook settings and the headings found
 * in the handwriting (flow 2). NativePaper then compiles; without it PaperBridge gives templates
 * only.
 */
val hasPaperBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("addPageWith", "pagePapers", "fitEndlessPage", "handwritingHeadings").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M10 ink tools: finger modifiers (PEN-31), fill within lines
 * (PEN-32) and live math (AUD-21). NativeInkTools then compiles; without it InkToolsBridge gives
 * the stub (straight lines and the eraser and lasso modifiers, no fill or live math).
 */
val hasInkToolsBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("beginFill", "commitFill", "fingerModifierFor", "liveMath", "setLiveMathMode").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the core's touch model and page flow (#179, ADR 0001).
 * NativePageTouch then compiles; without it PageTouches and PageFlows give the stubs, which follow
 * the same rules.
 */
val hasTouchBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("scrollBlocked", "longPress", "shapeHoldIn", "palmRadiusPt", "settle", "setPageFlow").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        } && bindings.contains(Regex("fun `?zoomLimits`?\\(`?pageWidth`?: kotlin.Double, `?wholePage`?"))
    } == true

/**
 * True when the bindings also carry OCR of scans (DOC-13: `ocrPage`, `ocrPlan`, `ocrProgress`,
 * `ocrText`). NativeOcr then compiles; without it scans save without text (OcrBridge is empty).
 */
val hasOcrBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("ocrPage", "ocrPlan", "ocrProgress", "ocrText").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M8 export and import API. NativeExchange then compiles;
 * without it the Export menu and the vault and .zip imports stay hidden (ExchangeBridge.support
 * is null).
 */
val hasExchangeBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("exportItem", "importArchive", "importFolder", "exportFormats").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the import options, PDF exports, backups and OneNote through a
 * Microsoft account (ORG-19). NativeImportOptions then compiles (it needs NativeExchange too);
 * without it ImportOptionsBridge.support is null and the sheet imports as before.
 */
val hasImportOptionsBindings: Boolean = hasExchangeBindings && hasImportBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("importPdfExport", "importBackup", "onenoteSignInStart").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M8 per-file encryption API (SYN-23), with the key calls
 * the biometric unlock uses. NativeEncryption then compiles, and NativeCore reads the encrypted flag of library items; without it the item
 * menu offers no encryption and Settings has no Encrypted notes row (EncryptionBridge.support is
 * null).
 */
val hasEncryptionBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf(
            "passwordStrength", "encryptionStatus", "setUpEncryption", "unlockEncryption", "lockEncryptionIfIdle",
            "encryptItem", "decryptItem", "encryptionKey", "unlockEncryptionWithKey",
        ).all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry libraries in cloud folders (M8, docs/cloud-folders.md).
 * NativeCloudFolder then compiles; without it Settings has no Library location row
 * (CloudFolderBridge.support is null).
 */
val hasCloudFolderBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("openLibraryInCloudFolder", "mirrorPlan", "mirrorDone", "rescan", "cloudFolderStatus").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M8 collaboration API (SYN-24 to SYN-26: members, invites,
 * sharing and presence). NativeCollab then compiles; without it the app offers no sharing
 * (CollabBridge.support is null).
 */
val hasCollabBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("startInviteJoin", "librariesIn", "parseInviteLink", "createInvite", "answerJoinRequest", "shareItem", "presenceView", "presenceStrokePoints").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry this device's tabs (M9: `workspace`, `setWorkspace`).
 * NativeWorkspace then compiles; without it the tabs last for one run (WorkspaceBridge).
 */
val hasWorkspaceBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("workspace", "setWorkspace").all { name -> bindings.contains(Regex("fun `?$name`?\\(")) }
    } == true

/**
 * True when the bindings also carry the Lumen pen tray's dock (#1099): where a dropped tray lands and the synced
 * position per device class. NativeTray then compiles; without it the Lumen tray stays at its classic place
 * (LumenTrayBridge).
 */
val hasTrayBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("toolbarSnap", "toolbarSnapDistance", "toolbarPosition", "setToolbarPosition").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M9 display API (the custom toolbar, eye comfort and e-ink
 * detection) and the pressure curve (PEN-03). NativeDisplay then compiles; without it DisplayBridge uses PlainDisplayRules.
 */
val hasDisplayBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("toolbarLayoutParse", "toolbarLayoutClean", "eyeComfortTint", "eyeComfortParse", "looksLikeEink", "pressureCurveSamples").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M9 folder colors and symbols, notebook covers and pins.
 * NativeLooks then compiles, and NativeCore reads the looks of library items; without it the app
 * shows no colors, covers or pins (LooksBridge.support is null).
 */
val hasLooksBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("folderColors", "folderSymbols", "builtinCoverPng", "setFolderColor", "setPinned", "pinnedItems", "setNotebookCover", "notebookCover").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also carry the M9 app lock rules and locked notebooks (UI-26, PAG-25).
 * NativeAppLock then compiles; without it the app lock uses PlainAppLockRules and the app offers
 * no locked notebooks (AppLockBridge.support is null).
 */
val hasAppLockBindings: Boolean = hasEncryptionBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("appLockParse", "appLockLocksOnReturn", "notebookAccess", "grantNotebook", "lockNotebook", "removeNotebookLock", "lockNotebooks").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * True when the bindings also say which locked notebooks hide their titles (M9, PAG-25:
 * `titleHidden`, `setShowLockedTitles`). NativeLockedTitles then compiles; without it every title
 * shows (PlainLockedTitles).
 */
val hasLockedTitleBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        bindings.contains(Regex("fun `?setShowLockedTitles`?\\(")) && bindings.contains("titleHidden")
    } == true

/**
 * True when the bindings also carry the M9 crash reports (PLT-14). NativeCrash then compiles;
 * without it crashes are kept as files until a core that can clean them is there
 * (CrashBridge.support is null).
 */
val hasCrashBindings: Boolean = hasCoreBindings && providers
    .fileContents(layout.projectDirectory.file("uniffi/kotlin/org/inkstead/core/inkstead_ffi.kt"))
    .asText.orNull?.let { bindings ->
        listOf("installCrashReporting", "crashLog", "crashHasBuiltInServer", "crashEndpointValid", "launchBegin", "markOffered").all { name ->
            bindings.contains(Regex("fun `?$name`?\\("))
        }
    } == true

/**
 * The render service for math and diagrams (tools/render-service: render.html, render.js and the
 * vendored KaTeX and Mermaid from tools/fetch-render-assets.sh), copied into the app's assets
 * under render-service/. Nothing is fetched at run time.
 */
val renderAssets = layout.buildDirectory.dir("generated/renderAssets")
val copyRenderAssets = tasks.register<Sync>("copyRenderAssets") {
    from(rootProject.layout.projectDirectory.dir("../tools/render-service"))
    into(renderAssets.map { it.dir("render-service") })
}

android {
    // Placeholder until the store accounts exist. Keep it here and nowhere else.
    namespace = "org.inkstead.app"
    // 37: androidx.appfunctions 1.0.0 (ORG-20) asks for it (developer.android.com/ai/appfunctions/add-appfunctions). targetSdk stays 36.
    compileSdk = 37
    // The NDK that strips the native libraries of a release (scripts/bundle-release.sh passes the
    // one the core was built with); without it AGP looks for its own default and packs them
    // unstripped.
    providers.gradleProperty("inkstead.ndkVersion").orNull?.let { ndkVersion = it }

    defaultConfig {
        applicationId = "org.inkstead.app"
        minSdk = 29
        targetSdk = 36
        // Each store upload needs a higher versionCode: -Pinkstead.versionCode=<n>.
        versionCode = providers.gradleProperty("inkstead.versionCode").orNull?.toInt() ?: 1
        versionName = "0.1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // Only the ABIs scripts/build-core.sh builds the core for. Libraries from dependencies
        // may also ship armeabi-v7a and x86 (ML Kit did); packaged, those folders made Play offer the app
        // to 32-bit devices, where it crashes without libinkstead_ffi.so.
        ndk {
            abiFilters += listOf("arm64-v8a", "x86_64")
        }

        // Own cloud sync (SYN-29) and Inkstead Sync. Empty means the option shows as "Not
        // configured in this build". Set them in ~/.gradle/gradle.properties (see README).
        buildConfigField("String", "GOOGLE_DRIVE_CLIENT_ID", buildConfigString("inkstead.googleDriveClientId"))
        buildConfigField("String", "ONEDRIVE_CLIENT_ID", buildConfigString("inkstead.onedriveClientId"))
        // OneNote import through a Microsoft account (ORG-19): a Microsoft Entra app, public
        // client, delegated Notes.Read, redirect org.inkstead.app://onenote. Empty uses the
        // OneDrive id; both empty dims "Sign in with Microsoft".
        buildConfigField("String", "ONENOTE_CLIENT_ID", buildConfigString("inkstead.onenoteClientId"))
        buildConfigField("String", "DROPBOX_CLIENT_ID", buildConfigString("inkstead.dropboxClientId"))
        buildConfigField("String", "INKSTEAD_SYNC_URL", buildConfigString("inkstead.syncUrl"))
        // A release build for performance runs (docs/perf/measuring.md) can be profiled from the
        // shell. The test launch extras stay off in it: any app can send them (DebugExtras). Never
        // for a store build.   ./gradlew assembleRelease -Pinkstead.perfHooks=true
        val perfHooks = providers.gradleProperty("inkstead.perfHooks").orNull == "true"
        manifestPlaceholders["shellProfileable"] = perfHooks.toString()
    }

    // The upload key for Google Play (Play signs the app with its own key). The keystore and alias
    // come from Gradle properties, the passwords only from the environment, so they are never in a
    // file: scripts/bundle-release.sh reads them from 1Password. Without inkstead.uploadStoreFile
    // the release build stays unsigned.
    val uploadStoreFile = providers.gradleProperty("inkstead.uploadStoreFile").orNull
    if (uploadStoreFile != null) {
        signingConfigs {
            create("upload") {
                storeFile = file(uploadStoreFile)
                storeType = "pkcs12"
                keyAlias = providers.gradleProperty("inkstead.uploadKeyAlias").orNull ?: "inkstead-upload"
                storePassword = providers.environmentVariable("INKSTEAD_UPLOAD_STORE_PASSWORD").orNull
                // A PKCS12 keystore made by keytool has one password for the store and the key.
                keyPassword = providers.environmentVariable("INKSTEAD_UPLOAD_KEY_PASSWORD").orNull
                    ?: storePassword
            }
        }
    }

    buildTypes {
        release {
            if (uploadStoreFile != null) signingConfig = signingConfigs.getByName("upload")
            // R8 shrinks, optimises and obfuscates the release build only; debug builds stay as
            // they are. The keep rules for UniFFI/JNA, the classes loaded by name, Readium and
            // the PDF printer are in proguard-rules.pro.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // M9: the native symbols of the release, for crash reports (PLT-14); kept with R8's
            // mapping by scripts/collect-symbols.sh, never shipped in the APK.
            ndk.debugSymbolLevel = "FULL"
            // For testing a release build on a device that has the debug build: signed with the
            // debug key it installs over it and keeps the library. Never for a store build.
            //   ./gradlew assembleRelease -Pinkstead.signReleaseWithDebugKey=true
            if (providers.gradleProperty("inkstead.signReleaseWithDebugKey").orNull == "true") {
                signingConfig = signingConfigs.getByName("debug")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Readium 3 requires it (its AAR metadata fails the build otherwise).
        isCoreLibraryDesugaringEnabled = true
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    sourceSets {
        named("main") {
            // Kotlin bindings that uniffi-bindgen writes (scripts/build-core.sh). The folder may
            // be missing or empty; CoreBridge then falls back to its stub.
            kotlin.directories += "uniffi/kotlin"
            // NativeCore adapts the bindings to the app's InkCore. It only compiles against
            // bindings with the M2 API, so older or missing bindings leave it out.
            if (hasCoreBindings) kotlin.directories += "src/native/kotlin"
            // NativeDocuments adapts the M3 document API (DocumentBridge loads it by name).
            if (hasDocumentBindings) kotlin.directories += "src/nativedoc/kotlin"
            // NativeNotebookImport adapts the M8 notebook import (NotebookImportBridge).
            if (hasImportBindings) kotlin.directories += "src/nativeimport/kotlin"
            // NativeKnowledge adapts the M6 API (KnowledgeBridge loads it by name).
            if (hasKnowledgeBindings) kotlin.directories += "src/nativeknowledge/kotlin"
            // NativeCanvas adapts the M4 canvas API (CanvasBridge loads it by name).
            if (hasCanvasBindings) kotlin.directories += "src/nativecanvas/kotlin"
            // NativeAudio adapts the M5 audio API (AudioBridge loads it by name).
            if (hasAudioBindings) kotlin.directories += "src/nativeaudio/kotlin"
            // NativeSpeech adapts the M5 speech API (SpeechBridge loads it by name).
            if (hasSpeechBindings) kotlin.directories += "src/nativespeech/kotlin"
            // NativeSourceSearch and NativeMath adapt the M5 search and math API (SearchMathBridge).
            if (hasSearchMathBindings) {
                kotlin.directories += "src/nativesearch/kotlin"
            } else if (hasCoreBindings) {
                // Older bindings: no recognized handwriting for the page description (UI-20).
                kotlin.directories += "src/nativenosearch/kotlin"
            }
            // NativeAi adapts the M5 AI API (AiBridge loads it by name).
            if (hasAiBindings) kotlin.directories += "src/nativeai/kotlin"
            // NativeBackup adapts the M8 backup API (BackupBridge loads it by name).
            if (hasBackupBindings) kotlin.directories += "src/nativebackup/kotlin"
            // NativeHistory adapts the M8 version history API (HistoryBridge loads it by name).
            if (hasHistoryBindings) kotlin.directories += "src/nativehistory/kotlin"
            // NativePageHistory adapts the version history of notebooks and documents (PageHistoryBridge).
            if (hasPageHistoryBindings) kotlin.directories += "src/nativepagehistory/kotlin"
            // NativeExchange adapts the M8 export and import API (ExchangeBridge loads it by name).
            if (hasExchangeBindings) kotlin.directories += "src/nativeexchange/kotlin"
            // NativeImportOptions adapts ORG-19's import options and OneNote sign-in (ImportOptionsBridge).
            if (hasImportOptionsBindings) kotlin.directories += "src/nativeimportoptions/kotlin"
            // NativeEncryption adapts the M8 encryption API (EncryptionBridge loads it by name).
            // Older bindings get PlainItems instead: library items without the encrypted flag.
            if (hasEncryptionBindings) {
                kotlin.directories += "src/nativeencryption/kotlin"
            } else if (hasCoreBindings) {
                kotlin.directories += "src/nativeplain/kotlin"
            }
            // NativeCloudFolder adapts the M8 cloud folder API (CloudFolderBridge loads it by name).
            if (hasCloudFolderBindings) kotlin.directories += "src/nativecloudfolder/kotlin"
            // NativeCollab adapts the M8 collaboration API (CollabBridge loads it by name).
            if (hasCollabBindings) kotlin.directories += "src/nativecollab/kotlin"
            // NativeWorkspace adapts the M9 tabs API (WorkspaceBridge loads it by name).
            if (hasWorkspaceBindings) kotlin.directories += "src/nativeworkspace/kotlin"
            // NativeGraph adapts the M9 local graph (GraphBridge loads it by name).
            if (hasGraphBindings) kotlin.directories += "src/nativegraph/kotlin"
            // NativeInkTools adapts the M10 ink tools and live math (InkToolsBridge loads it by name).
            if (hasInkToolsBindings) kotlin.directories += "src/nativeinktools/kotlin"
            if (hasTouchBindings) kotlin.directories += "src/nativetouch/kotlin"
            // NativePaper adapts paper options, notebook settings and handwriting headings (PaperBridge).
            if (hasPaperBindings) kotlin.directories += "src/nativepaper/kotlin"
            // NativeDisplay adapts the M9 display API (DisplayBridge loads it by name).
            if (hasDisplayBindings) kotlin.directories += "src/nativedisplay/kotlin"
            // NativeTray adapts the Lumen pen tray's dock (LumenTrayBridge loads it by name).
            if (hasTrayBindings) kotlin.directories += "src/nativetray/kotlin"
            // NativeLooks adapts the M9 looks API (LooksBridge loads it by name). Older bindings get
            // PlainLooks instead: library items without colors, covers or pins.
            if (hasLooksBindings) {
                kotlin.directories += "src/nativelooks/kotlin"
            } else if (hasCoreBindings) {
                kotlin.directories += "src/nativenolooks/kotlin"
            }
            // NativeAppLock adapts the M9 app lock and locked notebooks (AppLockBridge loads it by name).
            if (hasAppLockBindings) kotlin.directories += "src/nativeapplock/kotlin"
            // NativeLockedTitles reads the hidden titles of locked notebooks; older bindings get
            // PlainLockedTitles instead, where every title shows.
            if (hasLockedTitleBindings) {
                kotlin.directories += "src/nativelockedtitles/kotlin"
            } else if (hasCoreBindings) {
                kotlin.directories += "src/nativenolockedtitles/kotlin"
            }
            // NativeCrash adapts the M9 crash reports (CrashBridge loads it by name).
            if (hasCrashBindings) kotlin.directories += "src/nativecrash/kotlin"
            // NativeStudy adapts the M7 study API (StudyBridge loads it by name).
            if (hasStudyBindings) kotlin.directories += "src/nativestudy/kotlin"
            // NativeOcr adapts the core's OCR of scans (OcrBridge loads it by name).
            if (hasOcrBindings) kotlin.directories += "src/nativeocr/kotlin"
            // The render service (see copyRenderAssets).
            assets.directories += renderAssets.get().asFile.path
        }
    }
}

dependencies {
    // ORG-20 App Functions (Android 16 and later): the runtime and its KSP compiler.
    implementation(libs.androidx.appfunctions)
    ksp(libs.androidx.appfunctions.compiler)
    implementation(libs.androidx.activity.compose)
    // Per-app language (AppCompatDelegate.setApplicationLocales, also below Android 13) and the
    // forced light or dark theme (setDefaultNightMode).
    implementation(libs.androidx.appcompat)
    // Sync follows the app to the background and back, not one activity (a language or theme
    // change recreates the activity).
    implementation(libs.androidx.lifecycle.process)
    // Installs the baseline profile (src/main/baseline-prof.txt) on every install, also without
    // Play.
    implementation(libs.androidx.profileinstaller)
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material3.adaptive)
    // Front-buffered rendering for wet ink (PEN-01).
    implementation(libs.androidx.graphics.core)
    // The UniFFI Kotlin bindings load the Rust library through JNA. The AAR carries
    // libjnidispatch.so for every Android ABI.
    implementation(libs.jna) {
        artifact {
            type = "aar"
        }
    }
    // Pairing and device confirmation (M2b).
    implementation(libs.androidx.camera.camera2)
    implementation(libs.androidx.camera.lifecycle)
    implementation(libs.androidx.camera.view)
    implementation(libs.zxing.core)
    implementation(libs.androidx.biometric)
    // Signing in to Google Drive, OneDrive and Dropbox (SYN-29).
    implementation(libs.androidx.browser)
    // EPUB reader (DOC-08). PDFs render through pdfium in the core instead.
    implementation(libs.readium.shared)
    implementation(libs.readium.streamer)
    implementation(libs.readium.navigator)
    implementation(libs.androidx.fragment.ktx)
    coreLibraryDesugaring(libs.desugar.jdk.libs)
    debugImplementation(libs.androidx.compose.ui.tooling)
    debugImplementation(libs.androidx.compose.ui.test.manifest)

    // M6: checklists, the quick capture widget, reminders.
    implementation(libs.reorderable)
    implementation(libs.androidx.glance.appwidget)
    implementation(libs.androidx.work.runtime.ktx)
    implementation(libs.androidx.webkit)

    // M5: playback with speed steps that keep the pitch, and the media session for the
    // notification, the lock screen and headset buttons (AUD-05).
    implementation(libs.androidx.media3.exoplayer)
    // ORG-08: note titles in system search, kept on the device by AppSearch (Android 12+).
    implementation(libs.androidx.appsearch)
    implementation(libs.androidx.appsearch.platform.storage)
    implementation(libs.androidx.media3.session)

    // The design system's elements (#240); screens use them instead of raw controls.
    implementation(project(":inkdesign"))

    testImplementation(libs.junit)
    testImplementation(libs.org.json)
    // The recorded touches play through the core's touch model on this computer too
    // (TouchReplayTest): JNA as a jar, with its dispatch library for the desktop.
    testImplementation(libs.jna)

    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
}

// M6: the render service is in the assets before anything is merged.
tasks.named("preBuild") { dependsOn(copyRenderAssets) }

/**
 * M9: the UUID of R8's mapping, for crash reports (PLT-14). A release report names the mapping
 * by it in its `debug_meta`, so the crash server finds it; it is the UUID sentry-cli derives
 * from the mapping's content (version 5), which tools/symbols/upload.sh files the mapping under
 * too. Deterministic, so a reproducible (F-Droid) build stays reproducible. Written after R8 into
 * the assets as inkstead/proguard-uuid.txt (CrashImages in the app reads it).
 */
abstract class ProguardUuid : DefaultTask() {
    @get:InputFile
    @get:PathSensitive(PathSensitivity.NONE)
    abstract val mapping: RegularFileProperty

    @get:OutputDirectory
    abstract val output: DirectoryProperty

    @TaskAction
    fun write() {
        val dns = UUID.fromString("6ba7b810-9dad-11d1-80b4-00c04fd430c8")
        val namespace = uuid5(dns, "guardsquare.com".toByteArray())
        val uuid = uuid5(namespace, mapping.get().asFile.readBytes())
        val file = output.get().file("inkstead/proguard-uuid.txt").asFile
        file.parentFile.mkdirs()
        file.writeText(uuid.toString())
    }

    private fun uuid5(namespace: UUID, name: ByteArray): UUID {
        val sha1 = MessageDigest.getInstance("SHA-1")
        sha1.update(
            ByteBuffer.allocate(16)
                .putLong(namespace.mostSignificantBits)
                .putLong(namespace.leastSignificantBits)
                .array(),
        )
        val hash = sha1.digest(name)
        hash[6] = ((hash[6].toInt() and 0x0f) or 0x50).toByte()
        hash[8] = ((hash[8].toInt() and 0x3f) or 0x80).toByte()
        val bytes = ByteBuffer.wrap(hash, 0, 16)
        return UUID(bytes.long, bytes.long)
    }
}

/**
 * The bridges load their adapters by name (`Class.forName(...).getField("INSTANCE")`), which R8 cannot
 * see: an adapter without a keep rule is removed, and a release build silently runs on the stubs (#425).
 * Fails the release build when a class the code loads by name was compiled into it but is missing from
 * R8's mapping under its own name. The names come from the code, so a new adapter can't be forgotten.
 */
abstract class CheckReflectiveAdapters : DefaultTask() {
    @get:InputFile
    abstract val mapping: RegularFileProperty

    @get:InputFiles
    abstract val sources: ConfigurableFileCollection

    @get:InputFiles
    abstract val compiledClasses: ConfigurableFileCollection

    @TaskAction
    fun check() {
        val literal = Regex(""""(org\.inkstead\.app(?:\.[a-z]\w*)+\.[A-Z]\w*)"""")
        val loaded = sources.files.filter { it.extension == "kt" }.map { it.readText() }
            .filter { "Class.forName" in it }
            .flatMap { text -> literal.findAll(text).map { it.groupValues[1] } }
            .toSet()
        val roots = compiledClasses.files.filter { it.isDirectory }
        val compiled = loaded.filter { name -> roots.any { File(it, name.replace('.', '/') + ".class").isFile } }
        val kept = mapping.get().asFile.readLines().filter { "->" in it && !it.startsWith(" ") }
            .map { it.substringBefore(" ->") to it.substringAfter("-> ").removeSuffix(":") }
            .filter { (from, to) -> from == to }.map { it.first }.toSet()
        val missing = compiled.filter { it !in kept }
        if (missing.isNotEmpty()) {
            throw GradleException("R8 removed or renamed classes the app loads by name (add a keep rule to proguard-rules.pro): $missing")
        }
        logger.lifecycle("checkReflectiveAdapters: ${compiled.size} adapters loaded by name are kept")
    }
}

/**
 * Inkstead ships one build for Google Play, F-Droid, BOOX and older Huawei tablets (PLT-03): no Google
 * Play services, Firebase, ML Kit or their transport library may reach the app, not even through
 * another library. Fails when a module of these groups is on the runtime classpath. The modules are
 * read from the resolved graph, so a dependency that pulls one in by itself is caught too.
 */
abstract class CheckNoGoogleServices : DefaultTask() {
    @get:Input
    abstract val modules: ListProperty<String>

    @TaskAction
    fun check() {
        val found = modules.get().filter { module ->
            val group = module.substringBefore(':')
            FORBIDDEN_GROUPS.any { group == it || group.startsWith("$it.") }
        }
        if (found.isNotEmpty()) {
            throw GradleException("Google services on the runtime classpath (PLT-03, one build without them): $found")
        }
        logger.lifecycle("checkNoGoogleServices: ${modules.get().size} modules, none from ${FORBIDDEN_GROUPS.joinToString()}")
    }

    companion object {
        val FORBIDDEN_GROUPS = listOf(
            "com.google.android.gms",
            "com.google.firebase",
            "com.google.mlkit",
            "com.google.android.datatransport",
        )
    }
}

/** Every external module in the resolved graph under [root], as group:name:version. */
fun externalModules(root: org.gradle.api.artifacts.result.ResolvedComponentResult): List<String> {
    val seen = HashSet<org.gradle.api.artifacts.component.ComponentIdentifier>()
    val modules = sortedSetOf<String>()
    val queue = ArrayDeque(listOf(root))
    while (queue.isNotEmpty()) {
        val component = queue.removeFirst()
        if (!seen.add(component.id)) continue
        (component.id as? org.gradle.api.artifacts.component.ModuleComponentIdentifier)?.let {
            modules += "${it.group}:${it.module}:${it.version}"
        }
        component.dependencies.filterIsInstance<org.gradle.api.artifacts.result.ResolvedDependencyResult>()
            .forEach { queue.addLast(it.selected) }
    }
    return modules.toList()
}

androidComponents {
    onVariants { variant ->
        val cap = variant.name.replaceFirstChar { it.uppercase() }
        val google = tasks.register<CheckNoGoogleServices>("checkNoGoogleServices$cap") {
            modules.set(variant.runtimeConfiguration.incoming.resolutionResult.rootComponent.map(::externalModules))
        }
        // Every build of the app; the unit tests run the release check too (below).
        tasks.matching { it.name == "assemble$cap" || it.name == "bundle$cap" }.configureEach { dependsOn(google) }
    }
    onVariants(selector().withBuildType("release")) { variant ->
        val cap = variant.name.replaceFirstChar { it.uppercase() }
        val uuid = tasks.register<ProguardUuid>("inksteadProguardUuid$cap") {
            mapping.set(variant.artifacts.get(com.android.build.api.artifact.SingleArtifact.OBFUSCATION_MAPPING_FILE))
        }
        variant.sources.assets?.addGeneratedSourceDirectory(uuid, ProguardUuid::output)
        val adapters = tasks.register<CheckReflectiveAdapters>("checkReflectiveAdapters$cap") {
            mapping.set(variant.artifacts.get(com.android.build.api.artifact.SingleArtifact.OBFUSCATION_MAPPING_FILE))
            sources.from(fileTree("src") { include("**/*.kt") })
            compiledClasses.from(tasks.named("compile${cap}Kotlin").map { it.outputs.files })
        }
        // Both release artifacts: the APK and the Play bundle (scripts/bundle-release.sh).
        tasks.matching { it.name == "assemble$cap" || it.name == "bundle$cap" }.configureEach { dependsOn(adapters) }
    }
}

// The recorded touches also play through NativePageTouch, the adapter the app uses, on the core
// built for this computer (the one the bindings were generated from: build-core.sh,
// core/scripts/gen-bindings.sh, or CARGO_TARGET_DIR). That test runs in a task of its own, so the
// other unit tests keep their stubs; testDebugUnitTest runs it after itself.
afterEvaluate {
    val unit = tasks.named<Test>("testDebugUnitTest")
    val onCore = tasks.register<Test>("testDebugTouchReplayOnCore") {
        description = "Plays the recorded touches through NativePageTouch on the core."
        testClassesDirs = unit.get().testClassesDirs
        classpath = unit.get().classpath
        filter.includeTestsMatching("org.inkstead.app.editor.TouchReplayOnCoreTest")
        val target = System.getenv("CARGO_TARGET_DIR")?.let { file(it) }
            ?: rootProject.file("../core/target")
        systemProperty("jna.library.path", File(target, "debug").absolutePath)
        systemProperty("inkstead.hostCore", File(target, "debug").absolutePath)
        // Without a core built for this computer there is nothing to play the touches on: skip with a plain
        // line instead of failing the run that testDebugUnitTest finalizes. It runs whenever the core is there.
        val core = File(File(target, "debug"), System.mapLibraryName("inkstead_ffi"))
        onlyIf("the core for this computer is built") {
            core.exists().also { built ->
                if (!built) it.logger.lifecycle("Touch replay on the core skipped: ${core.absolutePath} is missing. Build the core for this computer (build-core.sh) to run it.")
            }
        }
    }
    unit.configure {
        filter.excludeTestsMatching("org.inkstead.app.editor.TouchReplayOnCoreTest")
        finalizedBy(onCore)
        // PLT-03: the release build's classpath stays free of Google services (CheckNoGoogleServices).
        dependsOn("checkNoGoogleServicesRelease")
    }
}
