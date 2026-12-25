"""Runs every check. Use `make test`, or `make test SIM=nvc` to pick the simulator."""

import argparse
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from math import isqrt

import numpy as np

import model
import sim
import vectors

BUILD = sim.ROOT / "build"
CONFIGS = [(8, 1), (16, 0), (64, 1), (256, 0), (256, 1), (256, 2), (512, 1), (1024, 1)]
FRAMES_OF_NOISE = 20
DIGITS = {"1000000": 0, "1111001": 1, "0100100": 2, "0110000": 3, "0011001": 4, "0010010": 5, "0000010": 6,
          "1111000": 7, "0000000": 8, "0010000": 9}


def stimulus(n):
    named = vectors.signals(n)
    rng = np.random.default_rng(7)
    extra = np.rint(rng.uniform(-32768, 32767, (2, FRAMES_OF_NOISE * n)))
    return list(named), np.concatenate(list(named.values()) + [extra[0] + 1j * extra[1]])


def run_core(which, build, n, kind, gaps=True):
    """Simulates one setup. Returns signal names, input, complex result, magnitude and power, by frame."""
    names, x = stimulus(n)
    work = BUILD / which / ("core_%d_%d%s" % (n, kind, "" if gaps else "_nogaps"))
    work.mkdir(parents=True, exist_ok=True)
    np.savetxt(work / "stimulus.txt", np.c_[x.real, x.imag], fmt="%d")
    sim.simulate(which, build, "tb_spectrum", work, {"N": n, "KIND": kind, "GAPS": str(gaps).lower()})
    out = np.loadtxt(work / "fft.txt", dtype=np.int64)[: len(x)]
    lines = [l.split() for l in (work / "mag.txt").read_text().splitlines()][: len(x)]
    if len(out) < len(x) or len(lines) < len(x):
        raise AssertionError("results are missing: %d and %d of %d" % (len(out), len(lines), len(x)))
    mag = np.array([int(a) for a, _ in lines]).reshape(-1, n)
    power = np.array([int(b, 16) for _, b in lines]).reshape(-1, n)
    return names, x.reshape(-1, n), (out[:, 0] + 1j * out[:, 1]).reshape(-1, n), mag, power


def check_core(which, build, n, kind, gaps=True):
    names, x, out, mag, power = run_core(which, build, n, kind, gaps)
    re, im = model.fixed(x, n, kind)
    wrong = int(((out.real != re) | (out.imag != im)).sum())
    assert not wrong, "%d of %d outputs differ from the integer model" % (wrong, out.size)
    exact_power = re**2 + im**2
    assert (power == exact_power).all(), "power is wrong"
    assert (mag == np.vectorize(isqrt)(exact_power)).all(), "magnitude is wrong"
    error = np.abs(out - model.reference(x, n, kind)).max(axis=1)
    limit = np.array([model.error_bound(n, np.abs(f).max()) for f in x])
    assert (error <= limit).all(), "error is over the limit: %s" % (error / limit).max()
    return "%d bins exact, largest error %.2f steps (limit %.1f)" % (out.size, error.max(), limit.max())


def check_model():
    """The integer model has to agree with numpy, and the limit has to be able to fail."""
    x = stimulus(256)[1].reshape(-1, 256)
    re, im = model.fixed(x, 256, 1)
    ref = model.reference(x, 256, 1)
    assert np.abs(re + 1j * im - ref).max() < 3
    broken = np.abs(np.roll(re + 1j * im, 1, axis=1) - ref).max(axis=1)
    assert (broken[1:] > model.error_bound(256, 32768 * 2**0.5)).sum() > 25
    assert int(np.abs(np.r_[re.ravel(), im.ravel()]).max()) < 2**17
    return "integer model within 3 steps of numpy, limit rejects a shifted spectrum"


def picture(file):
    return np.loadtxt(file, skiprows=1, dtype=int).reshape(480, 640, 3)


def bars(image):
    """Height and colour of each of the 128 bars, and a check that nothing else is drawn."""
    grid = {448 - round(i * 160 * np.log2(10) / 10) for i in range(9)}
    heights, peak = [], []
    level = 479 - np.arange(480)
    for b in range(128):
        block = image[:, 5 * b: 5 * b + 5]
        lit = (block[:, 0, 1] > 0x80)
        h = int(lit.sum())
        assert (lit == (level < h)).all(), "bar %d has a gap in it" % b
        assert (block[:, :4] == block[:, :1]).all(), "bar %d is not 4 pixels wide" % b
        assert not (block[:, 4, 1] > 0x80).any(), "bar %d has no space after it" % b
        for y in np.flatnonzero(~lit):
            assert bool(block[y, 0].any()) == (level[y] in grid), "grid line wrong at bar %d" % b
        heights.append(h)
        if h and block[479, 0, 0] == 0xFF:
            peak.append(b)
    return np.array(heights), peak


def bar_height(p):
    if p == 0:
        return 0
    top = int(p).bit_length() - 1
    return min(479, 16 * top + ((int(p) << 4 >> top) & 15))


def check_display(which, build):
    rng = np.random.default_rng(3)
    first = [int(2 ** v) for v in rng.uniform(0, 35.9, 256)]
    first[5], first[6], first[7] = 0, 1, 2**36 - 1
    second = [int(2 ** v) for v in rng.uniform(0, 28, 256)]
    second[90] = 2**29
    work = BUILD / which / "display"
    work.mkdir(parents=True, exist_ok=True)
    (work / "power.txt").write_text("".join("%09x\n" % v for v in first + second))
    log = sim.simulate(which, build, "tb_display", work)
    got, peak = bars(picture(work / "screen.ppm"))
    want = np.array([bar_height(v) for v in first[:128]])
    assert (got == want).all(), "bar heights differ at %s" % np.flatnonzero(got != want)
    assert peak == [int(np.argmax(want[2:])) + 2], "wrong bar marked as the peak"
    assert "peak after swap: 90" in log, "second frame was not shown"
    return "128 bars exact, no mixing of frames"


def readout(file):
    parts = file.read_text().split()
    d = [DIGITS[p] for p in parts[:6]]
    return d[0] * 100 + d[1] * 10 + d[2], d[3] * 100 + d[4] * 10 + d[5], parts[6]


def check_board(which, build, switches, expected_bin, label, second=None):
    work = BUILD / which / ("board_" + label)
    sim.simulate(which, build, "tb_top", work, {"SWITCHES": switches, "ADC_BIN": expected_bin})
    khz, found, leds = readout(work / "readout.txt")
    heights, peak = bars(picture(work / "screen.ppm"))
    assert found == expected_bin and peak == [expected_bin], "strongest tone in bin %d, not %d" % (found, expected_bin)
    assert khz == round(expected_bin * 50e6 / 512 / 256 / 100), "frequency shows %d" % khz
    if second:
        near = heights[second - 1: second + 3].max()
        others = np.delete(heights, np.r_[0:2, expected_bin - 4: expected_bin + 5, second - 3: second + 5])
        assert near > others.max() + 15, "weak tone is hidden"
    return "tone in bin %d, %.1f kHz, LEDs %s" % (found, khz / 10, leds)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--sim", help="ghdl or nvc")
    p.add_argument("--jobs", type=int, default=4)
    a = p.parse_args()
    which = sim.pick(a.sim)
    build = BUILD / which / "lib"
    start = time.time()
    sim.build(which, build)
    print("compiled with %s in %.1f s" % (which, time.time() - start))
    jobs = [("Python models", check_model)]
    for n, k in CONFIGS:
        jobs.append(("core, %d points, %s window" % (n, model.WINDOWS[k]), lambda n=n, k=k: check_core(which, build, n, k)))
    jobs.append(("core, 256 points, no pauses", lambda: check_core(which, build, 256, 1, False)))
    jobs.append(("display", lambda: check_display(which, build)))
    jobs.append(("board, two tones and noise", lambda: check_board(which, build, 0b01_1100_0101, 24, "tones", 98)))
    jobs.append(("board, ADC input", lambda: check_board(which, build, 0b10_0000_0000, 40, "adc")))

    def attempt(job):
        t = time.time()
        try:
            return job[0], True, job[1](), time.time() - t
        except Exception as e:  # report every failure, not just the first
            return job[0], False, str(e), time.time() - t

    failed = 0
    with ThreadPoolExecutor(a.jobs) as pool:
        for name, ok, text, took in pool.map(attempt, jobs):
            print("%s  %-36s %s (%.1f s)" % ("PASS" if ok else "FAIL", name, text, took), flush=True)
            failed += not ok
    print("%d of %d passed in %.0f s" % (len(jobs) - failed, len(jobs), time.time() - start))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
