"""Check the actual native-library inventory of a Sonelix APK or base bundle."""
from pathlib import Path
import sys
from zipfile import ZipFile

SUPPORTED = {"arm64-v8a", "x86_64"}
REQUIRED = {"libapp.so", "libflutter.so", "libytm_mobile_ffi.so",
            "libdartjni.so", "libdatastore_shared_counter.so"}


def _has_notification_resource(archive: ZipFile, path: Path) -> bool:
    # Android resource-path shortening renames XML files in APKs (for example,
    # res/vO.xml). The resource's stable identity lives in resources.arsc.
    is_aab = path.suffix == ".aab"
    if is_aab:
        for name in archive.namelist():
            if name.startswith("base/res/") and "ic_notification" in name.lower():
                return True
        for table in ("base/resources.pb", "base/resources.arsc"):
            if table in archive.namelist() and b"ic_notification" in archive.read(table):
                return True
        return False
    if "resources.arsc" in archive.namelist():
        return b"ic_notification" in archive.read("resources.arsc")
    return False


def verify(path):
    split = {"app-arm64-v8a-release.apk": {"arm64-v8a"},
             "app-x86_64-release.apk": {"x86_64"}}
    expected = split.get(path.name, SUPPORTED)
    prefix = "base/lib/" if path.suffix == ".aab" else "lib/"
    libraries = {}
    with ZipFile(path) as archive:
        if not _has_notification_resource(archive, path):
            raise ValueError(f"{path.name}: media notification resource missing: ic_notification")
        for entry in archive.infolist():
            if entry.filename.startswith(prefix) and entry.filename.endswith(".so"):
                parts = entry.filename.removeprefix(prefix).split("/")
                if len(parts) != 2:
                    continue
                abi, name = parts
                libraries.setdefault(abi, set()).add(name)
    if libraries.keys() != expected:
        raise ValueError(f"{path.name}: expected {sorted(expected)}, found {sorted(libraries)}")
    inventory = REQUIRED.union(*libraries.values())
    for abi, names in libraries.items():
        if missing := inventory - names:
            raise ValueError(f"{path.name}: {abi} lacks {sorted(missing)}")


if __name__ == "__main__":
    for filename in sys.argv[1:]:
        verify(Path(filename))
