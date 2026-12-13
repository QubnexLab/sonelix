"""Windows WASAPI render-loopback telemetry. Only aggregate levels are retained."""
import argparse
from datetime import datetime, timezone
import json
import math
import time
import warnings

import numpy as np


def pcm_levels(samples):
    pcm = np.asarray(samples, dtype=np.float64)
    if pcm.ndim != 2 or not pcm.size or not np.isfinite(pcm).all():
        raise ValueError("Missing or nonfinite PCM")
    peak = np.abs(pcm).max()
    rms = np.sqrt(np.mean(pcm * pcm))
    return tuple(20 * math.log10(level) if level else None for level in (peak, rms))


def fixture_band_rms_dbfs(samples, rate):
    """Measure 437–443 Hz for the calibrated 440 Hz FLAC; average channel powers."""
    window = np.hanning(len(samples))
    spectrum = np.fft.rfft(samples * window[:, None], axis=0)
    frequencies = np.fft.rfftfreq(len(samples), 1 / rate)
    band = spectrum[(frequencies >= 437) & (frequencies <= 443)]
    # One-sided Parseval sum, corrected for the Hann window's mean square.
    power = 2 * np.square(np.abs(band)).sum(axis=0).mean()
    power /= len(samples) * np.dot(window, window)
    return 10 * math.log10(power) if power else None


def main():
    import soundcard as sc

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--endpoint-id", required=True)
    parser.add_argument("--seconds", type=int, default=2)
    args = parser.parse_args()
    if args.seconds < 1:
        parser.error("--seconds must be positive")
    matches = [device for device in sc.all_microphones(include_loopback=True)
               if device.isloopback and device.id == args.endpoint_id]
    if len(matches) != 1:
        parser.error("Pinned render loopback unavailable")
    device, = matches
    rate = 48000
    with device.recorder(samplerate=rate) as recorder:
        for _ in range(args.seconds):
            start = time.monotonic()
            utc = datetime.now(timezone.utc).isoformat()
            with warnings.catch_warnings(record=True) as issues:
                warnings.simplefilter("always")
                samples = recorder.record(numframes=rate)
            if len(samples) != rate:
                raise RuntimeError("Incomplete PCM window")
            peak, rms = pcm_levels(samples)
            print(json.dumps({
                "utc_start": utc, "elapsed_s": time.monotonic() - start,
                "endpoint_id": device.id, "default_endpoint_id": sc.default_speaker().id,
                "sample_rate": rate, "frames": len(samples), "channels": samples.shape[1],
                "peak_dbfs": peak, "rms_dbfs": rms,
                "fixture_band_rms_dbfs": fixture_band_rms_dbfs(samples, rate),
                "capture_warnings": [str(issue.message) for issue in issues],
            }), flush=True)


if __name__ == "__main__":
    main()
