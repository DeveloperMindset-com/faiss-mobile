"""Check the static libraries declared by a FAISS XCFramework without extracting it."""
import plistlib
import stat
import sys
from collections import Counter
from xml.parsers.expat import ExpatError
from zipfile import BadZipFile, ZipFile
from zlib import error as ZlibError


def verify(path, bundle, library, expected):
    with ZipFile(path) as archive:
        counts = Counter(archive.namelist())

        def require_file(name):
            if counts[name] != 1:
                raise ValueError(f"expected exactly one {name}")
            entry = archive.getinfo(name)
            if not entry.file_size or stat.S_ISLNK(entry.external_attr >> 16):
                raise ValueError(f"expected a nonempty file at {name}")
            return entry

        info = require_file(f"{bundle}/Info.plist")
        if info.file_size > 1024 * 1024:
            raise ValueError("Info.plist exceeds 1 MiB")
        plist = plistlib.loads(archive.read(info))
        slices = plist.get("AvailableLibraries") if isinstance(plist, dict) else None
        if not isinstance(slices, list) or not slices or len(slices) != expected:
            raise ValueError(f"expected {expected} slices in Info.plist")

        seen = set()
        for item in slices:
            if not isinstance(item, dict) or item.get("LibraryPath") != library:
                raise ValueError(f"expected LibraryPath {library}")
            identifier = item.get("LibraryIdentifier")
            if (not isinstance(identifier, str) or identifier in ("", ".", "..")
                    or "/" in identifier or "\\" in identifier or identifier in seen):
                raise ValueError(f"invalid or repeated LibraryIdentifier {identifier!r}")
            seen.add(identifier)
            require_file(f"{bundle}/{identifier}/{library}")

        if sum(n for name, n in counts.items() if name.endswith("/" + library)) != expected:
            raise ValueError(f"unexpected extra copies of {library}")
        damaged = archive.testzip()
        if damaged is not None:
            raise ValueError(f"ZIP integrity check failed for {damaged}")


if __name__ == "__main__":
    if len(sys.argv) != 5:
        sys.exit("usage: verify_apple_zip.py ZIP XCFRAMEWORK LIBRARY SLICE_COUNT")
    try:
        verify(sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]))
        print(f"{sys.argv[1]}: verified {sys.argv[4]} slices of {sys.argv[3]}")
    except (OSError, ValueError, BadZipFile, plistlib.InvalidFileException, ExpatError, ZlibError) as exc:
        sys.exit(f"{sys.argv[1]}: {exc}")
