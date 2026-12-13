import plistlib
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from verify_apple_zip import verify


class AppleArchiveTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / "test.zip"

    def make_archive(self, name="faiss", mode="valid"):
        root = name + ".xcframework/"
        filename = f"lib{name}.a"
        with ZipFile(self.path, "w") as archive:
            archive.writestr(root, b"")
            if mode == "empty":
                return
            libraries = []
            for identifier in ("ios-arm64", "macos-arm64"):
                libraries.append(dict(LibraryIdentifier=identifier, LibraryPath=filename))
                if identifier == "macos-arm64":
                    if mode == "missing":
                        continue
                    if mode == "wrong-directory":
                        identifier = "stale"
                payload = b"" if mode == "zero" else b"sample archive"
                archive.writestr(root + identifier + "/" + filename, payload)
            if mode == "duplicate-id":
                libraries[1] = libraries[0]
            if mode == "extra":
                archive.writestr(root + "extra/" + filename, b"stale")
            if mode == "wrong-path":
                libraries[1]["LibraryPath"] = "other.a"
            archive.writestr(root + "Info.plist", plistlib.dumps(dict(AvailableLibraries=libraries)))

    def check(self, name="faiss", expected=2):
        verify(self.path, f"{name}.xcframework", f"lib{name}.a", expected)

    def test_valid_archives(self):
        for name in ("faiss", "faiss_c"):
            with self.subTest(name=name):
                self.make_archive(name)
                self.check(name)

    def test_empty_bundle(self):
        for name in ("faiss", "faiss_c"):
            with self.subTest(name=name):
                self.make_archive(name, "empty")
                with self.assertRaisesRegex(ValueError, "Info.plist"):
                    self.check(name)

    def test_slices_must_match_manifest(self):
        for mode in ("missing", "zero", "wrong-directory", "extra", "duplicate-id", "wrong-path"):
            with self.subTest(mode=mode):
                self.make_archive(mode=mode)
                with self.assertRaises(ValueError):
                    self.check()

    def test_slice_count_matches_build(self):
        self.make_archive()
        with self.assertRaisesRegex(ValueError, "expected 3 slices"):
            self.check(expected=3)

    def test_damaged_payload(self):
        self.make_archive()
        data = self.path.read_bytes().replace(b"sample archive", b"broken archive", 1)
        self.path.write_bytes(data)
        with self.assertRaisesRegex(ValueError, "integrity"):
            self.check()

    def test_swapped_archives(self):
        self.make_archive("faiss_c")
        with self.assertRaisesRegex(ValueError, "Info.plist"):
            self.check()
