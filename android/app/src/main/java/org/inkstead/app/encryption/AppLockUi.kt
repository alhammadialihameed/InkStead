// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.encryption

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.os.Build
import android.view.ViewTreeObserver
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
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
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
import kotlinx.coroutines.flow.first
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
import org.inkstead.inkdesign.LocalAppLocked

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
    @Volatile
    private var rule = rules.parse(prefs.getString(AppLockSettings.KEY, null))

    var settings by mutableStateOf(rule)
        private set

    @Volatile
    private var lockedFlag = rules.locksOnReturn(rule, null, System.currentTimeMillis())

    /** The lock screen covers the app. Before anything is answered or changed, use [isLockedNow]. */
    var locked by mutableStateOf(lockedFlag)
        private set

    /** No window of the app is in front, so the next one to come back decides whether it locks. */
    var away by mutableStateOf(false)
        private set

    /** Set by the app frame: a tab shows a locked notebook. */
    var lockedNotebookOpen by mutableStateOf(false)

    /** The windows in front, each from its start to its stop. Main thread. */
    private val front = java.util.Collections.newSetFromMap(java.util.WeakHashMap<Any, Boolean>())

    @Volatile
    private var leftAtMs: Long? = null
    private var checking = false

    /**
     * The app is locked, or its lock is due: it has been away long enough to lock when it comes back. From any thread.
     * The time is read first. [returned] sets the lock before it clears that time, so there is no moment in between.
     */
    fun isLockedNow(nowMs: Long = System.currentTimeMillis()): Boolean {
        val left = leftAtMs
        return (left != null && rules.locksOnReturn(rule, left, nowMs)) || lockedFlag
    }

    /** Waits until the app is back in front and unlocked; returns at once when it isn't locked and no lock is due. */
    suspend fun awaitUnlock() {
        while (isLockedNow()) snapshotFlow { away || locked }.first { !it }
    }

    private fun setLocked(value: Boolean) {
        lockedFlag = value
        locked = value
    }

    val hidesInAppSwitcher: Boolean get() = rules.hidesInAppSwitcher(settings, lockedNotebookOpen)

    val capturesWhileLocked: Boolean get() = rules.capturesWhileLocked(settings)

    fun save(next: AppLockSettings) {
        rule = rules.parse(rules.json(next))
        settings = rule
        prefs.edit().putString(AppLockSettings.KEY, rules.json(settings)).apply()
    }

    /** [window] left the screen (onStop). The app is away once none of its windows is in front. Main thread. */
    fun left(nowMs: Long = System.currentTimeMillis(), window: Any = this) {
        front.remove(window)
        if (front.isNotEmpty() || leftAtMs != null) return
        leftAtMs = nowMs
        away = true
    }

    /** [window] is back (onStart). Main thread. */
    fun returned(nowMs: Long = System.currentTimeMillis(), window: Any = this) {
        front.add(window)
        val left = leftAtMs
        if (left != null && rules.locksOnReturn(rule, left, nowMs)) setLocked(true)
        leftAtMs = null
        away = false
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
        if (ok) setLocked(false)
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
 * Over the whole activity: the lock screen as a full-screen dialog (touches and pen strokes stop
 * there), and the recents screenshot turned off while the lock is on or a locked notebook is open.
 * Nothing of the app shows above it or takes input: windows open before the lock are hidden
 * ([AppLockCover]), and new ones wait for the unlock (`mayOpenWindow`).
 */
@Composable
fun AppLockGate() {
    val context = LocalContext.current
    val activity = context.fragmentActivity() ?: return
    val lock = remember { AppLockController.of(context) }
    val owner = LocalLifecycleOwner.current
    val cover = remember(activity) { AppLockCover(activity) }
    DisposableEffect(owner, lock, cover) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_STOP -> lock.left(window = activity)
                Lifecycle.Event.ON_START -> {
                    lock.returned(window = activity)
                    // At once, before Android shows any of this activity's windows again. The lock screen comes after.
                    if (lock.locked) cover.cover()
                }
                else -> Unit
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose {
            owner.lifecycle.removeObserver(observer)
            // Gone while it was in front: it must not keep the app from counting as away.
            lock.left(window = activity)
        }
    }
    // The first time too: this runs before the activity's first frame is drawn. Only an unlock uncovers.
    DisposableEffect(lock.locked, cover) {
        if (lock.locked) cover.cover() else cover.uncover()
        onDispose {}
    }
    val hide = lock.hidesInAppSwitcher
    LaunchedEffect(hide) { hideFromRecents(activity, hide) }
    if (!lock.locked) return
    val title = stringResource(R.string.applock_check_app)
    val scope = rememberCoroutineScope()
    val ask: () -> Unit = { scope.launch { lock.unlock { DeviceAuth.check(activity, title, null) } } }
    LaunchedEffect(Unit) { ask() }
    // The lock screen is the one window that opens while the app is locked.
    CompositionLocalProvider(LocalAppLocked provides false) {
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
            CoverOtherWindows(cover)
            AppLockScreen(onUnlock = ask)
        }
    }
}

/** Inside the lock screen's window: hides the activity's other windows until the unlock. */
@Composable
private fun CoverOtherWindows(cover: AppLockCover) {
    val view = LocalView.current
    DisposableEffect(view, cover) {
        val lockScreen = view.rootView
        cover.lockScreen = lockScreen
        cover.cover()
        // Once more after this frame: another window may have opened in the same one.
        val again = Runnable { if (cover.lockScreen === lockScreen) cover.cover() }
        view.post(again)
        // And when anything takes the focus from the lock screen, or gives it back.
        val onFocus = ViewTreeObserver.OnWindowFocusChangeListener { if (cover.lockScreen === lockScreen) cover.cover() }
        view.viewTreeObserver.addOnWindowFocusChangeListener(onFocus)
        onDispose {
            view.removeCallbacks(again)
            view.viewTreeObserver.takeIf { it.isAlive }?.removeOnWindowFocusChangeListener(onFocus)
            // The gate uncovers, and only after an unlock.
            if (cover.lockScreen === lockScreen) cover.lockScreen = null
        }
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
