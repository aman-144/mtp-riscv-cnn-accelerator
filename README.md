# MTP: RISC-V Memory Subsystem for a CNN Accelerator

MTP is a Verilog simulation project for a small RV32I controller and memory subsystem that drives a convolution accelerator. The core executes test programs that read image values and weights, send operand pairs to a memory-mapped multiply unit, accumulate products, and store output values.

The accelerator MMU is represented by `rtl/mock_mmu.v`. It is a behavioral model and is distinct from the separate systolic-array MMU, which is not included or integrated here. This repository contains simulation models and testbenches only; it has no FPGA or physical-hardware results.

## Project objective

The project explores the control and memory path needed to run sliding-window convolution on a small RV32I core. Stage A integrates the core with cache and DRAM. Stage B adds address routing, a weight ROM, and the mock MMU. Stage C runs convolution loops for different image, window, stride, and channel parameters.

## Key features

- A multi-cycle RV32I core with a memory request stall path and an internal, testbench-loaded instruction memory.
- Memory-mapped routing between the cache/DRAM path, synchronous weight ROM, and mock MMU registers.
- An eight-line direct-mapped write-through cache and a fixed-latency memory interface.
- Stage C convolution programs with image height/width, filter height/width, stride, and channel count loaded from modeled DRAM.
- Standalone C reference programs and a capacity-aware `conv2d` API with invalid-input tests.
- Unit, integration, timing, router-boundary, and convolution testbenches.

## Architecture

![Implemented RTL architecture diagram](docs/images/architecture.svg)

### Hardware modules

| Block | RTL | Implemented responsibility |
| --- | --- | --- |
| Integrated core | `rtl/rv32i_core_integrated.v` | Executes ADD, SUB, AND, OR, XOR, SLT, ADDI, LW, SW, BEQ, BNE, and JAL. Holds PC during a data access until `done`. |
| Peripheral router | `rtl/periph_router.v` | Decodes the data address and routes requests to cache/DRAM, weight ROM, or mock MMU. Acknowledges unmapped addresses and ROM writes with zero data. |
| Cache | `rtl/cache.v` | Eight-line direct-mapped, write-through cache. A miss reads through the memory interface; writes are forwarded and update the line. |
| Memory interface | `rtl/memory_interface.v` | Request/busy/done state machine with the modeled fixed DRAM delay. |
| DRAM model | `rtl/dram_model.v` | Synchronous, word-addressed 256 x 8-bit behavioral memory. |
| Weight ROM | `rtl/nvm_rom.v` | Synchronous 256 x 8-bit model. Example weights are 3, 5, -2, and 0; unused entries initialize to zero. |
| Mock MMU | `rtl/mock_mmu.v` | Accepts one signed 8-bit D/W pair, waits the modeled compute interval, and returns the signed product truncated to 8 bits. It does not accumulate. |

### Execution flow

1. A testbench initializes the core’s instruction memory and modeled DRAM contents.
2. The RV32I program issues a load or store. The core presents the address, direction, and store data, then waits for the router’s completion pulse.
3. The router selects the destination by address. Cache-region requests pass to the cache; weight reads select the ROM; MMU-register accesses select the mock multiplier.
4. The core reads each product and accumulates it in software-visible registers. Stage C stores one convolution result per output window location in the modeled DRAM output region.

The separate systolic-array MMU is not present or connected in this repository. The `mock_mmu` block shown above is the only MMU implementation included here.

## Technologies

- Verilog RTL with Icarus Verilog and VVP used for simulation.
- RV32I instruction encoders written in Python 3.
- C11 reference and interactive convolution programs.
- PowerShell automation for Windows; Bash automation for POSIX systems.
- MSYS2 UCRT64 GCC for the verified Windows C builds.

See [ARCHITECTURE.md](ARCHITECTURE.md) for the address map, block details, and design boundaries.

## Repository layout

| Path | Purpose |
| --- | --- |
```text
.
├── c_model/                 C reference, interactive example, API and validation test
├── docs/images/             RTL architecture diagram (SVG)
├── rtl/                     Verilog core and hardware models
├── tb/                      Unit, integration, timing and convolution testbenches
├── tools/                   Stage B and Stage C Python assemblers
├── ARCHITECTURE.md          Detailed address map and design boundaries
├── run_all.ps1              Windows Python, HDL and C test runner
└── run_all.sh               POSIX HDL test runner
```

## Running the project

### Windows

Run from the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File .\run_all.ps1
```

The runner expects GCC, Icarus 13, and VVP under `C:\msys64\ucrt64\bin`; it can fall back to Icarus 12 and its matching VVP under `C:\iverilog\bin` when Icarus 13 emits no artifact. Python must be on `PATH`. Build outputs and logs go under the ignored `build/` directory. C and Python failures make the runner exit unsuccessfully. Icarus abnormal compiler exits are reported separately from simulation results.

### Linux or macOS

Install Icarus Verilog (`iverilog` and `vvp`), then run the HDL checks:

```sh
./run_all.sh
```

`run_all.sh` runs HDL checks only. It creates a unique temporary build directory under `$TMPDIR` (or `/tmp`) and removes only that directory on exit. Python 3 is needed to run the assembler self-test manually; a C11 compiler is needed for the C programs.

### Focused C checks

The shared API in `c_model/conv2d.h` takes explicit capacities for input, weight, and output buffers. It returns `0` on success and `-1` for invalid pointers, dimensions, stride, channels, overflowed size calculations, or insufficient buffer capacity.

```powershell
New-Item -ItemType Directory -Force build | Out-Null
C:\msys64\ucrt64\bin\gcc.exe -std=c11 -Wall -Wextra -Wpedantic c_model\conv_test.c -o build\conv_test.exe
build\conv_test.exe
C:\msys64\ucrt64\bin\gcc.exe -std=c11 -Wall -Wextra -Wpedantic c_model\conv2d_validation_test.c -o build\conv2d_validation_test.exe
build\conv2d_validation_test.exe
```

`conv_interactive.c` is a separate interactive example. `conv2d_validation_test.c` covers valid boundary dimensions, null pointers, invalid dimensions and stride, invalid channel count, and short buffers.

## Test results

The latest Windows runner execution reported these simulation results:

| Check | Testbench source | VVP result |
| --- | --- | --- |
| DRAM model | `tb/dram_model_tb.v` | PASS |
| Weight ROM | `tb/nvm_rom_tb.v` | PASS |
| Memory interface | `tb/memory_interface_tb.v` | PASS |
| Cache | `tb/cache_tb.v` | PASS (Icarus 12 fallback) |
| Standalone core | `tb/rv32i_core_tb.v` | PASS |
| Mock MMU | `tb/mock_mmu_tb.v` | PASS |
| Router and ROM | `tb/router_nvm_tb.v` | PASS |
| Full router integration | `tb/router_full_tb.v` | PASS |
| Stage A integration | `tb/stage_a_integration_tb.v` | PASS |
| Stage A synchronization trace | `tb/stage_a_sync_trace_tb.v` | PASS (Icarus 12 fallback) |
| Stage B integration | `tb/stage_b_integration_tb.v` | PASS |
| Stage C convolution | `tb/stage_c_conv_tb.v` | PASS; eight parameter cases |
| Stage B timing | `tb/stage_b_timing_tb.v` with `tb/stage_b_integration_tb.v` | PASS |

**Compiler limitation:** Every one of the 13 Icarus compile invocations in that run exited abnormally with Windows status `0xC0000005`. Icarus 13 produced artifacts for 11 checks. It produced none for the cache and Stage A synchronization checks, so the runner retried those with Icarus 12; its compiler also exited abnormally, but the fresh artifacts ran successfully. These are observed VVP results, not successful compiler exit checks. The runner keeps the statuses separate. HDL compiler verification is not required for the current project evaluation, per the project owner’s professor.

| Non-HDL check | Result |
| --- | --- |
| `tools/assemble_conv.py --selftest` | PASS; 11 known instruction encodings matched |
| `c_model/conv_test.c` build and run | PASS with MSYS2 UCRT64 GCC 16.2.0 |
| `c_model/conv_interactive.c` build and fixture-driven run | PASS with MSYS2 UCRT64 GCC 16.2.0 |
| `c_model/conv2d_validation_test.c` build and run | PASS with MSYS2 UCRT64 GCC 16.2.0 |

Each `run_all.ps1` execution writes logs under `build/logs/`. The POSIX `run_all.sh` runs HDL checks only and removes its own temporary build directory when it exits.

## Known limitations

- Simulation-only project. There are no synthesis, FPGA, area, power, or clock-speed results.
- The systolic-array MMU and its separate clock are not present or integrated. `mock_mmu.v` only models sequential single-pair signed multiplication with 8-bit truncation.
- Testbenches load the instruction and data memories directly. There is no boot code, loader, host interface, or trained-network weight set.
- Memory models are small: 256 words x 8 bits, with fixed modeled delays. Stage C testbench cases use bounded data/output/weight regions and small signed values.
- The installed Windows Icarus compiler/backend exits abnormally in this environment. See **Test results**; do not interpret VVP PASS output as proof of a clean compile process.
- No waveform or simulation screenshot is checked into the repository. `docs/images/architecture.svg` is the source-based architecture diagram.
- No license file was supplied with the project archive. A license should only be added after the project contributors confirm the intended terms.
