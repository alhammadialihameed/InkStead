// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.os.Build
import android.view.WindowManager
import androidx.activity.compose.BackHandler
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import kotlin.coroutines.resume
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.InkSwitch

/**
 * The system's check of the person (UI-26, PAG-25): a strong biometric with the screen lock as
 * the way back. Android 10 and older can't mix a strong biometric with the screen lock, so they
 * take any biometric. Inkstead keeps no secret for it.
 */
object DeviceAuth {
    val authenticators: Int
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) BIOMETRIC_STRONG or DEVICE_CREDENTIAL else BIOMETRIC_WEAK or DEVICE_CREDENTIAL

    /** A screen lock is set (a PIN, pattern or password), without which nothing can be checked. */
    fun available(context: Context): Boolean =
        BiometricManager.from(context).canAuthenticate(authenticators) == BiometricManager.BIOMETRIC_SUCCESS

    /** Shows the prompt; true when the person passed it. */
    suspend fun check(activity: FragmentActivity, title: String, subtitle: String?): Boolean = suspendCancellableCoroutine { cont ->
        fun finish(ok: Boolean) {
            if (cont.isActive) cont.resume(ok)
        }
        val prompt = BiometricPrompt(
            activity,
            ContextCompat.getMainExecutor(activity),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) = finish(true)

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) = finish(false)
            },
        )
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .apply { if (subtitle != null) setSubtitle(subtitle) }
            .setAllowedAuthenticators(authenticators)
            .setConfirmationRequired(false)
            .build()
        cont.invokeOnCancellation { prompt.cancelAuthentication() }
        prompt.authenticate(info)
    }
}

internal tailrec fun Context.fragmentActivity(): FragmentActivity? = when (this) {
    is FragmentActivity -> this
    is ContextWrapper -> baseContext.fragmentActivity()
    else -> null
}

/** The system check for [EncryptionModel], with the prompt texts of this screen. */
@Composable
fun rememberSystemCheck(): SystemCheck? {
    val context = LocalContext.current
    val openTitle = stringResource(R.string.applock_check_open)
    val removeTitle = stringResource(R.string.applock_check_remove)
    return remember(context, openTitle, removeTitle) {
        val activity = context.fragmentActivity() ?: return@remember null
        SystemCheck { purpose, name ->
            val title = when (purpose) {
                CheckPurpose.OpenNotebook -> openTitle
                CheckPurpose.RemoveLock -> removeTitle
            }
            DeviceAuth.check(activity, title, name)
        }
    }
}

/**
 * The app lock of this device (UI-26): the setting in private preferences, whether the app is
 * locked now, and when it left the screen. One per process, so every activity locks together.
 */
class AppLockController(private val prefs: SharedPreferences, private val rules: AppLockRules) {
    var settings by mutableStateOf(rules.parse(prefs.getString(AppLockSettings.KEY, null)))
        private set

    /** The lock screen covers the app. */
    var locked by mutableStateOf(rules.locksOnReturn(settings, null, System.currentTimeMillis()))
        private set

    /** Set by the app frame: a tab shows a locked notebook. */
    var lockedNotebookOpen by mutableStateOf(false)

    private var leftAtMs: Long? = null
    private var checking = false
    private val pendingAfterUnlock = mutableListOf<() -> Unit>()

    val hidesInAppSwitcher: Boolean get() = rules.hidesInAppSwitcher(settings, lockedNotebookOpen)

    val capturesWhileLocked: Boolean get() = rules.capturesWhileLocked(settings)

    /**
     * Runs [action] now when unlocked, or queues it until the app unlocks.
     * Exports that finish while locked wait here instead of opening the system share sheet over the lock screen.
     */
    fun runOrDeferWhileLocked(action: () -> Unit): Boolean {
        if (!locked) {
            action()
            return true
        }
        synchronized(pendingAfterUnlock) {
            pendingAfterUnlock.add(action)
        }
        return false
    }

    /** Runs actions queued while locked once unlocked; stops and re-queues if the lock engages again. */
    fun flushDeferredIfUnlocked(): Int {
        if (locked) return 0
        val toRun = synchronized(pendingAfterUnlock) {
            if (pendingAfterUnlock.isEmpty()) return 0
            pendingAfterUnlock.toList().also { pendingAfterUnlock.clear() }
        }
        var ran = 0
        for ((index, action) in toRun.withIndex()) {
            if (locked) {
                synchronized(pendingAfterUnlock) {
                    pendingAfterUnlock.addAll(0, toRun.subList(index, toRun.size))
                }
                break
            }
            action()
            ran++
        }
        return ran
    }

    fun save(next: AppLockSettings) {
        settings = rules.parse(rules.json(next))
        prefs.edit().putString(AppLockSettings.KEY, rules.json(settings)).apply()
    }

    /** The app left the screen (onStop). */
    fun left(nowMs: Long = System.currentTimeMillis()) {
        leftAtMs = nowMs
    }

    /** The app is back (onStart). */
    fun returned(nowMs: Long = System.currentTimeMillis()) {
        val left = leftAtMs ?: return
        leftAtMs = null
        if (rules.locksOnReturn(settings, left, nowMs)) locked = true
    }

    /** Asks for the person and opens the app on success. */
    suspend fun unlock(check: suspend () -> Boolean) {
        if (!locked || checking) return
        checking = true
        val ok = try {
            check()
        } finally {
            checking = false
        }
        if (ok) locked = false
    }

    companion object {
        private const val PREFS = "inkstead-privacy"

        @Volatile
        private var shared: AppLockController? = null

        fun of(context: Context): AppLockController = shared ?: synchronized(this) {
            shared ?: AppLockController(
                context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE),
                AppLockBridge.rules,
            ).also { shared = it }
        }
    }
}

/**
 * Over the whole activity: the lock screen as a full-screen dialog (above every sheet and
 * dialog of the app, and touches and pen strokes stop there), and the recents screenshot turned
 * off while the lock is on or a locked notebook is open.
 */
@Composable
fun AppLockGate() {
    val context = LocalContext.current
    val activity = context.fragmentActivity() ?: return
    val lock = remember { AppLockController.of(context) }
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, lock) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_STOP -> lock.left()
                Lifecycle.Event.ON_START -> lock.returned()
                else -> Unit
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    val hide = lock.hidesInAppSwitcher
    LaunchedEffect(hide) { hideFromRecents(activity, hide) }
    LaunchedEffect(lock.locked) {
        if (!lock.locked) lock.flushDeferredIfUnlocked()
    }
    if (!lock.locked) return
    val title = stringResource(R.string.applock_check_app)
    val scope = rememberCoroutineScope()
    val ask: () -> Unit = { scope.launch { lock.unlock { DeviceAuth.check(activity, title, null) } } }
    LaunchedEffect(Unit) { ask() }
    InkDialog(
        onDismissRequest = {},
        properties = DialogProperties(
            dismissOnBackPress = false,
            dismissOnClickOutside = false,
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
        allowWhileLocked = true,
    ) {
        // Back leaves the app instead of closing the lock.
        BackHandler { activity.moveTaskToBack(true) }
        // Lumen: Quick note on the cover, only where a capture is allowed while locked (the capture screen's own rule).
        val quickNote = org.inkstead.app.lumen.settings.rememberLockQuickNote()
        AppLockScreen(onUnlock = ask, onQuickNote = quickNote.takeIf { lock.capturesWhileLocked })
    }
}

/**
 * Y2 (Ali 2026-11-27): while a recovery code is on screen, Recents shows a blank card for Inkstead. Afterwards the app
 * lock's own rule applies again. Screenshots stay allowed on API 33 and later: keeping a copy is the point.
 */
@Composable
fun HideFromRecentsWhileShown() {
    val context = androidx.compose.ui.platform.LocalContext.current
    val activity = remember(context) { context.activityOrNull() } ?: return
    DisposableEffect(activity) {
        hideFromRecents(activity, true)
        onDispose { hideFromRecents(activity, AppLockController.of(context).hidesInAppSwitcher) }
    }
}

private tailrec fun android.content.Context.activityOrNull(): Activity? = when (this) {
    is Activity -> this
    is android.content.ContextWrapper -> baseContext.activityOrNull()
    else -> null
}

/** API 33 and later turn off the recents screenshot only; older versions need FLAG_SECURE. */
private fun hideFromRecents(activity: Activity, hide: Boolean) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        activity.setRecentsScreenshotEnabled(!hide)
    } else if (hide) {
        activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    } else {
        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}

/**
 * "Inkstead is locked" and the button that asks again. With Lumen Settings on (LumenArea.Settings) the Lumen cover,
 * which shows [onQuickNote] as Quick note when given; the classic screen has no Quick note.
 */
@Composable
fun AppLockScreen(onUnlock: () -> Unit, onQuickNote: (() -> Unit)? = null) {
    if (org.inkstead.app.ui.LocalAppSettings.current?.lumen?.settings == true) {
        org.inkstead.app.lumen.settings.LumenLockCover(onUnlock, onQuickNote)
        return
    }
    val ink = LocalInkColors.current
    val lockedTitle = stringResource(R.string.applock_locked_title)
    LockCoverBarIcons(ink.surface)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .fillMaxSize()
            .background(ink.surface)
            // Every touch stops here, without a nameless button for TalkBack (UI-20).
            .pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent().changes.forEach { it.consume() } } }
            // TalkBack says the pane's title when the lock comes up.
            .semantics { paneTitle = lockedTitle }
            .testTag("appLockScreen"),
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Spacing.s4),
            modifier = Modifier.widthIn(max = 400.dp).padding(Spacing.s8),
        ) {
            Icon(
                painterResource(R.drawable.ic_lock),
                contentDescription = null,
                tint = ink.accent,
                modifier = Modifier.size(72.dp).background(ink.accentContainer, CircleShape).padding(22.dp),
            )
            Text(
                stringResource(R.string.applock_locked_title),
                style = MaterialTheme.typography.titleLarge,
                color = ink.onSurface,
                modifier = Modifier.semantics { heading() },
            )
            Text(
                stringResource(R.string.applock_locked_message),
                style = MaterialTheme.typography.bodyMedium,
                color = ink.onSurfaceMuted,
                textAlign = TextAlign.Center,
            )
            InkButton(stringResource(R.string.enc_unlock), onUnlock, modifier = Modifier.fillMaxWidth().heightIn(min = Size.hitTarget).testTag("appLockUnlock"))
        }
    }
}

/**
 * "Set a screen lock … for this phone (tablet, computer)": the same device form as "Only this phone so far" on the sync
 * page ([org.inkstead.app.library.AddDeviceWay.form]), so a phone isn't called a tablet.
 */
@Composable
fun noScreenLockText(): String {
    val context = LocalContext.current
    val computer = remember(context) {
        val pm = context.packageManager
        pm.hasSystemFeature("android.hardware.type.pc") || pm.hasSystemFeature("org.chromium.arc.device_management")
    }
    val form = org.inkstead.app.library.AddDeviceWay.form(androidx.compose.ui.platform.LocalConfiguration.current.smallestScreenWidthDp, computer)
    return stringResource(
        when (form) {
            org.inkstead.app.library.AddDeviceWay.Form.Phone -> R.string.applock_no_screen_lock_phone
            org.inkstead.app.library.AddDeviceWay.Form.Tablet -> R.string.applock_no_screen_lock
            org.inkstead.app.library.AddDeviceWay.Form.Computer -> R.string.applock_no_screen_lock_computer
        },
    )
}

/**
 * The lock is its own window drawn behind the system bars, and a new window starts with light bar icons whatever the
 * app's theme: on a light cover they were almost invisible. Dark icons on a light [background], light on a dark one.
 * Outside a dialog (the preview in Settings) the activity's bars are left alone.
 */
@Composable
fun LockCoverBarIcons(background: androidx.compose.ui.graphics.Color) {
    val view = androidx.compose.ui.platform.LocalView.current
    val window = (view.parent as? androidx.compose.ui.window.DialogWindowProvider)?.window ?: return
    val light = background.luminance() > 0.5f
    androidx.compose.runtime.SideEffect {
        androidx.core.view.WindowCompat.getInsetsController(window, view).apply {
            isAppearanceLightStatusBars = light
            isAppearanceLightNavigationBars = light
        }
    }
}

/** Settings › App lock. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppLockSettingsScreen(onBack: () -> Unit) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    val lock = remember { AppLockController.of(context) }
    val scope = rememberCoroutineScope()
    val available = remember { DeviceAuth.available(context) }
    val title = stringResource(R.string.applock_check_turn_on)
    val settings = lock.settings
    BackHandler(onBack = onBack)
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.applock_title), style = MaterialTheme.typography.titleLarge) },
                navigationIcon = {
                    InkIconButton(painterResource(R.drawable.ic_back), stringResource(R.string.back), onBack, modifier = Modifier.testTag("appLockBack"))
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = ink.surface,
                    titleContentColor = ink.onSurface,
                    navigationIconContentColor = ink.onSurface,
                ),
            )
        },
        containerColor = ink.surface,
    ) { padding ->
        Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(
                Modifier
                    .widthIn(max = 640.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Spacing.s4, vertical = Spacing.s4)
                    .testTag("appLockSettings"),
            ) {
                Card {
                    SwitchRow(
                        label = stringResource(R.string.applock_toggle),
                        checked = settings.on,
                        enabled = available || settings.on,
                        tag = "appLockToggle",
                    ) { on ->
                        if (!on) {
                            lock.save(settings.copy(on = false))
                        } else {
                            // One check first, so nobody locks themselves out.
                            val activity = context.fragmentActivity()
                            if (activity != null) {
                                scope.launch { if (DeviceAuth.check(activity, title, null)) lock.save(lock.settings.copy(on = true)) }
                            }
                        }
                    }
                }
                Footer(if (available) stringResource(R.string.applock_footer) else noScreenLockText())
                if (settings.on) {
                    SectionTitle(stringResource(R.string.enc_lock_after))
                    Card {
                        AppLockSettings.AFTER_CHOICES.forEachIndexed { i, minutes ->
                            if (i > 0) HorizontalDivider(color = ink.outline)
                            ChoiceRow(
                                label = stringResource(
                                    when (minutes) {
                                        0 -> R.string.applock_immediately
                                        else -> autoLockLabel(minutes)
                                    },
                                ),
                                selected = settings.afterMinutes == minutes,
                                onClick = { lock.save(settings.copy(afterMinutes = minutes)) },
                                tag = "appLockAfter-$minutes",
                            )
                        }
                    }
                    Footer(stringResource(R.string.applock_after_footer))
                    SectionTitle("")
                    Card {
                        SwitchRow(
                            label = stringResource(R.string.applock_quick_capture),
                            checked = settings.quickCapture,
                            enabled = true,
                            tag = "appLockQuickCapture",
                        ) { on -> lock.save(settings.copy(quickCapture = on)) }
                    }
                    Footer(stringResource(R.string.applock_quick_capture_footer))
                }
            }
        }
    }
}

@Composable
private fun SwitchRow(label: String, checked: Boolean, enabled: Boolean, tag: String, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .toggleable(value = checked, enabled = enabled, role = Role.Switch, onValueChange = onChange)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .testTag(tag),
    ) {
        Text(
            label,
            style = MaterialTheme.typography.bodyLarge,
            color = if (enabled) ink.onSurface else ink.onSurfaceMuted,
            modifier = Modifier.weight(1f),
        )
        InkSwitch(
            checked = checked,
            onCheckedChange = null,
            enabled = enabled,
        )
    }
}
