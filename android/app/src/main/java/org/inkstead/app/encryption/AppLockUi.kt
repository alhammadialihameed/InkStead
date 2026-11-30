// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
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
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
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
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import org.inkstead.app.R
import org.inkstead.app.design.InkDialog
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import java.util.UUID
import java.util.WeakHashMap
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
 * The app lock of this device (UI-26): the setting in private preferences, whether the app is locked now, and how long
 * each window has been away ([LockWindows] has the rules). One per process, so every window locks together. Windows
 * are named by [windowKey]. Everything but [isLockedNow] and [awaitUnlock] is for the main thread.
 */
class AppLockController(
    private val prefs: SharedPreferences,
    private val rules: AppLockRules,
    /** Goes on while the device sleeps, and doesn't follow its date and time. */
    private val clock: () -> Long = System::currentTimeMillis,
    /**
     * Runs something once the system is done with what it's doing now on the main thread ([afterThisStep]). By default
     * that's at once, so a window that is made again counts as away.
     */
    private val afterStep: (() -> Unit) -> Unit = { it() },
) {
    @Volatile
    private var rule = rules.parse(prefs.getString(AppLockSettings.KEY, null))

    var settings by mutableStateOf(rule)
        private set

    @Volatile
    private var windows = LockWindows(locked = rules.locksOnReturn(rule, null, clock()))

    /** The lock screen covers the app. Before anything is answered, opened or changed, use [isLockedNow]. */
    var locked by mutableStateOf(windows.locked)
        private set

    /** Changes at each change of the locks, for [awaitUnlock]. */
    private var change by mutableIntStateOf(0)

    /** Set by the app frame: a tab shows a locked notebook. */
    var lockedNotebookOpen by mutableStateOf(false)

    /** How often the app was unlocked since it started. */
    @Volatile
    var unlocks = 0
        private set

    /** Told at once when the app locks, before anything is drawn again, in whichever window that was. */
    internal val onLock = LinkedHashSet<() -> Unit>()

    /** The system is asking for the person now. */
    internal var checking = false
        private set

    private fun due(leftAtMs: Long, nowMs: Long): Boolean = rules.locksOnReturn(rule, leftAtMs, nowMs)

    private fun update(next: LockWindows) {
        val before = windows
        if (before.locked && !next.locked) unlocks++
        windows = next
        locked = next.locked
        change++
        if (!before.locked && next.locked) onLock.toList().forEach { it() }
    }

    /**
     * Whether something for [window] must wait for an unlock: the app is locked, or its lock is due there, before the
     * lock screen shows. Without a window it counts from when the app was last on screen. From any thread.
     */
    fun isLockedNow(window: String? = null, nowMs: Long = clock()): Boolean = windows.isLockedFor(window, nowMs, ::due)

    /**
     * Waits until [isLockedNow] is false for [window]. A lock that is due is decided when that window comes back, so
     * this waits for that first. Returns at once when nothing is locked or due.
     */
    suspend fun awaitUnlock(window: String? = null) {
        while (true) {
            // Read first: a change after this ends the wait below.
            val seen = change
            if (!isLockedNow(window)) return
            snapshotFlow { change }.first { it != seen }
        }
    }

    val hidesInAppSwitcher: Boolean get() = rules.hidesInAppSwitcher(settings, lockedNotebookOpen)

    val capturesWhileLocked: Boolean get() = rules.capturesWhileLocked(settings)

    fun save(next: AppLockSettings) {
        rule = rules.parse(rules.json(next))
        settings = rule
        prefs.edit().putString(AppLockSettings.KEY, rules.json(settings)).apply()
        change++
    }

    /**
     * [window] left the screen (onStop). [madeAgain] is the activity's own `isChangingConfigurations` at that moment:
     * the system stops it, makes it again and starts it in one step. There is no timer: when that step is over and it
     * isn't back, it left when it stopped.
     */
    fun left(nowMs: Long = clock(), window: String = ONE_WINDOW, madeAgain: Boolean = false) {
        update(windows.left(window, nowMs, madeAgain))
        if (madeAgain) afterStep { update(windows.turned(window)) }
    }

    /** [window] is on screen (onStart). Locks the app when that window has been away too long. */
    fun returned(nowMs: Long = clock(), window: String = ONE_WINDOW) = update(windows.returned(window, nowMs, ::due))

    /** [window] is gone for good (it finished). */
    fun closed(nowMs: Long = clock(), window: String = ONE_WINDOW) = update(windows.closed(window, nowMs))

    /** Asks for the person and opens the app on success. */
    suspend fun unlock(nowMs: () -> Long = clock, check: suspend () -> Boolean) {
        if (!locked || checking) return
        checking = true
        val ok = try {
            check()
        } finally {
            checking = false
        }
        if (ok) update(windows.unlocked(nowMs()))
    }

    companion object {
        private const val PREFS = "inkstead-privacy"
        private const val ONE_WINDOW = "window"

        @Volatile
        private var shared: AppLockController? = null

        fun of(context: Context): AppLockController = shared ?: synchronized(this) {
            shared ?: AppLockController(
                context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE),
                AppLockBridge.rules,
                clock = android.os.SystemClock::elapsedRealtime,
                afterStep = ::afterThisStep,
            ).also { shared = it }
        }
    }
}

/**
 * Runs [block] on the main thread after what the system is doing there now. Android stops, makes and starts an activity
 * again in one such step, so after it a window that was made again is back, or it isn't coming back by itself.
 */
internal fun afterThisStep(block: () -> Unit) {
    android.os.Handler(android.os.Looper.getMainLooper()).post(block)
}

private val windowKeys = WeakHashMap<ComponentActivity, String>()
private val following = WeakHashMap<ComponentActivity, Boolean>()
private const val WINDOW_STATE = "org.inkstead.app.lockWindow"

/**
 * The name of this activity's window for the app lock. It stays the same when the system makes the activity again, also
 * after it removed it in the background, so the window's time isn't lost. A new window gets a new name. Main thread,
 * after the activity's onCreate.
 */
internal fun ComponentActivity.windowKey(): String = windowKeys.getOrPut(this) {
    val name = savedStateRegistry.consumeRestoredStateForKey(WINDOW_STATE)?.getString(WINDOW_STATE) ?: UUID.randomUUID().toString()
    savedStateRegistry.registerSavedStateProvider(WINDOW_STATE) { Bundle().apply { putString(WINDOW_STATE, name) } }
    name
}

/**
 * Tells the app lock when this activity's window comes, goes or closes. Call it in onCreate, right after
 * super.onCreate: a window that is made again must be back before anything is drawn, so this can't wait for Compose.
 * Calling it again does nothing. Main thread.
 */
internal fun ComponentActivity.followAppLock() {
    val window = windowKey()
    if (following.put(this, true) != null) return
    val lock = AppLockController.of(this)
    lifecycle.addObserver(
        LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> lock.returned(window = window)
                Lifecycle.Event.ON_STOP -> lock.left(window = window, madeAgain = isChangingConfigurations)
                Lifecycle.Event.ON_DESTROY -> if (isFinishing) lock.closed(window = window)
                else -> Unit
            }
        },
    )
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
    // MainActivity did this in onCreate. Any other activity that shows this follows the lock from here on.
    DisposableEffect(activity) {
        activity.followAppLock()
        onDispose { }
    }
    val hide = lock.hidesInAppSwitcher
    LaunchedEffect(hide) { hideFromRecents(activity, hide) }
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
    ) {
        // Back leaves the app instead of closing the lock.
        BackHandler { activity.moveTaskToBack(true) }
        AppLockScreen(onUnlock = ask)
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

/** "Inkstead is locked" and the button that asks again. */
@Composable
fun AppLockScreen(onUnlock: () -> Unit) {
    val ink = LocalInkColors.current
    val lockedTitle = stringResource(R.string.applock_locked_title)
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
                Footer(stringResource(if (available) R.string.applock_footer else R.string.applock_no_screen_lock))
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
