"""Draws the pictures in results/. Every VHDL point comes from a fresh simulation."""

import argparse

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

import model
import run_tests
import sim

BLUE, ORANGE, INK, SOFT = "#257de0", "#f47230", "#191919", "#666666"
OUT = sim.ROOT / "results"
N, HANN = 256, 1

plt.rcParams.update({
    "font.size": 10, "axes.spines.top": False, "axes.spines.right": False, "axes.edgecolor": "#c8c8c8",
    "axes.labelcolor": SOFT, "xtick.color": SOFT, "ytick.color": SOFT, "axes.titlecolor": INK,
    "axes.titlelocation": "left", "axes.titlesize": 11, "axes.grid": True, "grid.color": "#ececec", "axes.axisbelow": True})


def db(v):
    """0 dB is a full-scale real tone through the Hann window."""
    return 20 * np.log10(np.maximum(np.abs(v), 1e-3) / 16384)


def spectra(names, out, ref):
    show = [("tone between bins", "Tone between two bins"), ("two tones, 60 dB apart", "Two tones, one 60 dB weaker"),
            ("noise", "White noise")]
    fig, axes = plt.subplots(3, 1, figsize=(9, 8.4), sharex=True)
    bins = np.arange(N // 2)
    for ax, (key, title) in zip(axes, show):
        i = names.index(key)
        ax.plot(bins, db(ref[i, : N // 2]), color=BLUE, lw=2, label="Python (numpy.fft)")
        ax.plot(bins, db(out[i, : N // 2]), "o", color=ORANGE, ms=4, mec="white", mew=0.5, label="VHDL")
        ax.set_ylim(-105, 8)
        ax.set_title(title)
        ax.set_ylabel("dB")
    axes[0].legend(frameon=False, loc="upper right", ncols=2)
    axes[2].set_xlabel("FFT bin")
    fig.tight_layout()
    fig.savefig(OUT / "vhdl_vs_python.png", dpi=150)


def errors(names, x, out, ref):
    worst = np.abs(out - ref).max(axis=1)[: len(names)]
    limit = [model.error_bound(N, np.abs(f).max()) for f in x[: len(names)]]
    fig, ax = plt.subplots(figsize=(9, 5.2))
    y = np.arange(len(names))
    ax.barh(y, worst, height=0.55, color=BLUE, label="largest error seen")
    ax.plot(limit, y, "|", color=ORANGE, ms=15, mew=2.5, label="limit")
    for a, v in zip(y, worst):
        ax.text(v + 0.2, a, "%.2f" % v, va="center", color=INK, fontsize=9)
    ax.set_yticks(y, names)
    ax.invert_yaxis()
    ax.grid(axis="y", visible=False)
    ax.set_xlabel("steps of the 18-bit output")
    ax.set_title("Largest error against numpy, 256 points, Hann window")
    ax.legend(frameon=False, loc="upper center", bbox_to_anchor=(0.5, -0.12), ncols=2)
    fig.tight_layout()
    fig.savefig(OUT / "error_vs_limit.png", dpi=150)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--sim", help="ghdl or nvc")
    which = sim.pick(p.parse_args().sim)
    build = sim.ROOT / "build" / which / "lib"
    sim.build(which, build)
    names, x, out, _, _ = run_tests.run_core(which, build, N, HANN)
    ref = model.reference(x, N, HANN)
    spectra(names, out, ref)
    errors(names, x, out, ref)
    run_tests.check_board(which, build, 0b01_1100_0101, 24, "tones", 98)
    plt.imsave(OUT / "vga_screen.png", run_tests.picture(sim.ROOT / "build" / which / "board_tones" / "screen.ppm") / 255)
    print("pictures are in", OUT)


if __name__ == "__main__":
    main()
