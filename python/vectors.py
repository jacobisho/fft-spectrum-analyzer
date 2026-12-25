"""Test signals. Each one is a whole number of frames of 16-bit complex samples."""

import numpy as np

FULL = 32767


def signals(n, seed=1):
    rng = np.random.default_rng(seed)
    t = np.arange(n)
    tone = lambda b, a, phase=0.0: a * np.exp(1j * (2 * np.pi * b * t / n + phase))
    real = lambda b, a, phase=0.0: a * np.cos(2 * np.pi * b * t / n + phase) + 0j
    q = n // 8
    impulse = np.zeros(n, complex)
    impulse[3] = FULL
    out = {
        "silence": np.zeros(n, complex),
        "impulse": impulse,
        "dc": np.full(n, 12000 + 0j),
        "tone": real(q, 30000),
        "tone between bins": real(q + 0.37, 30000, 0.4),
        "complex tone": tone(n - 3, 30000),
        "two tones, 60 dB apart": real(q, 30000) + real(3 * q + 0.2, 30, 1.1),
        "multi-tone": sum(real(b, 4000, p) for b, p in zip((1.0, 1.7 * q, 2.4 * q, 3.1 * q, 3.6 * q), (0, 1, 2, 3, 4))),
        "full-scale square": np.where((t // 4) % 2 == 0, FULL, -FULL - 1) + 0j,
        "largest complex tone": np.full(n, complex(FULL, FULL)) * np.exp(1j * np.pi / 2 * (t % 4)),
        "most negative": np.full(n, complex(-32768, -32768)),
        "quiet noise": rng.normal(0, 3, n) + 1j * rng.normal(0, 3, n),
        "noise": rng.normal(0, 8000, n) + 1j * rng.normal(0, 8000, n),
        "loud noise": rng.integers(-32768, 32768, n) + 1j * rng.integers(-32768, 32768, n),
        "tone in noise": real(q + 2, 500) + rng.normal(0, 2000, n),
    }
    clip = lambda v: np.clip(np.rint(v), -32768, 32767)
    return {k: clip(v.real) + 1j * clip(v.imag) for k, v in out.items()}
