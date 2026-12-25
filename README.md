# MTP: RISC-V Memory Subsystem for a CNN Accelerator

MTP is a Verilog simulation project for a small RV32I controller and memory subsystem that drives a convolution accelerator. The core executes test programs that read image values and weights, send operand pairs to a memory-mapped multiply unit, accumulate products, and store output values.

The accelerator MMU is represented by `rtl/mock_mmu.v`. It is a behavioral model and is distinct from the separate systolic-array MMU, which is not included or integrated here. This repository contains simulation models and testbenches only; it has no FPGA or physical-hardware results.

## Project objective

The project explores the control and memory path needed to run sliding-window convolution on a small RV32I core. Stage A integrates the core with cache and DRAM. Stage B adds address routing, a weight ROM, and the mock MMU. Stage C runs convolution loops for different image, window, stride, and channel parameters.

## Architecture

```text
rv32i_core_integrated
        |
  periph_router
   /     |       \
cache  nvm_rom  mock_mmu
  |
memory_interface
  |
dram_model
```

- **RV32I core** (`rtl/rv32i_core_integrated.v`) runs instructions from testbench-loaded internal instruction memory. It supports the project’s implemented subset: ADD, SUB, AND, OR, XOR, SLT, ADDI, LW, SW, BEQ, BNE, and JAL. Memory instructions stall until the external request completes.
- **Router** (`rtl/periph_router.v`) maps data addresses 0–99 to cache/DRAM, 100–109 to the weight ROM, and 110–112 to mock-MMU registers. Unmapped addresses and unsupported ROM writes are acknowledged with zero data.
- **Cache** (`rtl/cache.v`) is an eight-line direct-mapped, write-through cache. Read misses fetch from the memory interface; writes update the backing memory and cache line.
- **Memory interface** (`rtl/memory_interface.v`) models a request/busy/done handshake and fixed DRAM access delay.
- **DRAM model** (`rtl/dram_model.v`) is a synchronous 256 x 8-bit word-addressed memory model.
- **Weight ROM** (`rtl/nvm_rom.v`) is a synchronous 256 x 8-bit ROM model. The first four entries contain the example values 3, 5, -2, and 0; other entries initialize to zero.
- **Mock MMU** (`rtl/mock_mmu.v`) latches a signed 8-bit data operand at local address 0. A write to local address 1 latches the weight and starts one multiply. Local address 2 returns the signed product truncated to 8 bits. The core, not this mock, accumulates products.

See [ARCHITECTURE.md](ARCHITECTURE.md) for the address map, block details, and design boundaries.

## Repository layout

| Path | Purpose |
| --- | --- |
| `rtl/` | Verilog hardware models and core implementations |
| `tb/` | Unit, integration, timing, and convolution testbenches |
| `tools/assemble.py` | Stage B RV32I instruction encoder/program listing |
| `tools/assemble_conv.py` | Stage C assembler and encoder self-test |
| `c_model/` | Standalone convolution reference and interactive programs, validated `conv2d` API, and C validation test |
| `run_all.ps1` | Windows test runner with logs and build outputs under `build/` |
| `run_all.sh` | POSIX-shell HDL test runner |
| `CONTRIBUTING.md` | Contribution and verification expectations |

## Running the project

### Windows

Run from the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File .\run_all.ps1
```

The runner uses MSYS2 UCRT64 tools at `C:\msys64\ucrt64\bin` and Python from the current PATH. Build artifacts and logs are placed under `build/`. The C and Python checks are required by the runner. HDL compiler process failures are reported separately; when Icarus emits a runnable artifact, the runner attempts its simulation and records the compiler limitation.

### Linux or macOS

Install Icarus Verilog (`iverilog` and `vvp`) and run:

```sh
./run_all.sh
```

Python 3 is needed for assembler checks. A C11 compiler is needed for the C programs.

### Focused C checks

The shared API in `c_model/conv2d.h` takes explicit capacities for input, weight, and output buffers. It returns `0` on success and `-1` for invalid pointers, dimensions, stride, channels, overflowed size calculations, or insufficient buffer capacity.

```powershell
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

Each `run_all.ps1` execution writes logs under `build/logs/`. The POSIX `run_all.sh` runs HDL checks only.

## Known limitations

- Simulation-only project. There are no synthesis, FPGA, area, power, or clock-speed results.
- The systolic-array MMU and its separate clock are not present or integrated. `mock_mmu.v` only models sequential single-pair signed multiplication with 8-bit truncation.
- Testbenches load the instruction and data memories directly. There is no boot code, loader, host interface, or trained-network weight set.
- Memory models are small: 256 words x 8 bits, with fixed modeled delays. Stage C testbench cases use bounded data/output/weight regions and small signed values.
- The installed Windows Icarus compiler/backend exits abnormally in this environment. See **Test results**; do not interpret VVP PASS output as proof of a clean compile process.
- No license file was supplied with the project archive. A license should only be added after the project contributors confirm the intended terms.
