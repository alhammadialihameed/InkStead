# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for check_android_launch_extras.py, on the app's own sources with one thing changed."""

import unittest

import check_android_launch_extras as check

FILES, MANIFESTS, BUILD = check.load()
MAIN = check.APP + "MainActivity.kt"
MANIFEST = "android/app/src/main/AndroidManifest.xml"


def changed(path: str, old: str, new: str) -> list:
    text = FILES[path]
    assert old in text, f"{path} has no {old}"
    return check.problems({**FILES, path: text.replace(old, new, 1)}, MANIFESTS, BUILD)


def added(path: str, text: str) -> list:
    return check.problems({**FILES, path: text}, MANIFESTS, BUILD)


def manifest(old: str, new: str) -> list:
    text = MANIFESTS[MANIFEST]
    assert old in text, f"the manifest has no {old}"
    return check.problems(FILES, {**MANIFESTS, MANIFEST: text.replace(old, new, 1)}, BUILD)


class AndroidLaunchExtras(unittest.TestCase):
    def test_the_app_today(self):
        self.assertEqual(check.problems(FILES, MANIFESTS, BUILD), [])

    def test_every_test_extra_is_read_with_the_helper(self):
        for key in check.TEST_KEYS:
            self.assertIn(f'(intent, "{key}")', FILES[MAIN])

    def test_every_test_extra_read_directly_fails(self):
        for key in check.TEST_KEYS:
            name = "text" if key in ("tray.narrowMode", "lumen.on") else "flag"
            old = f'DebugExtras.{name}(intent, "{key}")'
            for new in (f'intent?.getBooleanExtra("{key}", false) == true',
                        f'(BuildConfig.DEBUG || BuildConfig.PERF_HOOKS) && intent.hasExtra("{key}")',
                        f'intent?.extras?.getBoolean("{key}") == true',
                        f'with(intent) {{ getBooleanExtra(\n    "{key}", false) }}'):
                with self.subTest(key=key, new=new):
                    self.assertTrue(changed(MAIN, old, new))

    def test_a_new_extra_under_another_name_fails(self):
        self.assertTrue(changed(MAIN, 'DebugExtras.flag(intent, "demo.perf")', "intent.getBooleanExtra(NEW_KEY, false)"))
        self.assertTrue(added(check.APP + "New.kt", "val on = start.getStringExtra(KEY)"))
        self.assertTrue(added(check.APP + "New.kt", "val uri = intent?.data"))
        self.assertTrue(added("android/app/src/nativenew/New.java", 'boolean on = getIntent().hasExtra("x");'))

    def test_a_listed_file_may_read_only_its_keys(self):
        path = check.APP + "reader/PendingShare.kt"
        self.assertTrue(changed(path, "getStringExtra(Intent.EXTRA_TEXT)", "getStringExtra(Intent.EXTRA_HTML_TEXT)"))

    def test_a_test_extra_named_in_a_constant_fails(self):
        self.assertTrue(added(check.APP + "New.kt", 'const val KEY = "demo.perf"'))

    def test_package_names_and_flag_keys_are_not_intent_reads(self):
        names = 'package app.lumen.extras\nimport app.lumen.extras.Panel\nval key = "lumen.extras"\n'
        self.assertEqual(check.source_problems({"Panel.kt": names}), [])
        for read in ("intent.extras", '"""${intent.extras}"""', "other.extras", "intent?.extras"):
            self.assertTrue(check.source_problems({"Panel.kt": names + "val data = " + read}))

    def test_comments_do_not_count(self):
        self.assertEqual(added(check.APP + "New.kt", '// intent.getStringExtra("demo.perf")\n/** intent.data */\n'), [])

    def test_the_helper_must_check_debug_first(self):
        self.assertTrue(changed(check.HELPER, "BuildConfig.DEBUG && ", ""))
        self.assertTrue(changed(check.HELPER, "if (BuildConfig.DEBUG) ", "if (true) "))
        self.assertTrue(changed(check.HELPER, "BuildConfig.DEBUG && ", "(BuildConfig.DEBUG || BuildConfig.PROFILEABLE) && "))
        self.assertTrue(changed(check.HELPER, "    fun text", "    fun any(i: Intent) = i.getStringExtra(\"x\")\n\n    fun text"))
        self.assertTrue(changed(check.HELPER, "import org.inkstead.app.BuildConfig", "import org.example.BuildConfig"))
        self.assertTrue(check.problems({k: v for k, v in FILES.items() if k != check.HELPER}, MANIFESTS, BUILD))

    def test_perf_hooks_stay_out(self):
        self.assertTrue(check.problems(FILES, MANIFESTS, BUILD + '\nbuildConfigField("boolean", "PERF_HOOKS", "true")'))
        self.assertTrue(added(check.APP + "New.kt", "val on = BuildConfig.PERF_HOOKS"))

    def test_a_newly_exported_component_fails(self):
        for new in ('<activity android:name=".New" android:exported="true" />',
                    '<service android:name=".New"><intent-filter /></service>',
                    '<receiver android:name=".New" android:exported="@bool/on" />',
                    '<activity-alias android:name=".New" android:exported="true" android:targetActivity=".MainActivity" />',
                    '<provider android:name=".New" android:exported="true" />'):
            with self.subTest(new=new):
                self.assertTrue(manifest("</application>", new + "</application>"))
        other = '<manifest xmlns:android="http://schemas.android.com/apk/res/android"><application>' \
                '<activity android:name=".New" android:exported="true" /></application></manifest>'
        self.assertTrue(check.problems(FILES, {**MANIFESTS, "android/app/src/release/AndroidManifest.xml": other}, BUILD))

    def test_an_exported_component_keeps_its_permission_actions_and_schemes(self):
        self.assertTrue(manifest('android:permission="android.permission.BIND_QUICK_SETTINGS_TILE"', ""))
        self.assertTrue(manifest('android:scheme="inkstead"', 'android:scheme="https"'))
        self.assertTrue(manifest("android.intent.action.SEND", "android.intent.action.VIEW"))

    def test_a_closed_component_leaves_the_list(self):
        self.assertTrue(manifest('android:name=".sync.OAuthRedirectActivity"\n            android:exported="true"',
                                 'android:name=".sync.OAuthRedirectActivity"\n            android:exported="false"'))

    def test_an_intent_read_without_naming_its_parts_fails(self):
        for new in ("val read = intent::getStringExtra",
                    "val read = Intent::getBooleanExtra",
                    "val read = intent :: hasExtra",
                    "with(intent) { open(data, action) }",
                    "with(startIntent) { open(dataString) }",
                    "intent?.run { open(data) }",
                    "launchIntent.apply { open(action) }"):
            with self.subTest(new=new):
                self.assertTrue(added(check.APP + "New.kt", new))

    def test_a_test_extra_built_from_pieces_fails(self):
        for new in ('val key = "demo." + "perf"', "val key = 'perf.' + frames", 'val key = "tray." + mode',
                    'val key = "touch." + "record"', 'val key = "inkstead.scan" + "Samples"',
                    'val key = "inkstead." + "scanSamplesNext"'):
            with self.subTest(new=new):
                self.assertTrue(added(check.APP + "New.kt", new))

    def test_debug_extras_is_given_a_test_extra_written_out(self):
        for new in ("DebugExtras.flag(intent, KEY)", 'DebugExtras.flag(intent, "demo.$name")',
                    'DebugExtras.text(intent, "other.key")', 'DebugExtras.flag(intent, "demo.perf" + suffix)',
                    "DebugExtras.flag(intent)"):
            with self.subTest(new=new):
                self.assertTrue(changed(MAIN, 'DebugExtras.flag(intent, "demo.perf")', new))

    def test_a_debuggable_build_fails(self):
        for new in ("isDebuggable = true", "isDebuggable=true", "debuggable(true)", "debuggable = true"):
            with self.subTest(new=new):
                release = BUILD.replace("isMinifyEnabled = true", "isMinifyEnabled = true\n            " + new, 1)
                self.assertNotEqual(release, BUILD)
                self.assertTrue(check.problems(FILES, MANIFESTS, release))
        self.assertTrue(manifest('android:name=".InksteadApplication"',
                                 'android:name=".InksteadApplication"\n        android:debuggable="true"'))
        self.assertEqual(manifest('android:name=".InksteadApplication"',
                                  'android:name=".InksteadApplication"\n        android:debuggable="false"'), [])
        self.assertEqual(check.problems(FILES, MANIFESTS, BUILD + "\n// isDebuggable = true\n"), [])

    def test_a_receiver_exported_in_code_fails(self):
        path = check.APP + "capture/QuickCapture.kt"
        self.assertTrue(changed(path, "Context.RECEIVER_NOT_EXPORTED", "Context.RECEIVER_EXPORTED"))
        self.assertTrue(added(check.APP + "New.kt", "ContextCompat.registerReceiver(c, r, f, ContextCompat.RECEIVER_EXPORTED)"))

    def test_an_exported_filter_keeps_its_mime_types(self):
        self.assertTrue(manifest('<data android:mimeType="application/pdf" />\n            </intent-filter>\n        </activity>',
                                 '<data android:mimeType="*/*" />\n            </intent-filter>\n        </activity>'))
        self.assertTrue(manifest('<data android:mimeType="application/pdf" />\n            </intent-filter>\n        </activity>',
                                 '<data android:mimeType="application/pdf" />\n                <data android:mimeType="video/*" />'
                                 '\n            </intent-filter>\n        </activity>'))


if __name__ == "__main__":
    unittest.main()
