# FFT Spectrum Analyzer in VHDL

I designed a spectrum analyzer for the Terasic DE10-Standard board (Cyclone V FPGA). It takes a stream of samples, runs a 256-point FFT on every 256 of them without pausing, and draws the result on a VGA screen.

The VHDL output matches a Python integer model on every bit, and stays within 2 steps of numpy's FFT on an 18-bit output.

**Not done yet:** I have not compiled this in Quartus or run it on the board. Everything below comes from simulation and from free synthesis tools.

![Simulated VGA screen with two tones and noise](results/vga_screen.png)

*One VGA frame from the simulation of the whole board design: a strong tone, a second tone 36 dB weaker, and noise. Grid lines are 10 dB apart.*

## Results

![VHDL and Python spectra](results/vhdl_vs_python.png)

The VHDL dots stop at about -84 dB, which is one step of the output. Bins that round to zero are not drawn.

| Test | Result |
|---|---|
| VHDL against the integer model | every bin identical, for 8 to 1024 points |
| Largest error against numpy | 1.97 steps |
| Largest error allowed | at 256 points, 16.8 steps for full-scale real inputs and 19.0 for complex |
| Simulators | all 13 checks pass in GHDL 5.0.1 and NVC |

The limit is worked out from the rounding in each stage, not picked to make the test pass. See [docs/error-bound.md](docs/error-bound.md).

![Largest error for each test signal](results/error_vs_limit.png)

## Run the tests

You need Python 3, numpy, and either [GHDL](https://github.com/ghdl/ghdl) or [NVC](https://github.com/nickg/nvc).

```bash
pip install -r requirements.txt
make test
```

That compiles the VHDL and runs every check. It took 6 seconds with NVC on my MacBook, and about a minute with GHDL in a Linux virtual machine. Use `make test SIM=nvc` to choose the simulator.

On a Mac, `brew install nvc` is the easy choice. Homebrew's GHDL is currently marked as disabled, so I ran GHDL inside Debian, where it is `apt install ghdl make python3-numpy`.

| Command | What it does |
|---|---|
| `make test` | runs every check |
| `make plots` | redraws the pictures in `results/` |
| `make estimate` | estimates FPGA resources (needs GHDL and Yosys) |

## How it works

![Block diagram](docs/block-diagram.png)

1. **Window.** Each sample is multiplied by a Hann window, so a tone between two bins does not smear over the whole spectrum. Rectangular and Blackman are also available.
2. **FFT.** Eight radix-2 stages in a row. Each stage stores half a block, then adds and subtracts it with the other half as it arrives. One sample goes in and one comes out per clock.
3. **Reorder.** This kind of FFT gives its bins in bit-reversed order. A two-frame RAM puts them back.
4. **Magnitude.** `re² + im²`, and its square root worked out one bit per clock.

**No overflow.** Every stage divides by 2, so no value can grow past the size of the input. The cost is that very small signals lose bits, and two extra bits inside the core make up for some of that.

**Rounding.** When a divide by 2 lands exactly halfway, it goes to the even number. Always rounding up would add a small offset at every stage.

**Pauses.** `in_valid` can go low at any time and everything waits. The tests pause at random and check that nothing changes.

### Settings of `spectrum_core`

| Generic | Default | Meaning |
|---|---|---|
| `N` | 256 | FFT length, a power of two from 8 up |
| `IN_W` | 16 | input bits |
| `KIND` | `HANN` | `RECTANGULAR`, `HANN` or `BLACKMAN` |

## Resource estimate

From GHDL and Yosys, not Quartus. Expect Quartus to differ.

| | Logic (LUTs) | Registers | Memory blocks (M10K) | 18x18 multipliers | DSP blocks |
|---|---|---|---|---|---|
| Core, 64 points | 3,372 | 3,961 | 6 | 24 | 12 |
| **Core, 256 points** | **4,279** | **4,711** | **13** | **32** | **16** |
| Core, 1024 points | 5,264 | 5,477 | 27 | 40 | 20 |
| Whole board design | 4,293 | 4,545 | 18 | 33 | 17 |
| Available on the chip | 83,018 | 166,036 | 557 | 224 | 112 |

DSP blocks are the multiplier count divided by two and rounded up, because each block holds two. The whole board design only uses real inputs, so some of the core is removed.

## On the board

The project is in `quartus/`. Open `quartus/spectrum.qpf` in Quartus and compile. Pins are listed in [docs/pins.md](docs/pins.md), and come from the Terasic manual.

| Control | Use |
|---|---|
| SW[3:0] | moves the strong tone |
| SW[7:4] | moves the weak tone, 0 turns it off |
| SW[8] | adds noise |
| SW[9] | uses the board's ADC, channel 0 |
| KEY[0], KEY[1] | reset, hold the picture |
| HEX2 to HEX0 | bin of the strongest tone |
| HEX5 to HEX3 | its frequency in steps of 0.1 kHz |
| LEDR | its level, 5 dB per LED |

The board samples at 97.66 kHz, so it covers 0 to 48.8 kHz and each bin is 381 Hz wide.

First things to check on hardware: that Quartus infers block RAM and meets timing at 50 MHz, then the test tones, then the ADC with a signal generator.

## Files

| Folder | Contents |
|---|---|
| `rtl/` | the design |
| `tb/` | testbenches for the core, the display and the whole board |
| `python/` | reference models, test signals, test runner and plots |
| `quartus/` | project, pins and timing |
| `docs/` | block diagram, error limit and pin notes |
