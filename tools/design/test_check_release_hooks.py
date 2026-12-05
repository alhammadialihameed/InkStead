# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for check_release_hooks.py."""
import re
import unittest

import check_release_hooks as check

READ = 'let on = ProcessInfo.processInfo.arguments.contains("-demo.x")\n'


def found(text: str, path: str = "apple/Inkstead/X.swift") -> list[str]:
    return check.findings(path, text)[0]


class ReleaseHooksTest(unittest.TestCase):
    def test_a_read_outside_debug_is_found_with_its_line(self):
        self.assertEqual(found("\n" + READ), ["apple/Inkstead/X.swift:2: Release reads -demo.x; use TestSwitches"])

    def test_every_kind_of_read_is_found(self):
        for line in ['ProcessInfo.processInfo.environment["X"]', "CommandLine.arguments", 'getenv("X")',
                     "CommandLine.unsafeArgv[1]", "CommandLine.argc",
                     "UserDefaults.argumentDomain", "ProcessInfo\n    .processInfo\n    .arguments"]:
            self.assertEqual(len(found(line)), 1, line)

    def test_debug_only_code_passes(self):
        for before, after in [("#if DEBUG\n", "#endif"), ("#if DEBUG && os(iOS)\n", "#endif"),
                              ("#if !DEBUG\n#else\n", "#endif"), ("#if os(iOS)\n#if DEBUG\n", "#endif\n#endif"),
                              ("#if os(iOS)\n#elseif DEBUG\n", "#endif")]:
            self.assertEqual(found(before + READ + after), [], before)

    def test_code_release_can_compile_is_found(self):
        for before, after in [("#if DEBUG\n#else\n", "#endif"), ("#if DEBUG || BETA\n", "#endif"),
                              ("#if !DEBUG\n", "#endif"), ("#if DEBUG\n#endif\n", ""), ("#if NOT_DEBUG\n", "#endif"),
                              ("#if DEBUG\n#elseif os(iOS)\n", "#endif"),
                              ("#if os(iOS) && !(BETA && DEBUG)\n", "#endif")]:
            self.assertEqual(len(found(before + READ + after)), 1, before)

    def test_a_saved_test_setting_is_found_and_an_ordinary_one_is_not(self):
        self.assertEqual(len(found('defaults.string(forKey: "test.storeError")')), 1)
        self.assertEqual(len(found('defaults.bool(forKey: "applock.fakeAuth")')), 1)
        self.assertEqual(len(found('@AppStorage("demo.mode") var mode = false')), 1)
        self.assertEqual(found('defaults.bool(forKey: "study.readAloud")'), [])

    def test_a_saved_test_setting_read_through_a_constant_is_found(self):
        text = 'enum K { static let store = "test.storeError" }\nlet x = defaults.string(forKey: K.store)\n'
        self.assertEqual(len(found(text)), 1)
        self.assertEqual(len(found('static let key = "test.x"\nlet y = defaults.bool(forKey: Self.key)')), 1)
        self.assertEqual(found('static let key = "study.readAloud"\nlet y = defaults.bool(forKey: Self.key)'), [])
        self.assertEqual(found('#if DEBUG\nstatic let key = "test.x"\nlet y = defaults.bool(forKey: Self.key)\n#endif'), [])

    def test_a_directive_inside_a_multi_line_string_is_not_a_directive(self):
        text = 'let s = """\n#if DEBUG\n"""\n' + READ + 'let t = """\n#endif\n"""\n'
        self.assertEqual(len(found(text)), 1)
        self.assertEqual(found('let s = """\n#if DEBUG\nabc\n"""\n'), [])

    def test_an_interpolation_in_a_multi_line_string_is_still_code(self):
        text = 'let s = """\n\\(ProcessInfo.processInfo.arguments.contains("-x"))\n"""\n'
        self.assertEqual(len(found(text)), 1)
        self.assertEqual(found('#if DEBUG\n' + text + '#endif\n'), [])

    def test_the_performance_switches_that_write_to_the_library_are_debug_only(self):
        path = "apple/Inkstead/Library/LibraryStore.swift"
        for name in ["-demo.perf", "-perf.openCycle"]:
            self.assertNotIn((path, name), check.ALLOWED)
            text = f'ProcessInfo.processInfo.arguments.contains("{name}")'
            self.assertEqual(len(check.findings(path, text)[0]), 1, name)

    def test_process_info_kept_in_a_variable_is_found(self):
        self.assertEqual(len(found("let info = ProcessInfo.processInfo\nprint(info.arguments)")), 1)
        self.assertEqual(len(found("let info: ProcessInfo = .processInfo")), 1)
        self.assertEqual(found("ProcessInfo.processInfo.physicalMemory"), [])

    def test_comments_do_not_count_and_strings_do_not_hide_code(self):
        self.assertEqual(found("// " + READ + "/* /* " + READ + " */ " + READ + " */"), [])
        self.assertEqual(len(found('let url = "https://x"; ' + READ)), 1)
        self.assertEqual(len(found('let s = "/*"\n' + READ)), 1)

    def test_an_allowed_read_passes_only_in_its_file(self):
        path, name = "apple/Inkstead/App/Perf.swift", "-perf.frames"
        text = f'ProcessInfo.processInfo.arguments.contains("{name}")'
        self.assertEqual(check.findings(path, text), ([], {(path, name)}))
        self.assertEqual(len(found(text)), 1)

    def test_a_protected_setting_needs_the_helper(self):
        lock = "apple/Inkstead/Encryption/AppLock.swift"
        for line in ["defaults.string(forKey: AppLockRules.key)", 'defaults.object(forKey: "privacy.appLock")',
                     '@AppStorage("privacy.crashReports") var x = ""', 'UserDefaults.standard.flag("sync.lanEnabled", default: true)']:
            self.assertEqual(len(found(line, lock)), 1, line)
        self.assertEqual(found("ProtectedSettings.string(AppLockRules.key, in: defaults)", lock), [])
        self.assertEqual(found("defaults.set(x, forKey: AppLockRules.key)", lock), [])
        self.assertEqual(len(found("defaults.data(forKey: key)", "apple/Inkstead/Core/CloudFolderTypes.swift")), 1)
        self.assertEqual(found("defaults.data(forKey: key)"), [])
        self.assertEqual(len(found("defaults.data(forKey: bookmarkKey)", "apple/Inkstead/Settings/BackupFolder.swift")), 1)
        self.assertEqual(found("defaults.data(forKey: bookmarkKey)"), [])

    def test_managed_and_shared_keys_cannot_be_read_directly(self):
        for path, key in [
            ("apple/Inkstead/X.swift", '"com.apple.configuration.managed"'),
            ("apple/Inkstead/X.swift", "AIManaged.key"),
            ("apple/InksteadWidgets/X.swift", '"share.webPages"'),
            ("apple/InksteadShare/X.swift", '"capture.request"'),
            ("apple/Inkstead/X.swift", '"today.snapshot"'),
        ]:
            with self.subTest(path=path, key=key):
                read = f"UserDefaults.standard.object(forKey: {key})"
                self.assertEqual(found(read, path), [
                    f"{path}:1: {key} is read without ProtectedSettings or GroupSettings, so a launch argument can change it"
                ])
                self.assertEqual(found(f"defaults.set(value, forKey: {key})", path), [])

    def test_only_the_guarded_managed_defaults_read_is_allowed(self):
        path = "apple/Inkstead/AI/AIBasics.swift"
        read = "guard let raw = defaults.object(forKey: key) else { return .none }"
        guard = "if ProtectedSettings.ignoresArgument(for: key) { return .argument }"
        self.assertEqual(found(f"{guard}\n{read}", path), [])
        self.assertEqual(len(found(read, path)), 1)

    def test_the_list_is_the_apps_own(self):
        swift = (check.ROOT / "apple/Inkstead/App/ProtectedSettings.swift").read_text(encoding="utf-8")
        block = swift[swift.index("static let keys"):]
        names = set(re.findall(r'"([^"]+)"', block[:block.index("]\n")]))
        self.assertEqual(names, {name.strip('"') for name in check.PROTECTED if name.startswith('"')})

    def test_unbalanced_conditions_fail(self):
        self.assertEqual(len(found("#if DEBUG\n" + READ)), 1)
        self.assertEqual(len(found("#endif\n")), 1)
        self.assertEqual(len(found("/* " + READ)), 1)


if __name__ == "__main__":
    unittest.main()
