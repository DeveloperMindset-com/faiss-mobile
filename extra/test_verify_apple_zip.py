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
        with ZipFile(self.path, "w") as archive:
            archive.writestr(root, b"")
            if mode == "empty":
                return
            libraries = []
            for identifier in ["ios-arm64", "macos-arm64"]:
                filename = f"lib{name}.a"
                libraries.append(dict(LibraryIdentifier=identifier, LibraryPath=filename))
                if identifier == "macos-arm64" and mode == "missing":
                    continue
                payload = b"" if mode == "zero" else b"synthetic payload"
                archive.writestr(root + identifier + "/" + filename, payload)
            if mode == "no-slices":
                libraries = []
            if mode == "duplicate":
                libraries.append(libraries[0])
            archive.writestr(root + "Info.plist", plistlib.dumps(dict(AvailableLibraries=libraries)))

    def test_valid_pair(self):
        for name in ("faiss", "faiss_c"):
            with self.subTest(name=name):
                self.make_archive(name)
                verify(self.path, name)

    def test_rejects_an_empty_directory_for_either_target(self):
        for name in ("faiss", "faiss_c"):
            with self.subTest(name=name):
                self.make_archive(name, "empty")
                with self.assertRaisesRegex(ValueError, "Info.plist"):
                    verify(self.path, name)

    def test_checks_all_declared_slices(self):
        for mode in ("missing", "zero", "no-slices", "duplicate"):
            with self.subTest(mode=mode):
                self.make_archive(mode=mode)
                with self.assertRaises(ValueError):
                    verify(self.path, "faiss")

    def test_swapped_archives(self):
        self.make_archive("faiss_c")
        with self.assertRaisesRegex(ValueError, "Info.plist"):
            verify(self.path, "faiss")
