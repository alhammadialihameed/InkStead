#!/usr/bin/env python3
"""Tests for gen_closed_library.py: every required InkLibrary method is in the ClosedLibrary, and each throws."""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import gen_closed_library as gen  # noqa: E402

DTS = """export interface Foo { a: string; }
export interface InkLibrary {
  /** A doc comment. */
  id(): string;
  list(path: string,
    sort: Foo): Foo[];
  optional?(x: number): void;
  later?: () => void;
}
export interface InkLibrary {
  save(): Promise<void>;
  either(): Foo | Promise<Foo>;
}
"""


class GenTest(unittest.TestCase):
    def test_every_required_method_throws(self):
        text = gen.render(DTS)
        for name in ["id(): string", "list(path: string, sort: Foo): Foo[]", "either(): Foo | Promise<Foo>"]:
            self.assertIn(f"  {name} {{\n    throw new LibraryNotOpen();\n  }}", text)
        # Optional members throw too: `lib.optional?.()` must not read as "not supported".
        self.assertIn("  optional(x: number): void {\n    throw new LibraryNotOpen();\n  }", text)
        self.assertIn("  later(): void {\n    throw new LibraryNotOpen();\n  }", text)
        self.assertEqual(gen.bodies_only_throw(text), [])

    def test_a_promise_is_refused_with_a_rejected_one(self):
        text = gen.render(DTS)
        self.assertIn("  save(): Promise<void> {\n    return Promise.reject<void>(new LibraryNotOpen());\n  }", text)
        # A Promise member that throws, or another member that returns a rejected promise, is found.
        thrown = text.replace("    return Promise.reject<void>(new LibraryNotOpen());", "    throw new LibraryNotOpen();")
        self.assertEqual(gen.bodies_only_throw(thrown), ["save"])
        rejected = text.replace("  id(): string {\n    throw new LibraryNotOpen();",
                                "  id(): string {\n    return Promise.reject<void>(new LibraryNotOpen());")
        self.assertEqual(gen.bodies_only_throw(rejected), ["id"])

    def test_a_member_that_returns_is_found(self):
        text = gen.render(DTS).replace("  id(): string {\n    throw new LibraryNotOpen();", "  id(): string {\n    return '';")
        self.assertEqual(gen.bodies_only_throw(text), ["id"])
        self.assertIn("  Foo,\n  InkLibrary\n} from 'libinkstead_ohos.so';", text)

    def test_the_real_interface_is_covered(self):
        root = pathlib.Path(__file__).resolve().parents[2]
        dts = (root / gen.DTS).read_text()
        self.assertEqual((root / gen.OUT).read_text(), gen.render(dts))


if __name__ == "__main__":
    unittest.main()
