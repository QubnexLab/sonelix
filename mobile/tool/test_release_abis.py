from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from zipfile import ZipFile

from check_release_abis import REQUIRED, verify


class ReleaseAbiTest(unittest.TestCase):
    def archive(self, name, libraries, icon=True):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        path = Path(directory.name) / name
        prefix = "base/lib" if name.endswith(".aab") else "lib"
        with ZipFile(path, "w") as archive:
            table = "base/resources.arsc" if name.endswith(".aab") else "resources.arsc"
            archive.writestr(table, b"ic_notification" if icon else b"other resources")
            for abi, names in libraries.items():
                for library in names:
                    archive.writestr(f"{prefix}/{abi}/{library}", b"fixture")
        return path

    def test_plugin_only_directory_rejected_in_universal_and_bundle(self):
        for name in ("app-release.apk", "app-release.aab"):
            with self.subTest(name=name):
                path = self.archive(name, {"arm64-v8a": REQUIRED, "x86_64": REQUIRED,
                                           "armeabi-v7a": {"libdartjni.so"}})
                with self.assertRaisesRegex(ValueError, "armeabi-v7a"):
                    verify(path)

    def test_missing_runtime_library_rejected_in_split(self):
        path = self.archive("app-arm64-v8a-release.apk",
                            {"arm64-v8a": REQUIRED - {"libflutter.so"}})
        with self.assertRaisesRegex(ValueError, "libflutter.so"):
            verify(path)

    def test_complete_universal_and_split_accepted(self):
        verify(self.archive("app-release.apk", {"arm64-v8a": REQUIRED, "x86_64": REQUIRED}))
        verify(self.archive("app-x86_64-release.apk", {"x86_64": REQUIRED}))

    def test_media_notification_icon_must_survive_release_shrinking(self):
        for name in ("app-release.apk", "app-release.aab"):
            path = self.archive(name, {"arm64-v8a": REQUIRED, "x86_64": REQUIRED}, icon=False)
            with self.assertRaisesRegex(ValueError, "ic_notification"):
                verify(path)
