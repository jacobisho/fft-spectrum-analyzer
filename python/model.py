"""Two reference models: numpy's FFT, and an integer copy of what the hardware does.

Outputs are in the units of the hardware: X[k] * 2 / N.
"""

import numpy as np

COEF_F = 16
WINDOWS = ("rectangular", "hann", "blackman")


def window(kind, n):
    a = 2 * np.pi * np.arange(n) / n
    if kind == 0:
        return np.ones(n)
    if kind == 1:
        return 0.5 - 0.5 * np.cos(a)
    return 0.42 - 0.5 * np.cos(a) + 0.08 * np.cos(2 * a)


def reference(x, n, kind):
    """The exact answer, using numpy.fft. x is complex integers, any whole number of frames."""
    frames = np.asarray(x, dtype=np.complex128).reshape(-1, n)
    return np.fft.fft(frames * window(kind, n), axis=1) * 2 / n


def _coef(v):
    return np.floor(np.abs(v) * 2**COEF_F + 0.5).astype(np.int64) * np.where(v < 0, -1, 1)


def _halve(v):
    return (v >> 1) + ((v & 3) == 3)  # ties go to the even number


def _round(v, bits):
    return (v + (1 << (bits - 1))) >> bits


def fixed(x, n, kind):
    """What the hardware should give, to the last bit."""
    x = np.asarray(x).reshape(-1, n)
    w = _coef(window(kind, n))
    re = _round(np.rint(x.real).astype(np.int64) * w, COEF_F - 1)
    im = _round(np.rint(x.imag).astype(np.int64) * w, COEF_F - 1)
    size = n
    while size > 1:
        half = size // 2
        re, im = re.reshape(len(x), -1, 2, half), im.reshape(len(x), -1, 2, half)
        a_re, b_re, a_im, b_im = re[:, :, 0], re[:, :, 1], im[:, :, 0], im[:, :, 1]
        s_re, s_im, d_re, d_im = _halve(a_re + b_re), _halve(a_im + b_im), _halve(a_re - b_re), _halve(a_im - b_im)
        angle = 2 * np.pi * np.arange(half) / size
        c, s = _coef(np.cos(angle)), _coef(-np.sin(angle))
        re = np.stack([s_re, _round(d_re * c - d_im * s, COEF_F)], axis=2)
        im = np.stack([s_im, _round(d_re * s + d_im * c, COEF_F)], axis=2)
        size = half
    bits = int(np.log2(n))
    order = np.array([int(format(k, "0%db" % bits)[::-1], 2) for k in range(n)])
    return re.reshape(len(x), n)[:, order], im.reshape(len(x), n)[:, order]


def error_bound(n, peak):
    """The most any output can be wrong by, for inputs no larger than peak.

    Adds up the worst case of every rounding step and every rounded coefficient. See docs/error-bound.md.
    """
    p = 2 * peak
    r = np.sqrt(0.5)  # half a step in each of the two parts
    q = np.sqrt(2) * 2.0 ** -(COEF_F + 1)  # largest error in a twiddle factor
    e = r + p * 2.0 ** -(COEF_F + 1)  # window
    stages = int(np.log2(n))
    for s in range(stages):
        e += r
        if s < stages - 1:
            e = e * (1 + q) + p * q + r
    return e
