"""Compiles and runs the VHDL with GHDL or NVC."""

import os
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RTL = ["dsp_pkg", "delay_line", "complex_mult", "fft_stage", "window", "reorder", "magnitude", "spectrum_core",
       "hex7seg", "test_tones", "ltc2308", "display", "de10_top"]


def pick(name=None):
    name = name or os.environ.get("SIM") or ("ghdl" if shutil.which("ghdl") else "nvc")
    if name not in ("ghdl", "nvc") or not shutil.which(name):
        raise SystemExit("%s was not found. Install GHDL (or NVC), or set SIM. See the README." % name)
    return name


def run(cmd, cwd):
    p = subprocess.run([str(c) for c in cmd], cwd=str(cwd), capture_output=True, text=True, errors="replace")
    if p.returncode:
        raise RuntimeError("%s\n%s%s" % (" ".join(map(str, cmd)), p.stdout, p.stderr))
    return p.stdout + p.stderr


def build(sim, folder):
    folder.mkdir(parents=True, exist_ok=True)
    files = [ROOT / "rtl" / (f + ".vhd") for f in RTL] + sorted((ROOT / "tb").glob("*.vhd"))
    if sim == "ghdl":
        run(["ghdl", "-a", "--std=08", "-Wall", "-Wno-hide"] + files, folder)
    else:
        run(["nvc", "--std=2008", "-a"] + files, folder)


def simulate(sim, folder, top, work, generics=None):
    """Runs one testbench. work is where its files go."""
    work.mkdir(parents=True, exist_ok=True)
    g = ["-g%s=%s" % (k, v) for k, v in (generics or {}).items()]
    if sim == "ghdl":
        return run(["ghdl", "--elab-run", "--std=08", "--workdir=%s" % folder, "-o", work / top, top] + g
                   + ["--ieee-asserts=disable-at-0"], work)
    return run(["nvc", "--std=2008", "--work=work:%s" % (folder / "work"), "-H", "512m", "-e", "--no-save", "-j"] + g
               + [top, "-r", "--ieee-warnings=off"], work)
