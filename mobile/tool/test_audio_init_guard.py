import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
HANDLER = ROOT / "app" / "lib" / "src" / "audio" / "audio_handler.dart"

class AudioInitGuardTests(unittest.TestCase):
    def test_restore_audio_settings_is_non_blocking_and_bounded(self):
        s = HANDLER.read_text(encoding="utf-8")
        self.assertIn("unawaited(_restoreAudioSettings()", s)
        self.assertIn("timeout(const Duration(seconds: 5)", s)
        self.assertIn("restoreAudioSettings timeout", s)
        self.assertIn("restoreAudioSettings error", s)

    def test_effect_calls_have_timeouts(self):
        s = HANDLER.read_text(encoding="utf-8")
        self.assertIn("setEnabled(norm).timeout(const Duration(seconds: 2))", s)
        self.assertIn("setEnabled(eqEnabled).timeout(const Duration(seconds: 2))", s)
        self.assertIn("parameters.timeout(const Duration(seconds: 2))", s)

    def test_loudness_label_is_honest(self):
        ui = (ROOT / "app" / "lib" / "src" / "player" / "now_playing_screen.dart").read_text(encoding="utf-8")
        self.assertIn("Loudness enhancement", ui)
        self.assertIn("Not track ReplayGain normalization", ui)
        self.assertNotIn("title: const Text('Volume normalization')", ui)

if __name__ == "__main__":
    unittest.main()
