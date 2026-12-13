import unittest

import numpy as np

from render_levels import pcm_levels


class RenderLevelsTest(unittest.TestCase):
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
