"""Validate the two Apple archives made by faiss.sh, without extracting them."""
import plistlib
import sys
from pathlib import Path
from zipfile import BadZipFile, ZipFile


def verify(path, name):
    root = name + ".xcframework/"
    with ZipFile(path) as archive:
        entries = archive.namelist()
        info = root + "Info.plist"
        if entries.count(info) != 1 or not 0 < archive.getinfo(info).file_size <= 1024 * 1024:
            raise ValueError(f"{path} needs one nonempty {info}")
        plist = plistlib.loads(archive.read(info))
        libraries = plist.get("AvailableLibraries") if isinstance(plist, dict) else None
        if not isinstance(libraries, list) or not libraries:
            raise ValueError(f"{path} has no library slices")
        seen = set()
        for library in libraries:
            if not isinstance(library, dict):
                raise ValueError(f"{path} has an invalid slice")
            identifier = library.get("LibraryIdentifier")
            if (not isinstance(identifier, str) or identifier in ("", ".", "..") or identifier in seen
                    or "/" in identifier or "\\" in identifier):
                raise ValueError(f"{path} has an invalid or duplicate slice identifier")
            seen.add(identifier)
            filename = f"lib{name}.a"
            member = f"{root}{identifier}/{filename}"
            if (library.get("LibraryPath") != filename or entries.count(member) != 1
                    or not archive.getinfo(member).file_size):
                raise ValueError(f"{path} needs a nonempty {member}")
        if archive.testzip() is not None:
            raise ValueError(f"{path} failed ZIP integrity checks")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Expected the faiss and faiss_c XCFramework ZIPs in that order")
    for path, name in zip(sys.argv[1:], ("faiss", "faiss_c")):
        try:
            verify(Path(path), name)
        except (OSError, ValueError, BadZipFile, plistlib.InvalidFileException) as error:
            sys.exit(f"Apple archive check failed for {path}: {error}")
