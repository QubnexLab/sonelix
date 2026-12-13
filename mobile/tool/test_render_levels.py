import unittest

import numpy as np

from render_levels import pcm_levels, fixture_band_rms_dbfs


class RenderLevelsTest(unittest.TestCase):
    def test_fixture_band_rejects_unrelated_louder_tone(self):
        time = np.arange(48000) / 48000
        fixture = 0.01 * np.sin(2 * np.pi * 440 * time)
        other = 0.4 * np.sin(2 * np.pi * 880 * time)
        stereo = np.column_stack((fixture + other, -fixture + other))
        self.assertAlmostEqual(fixture_band_rms_dbfs(stereo, 48000), -43.0103, places=3)
        self.assertIsNone(fixture_band_rms_dbfs(stereo * 0, 48000))

    def test_peak_and_rms_across_channels_without_phase_cancellation(self):
        samples = np.array([[0.5, -0.5], [0, 0]])
        peak, rms = pcm_levels(samples)
        self.assertAlmostEqual(peak, -6.0206, places=4)
        self.assertAlmostEqual(rms, -9.0309, places=4)

    def test_valid_silence_is_distinct_from_missing_pcm(self):
        self.assertEqual(pcm_levels(np.zeros((480, 2))), (None, None))
        for invalid in (np.empty((0, 2)), np.array([[np.nan]])):
            with self.assertRaises(ValueError):
                pcm_levels(invalid)
