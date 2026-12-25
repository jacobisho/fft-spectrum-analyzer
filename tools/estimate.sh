#!/bin/sh
# Estimates FPGA resources with free tools: GHDL turns the VHDL into Verilog, Yosys maps it to Cyclone V parts.
# Quartus gives the real numbers. Usage: tools/estimate.sh [N]
set -e
cd "$(dirname "$0")/.."
N=${1:-256}
OUT=build/estimate_$N
mkdir -p "$OUT"
cd "$OUT"
FILES=""
for f in dsp_pkg delay_line complex_mult fft_stage window reorder magnitude spectrum_core hex7seg test_tones ltc2308 display de10_top; do
  FILES="$FILES ../../rtl/$f.vhd"
done
ghdl -a --std=08 $FILES
one() {
  ghdl --synth --std=08 $2 --out=verilog "$1" > "$1.v" 2> "$1.ghdl.log"
  yosys -q -p "read_verilog $1.v; synth_intel_alm -family cyclonev -top $1; tee -q -o $1.txt stat" > "$1.yosys.log" 2>&1
}
one spectrum_core "-gN=$N" &
CORE=$!
if [ "$N" = 256 ]; then one de10_top "" ; fi
wait $CORE
for t in spectrum_core de10_top; do
  [ -f "$t.txt" ] || continue
  echo "== $t, $N points"
  awk '/MISTRAL_/ {for (i = 1; i <= NF; i++) if ($i ~ /^MISTRAL_/) name = $i; n = ($1 ~ /^[0-9]+$/) ? $1 : $2; c[name] = n}
       END {for (k in c) print k, c[k]}' "$t.txt" | sort
done
