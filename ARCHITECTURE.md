# Architecture

## Scope

This repository contains a simulation of a small RV32I controller and memory subsystem for a convolution accelerator. It does not contain the production systolic-array MMU or FPGA implementation. `rtl/mock_mmu.v` is a behavioral stand-in that multiplies one signed 8-bit operand pair at a time.

## Runtime data path

```text
rv32i_core_integrated
        |
  periph_router
    /    |     \
 cache  nvm_rom  mock_mmu
   |
memory_interface
   |
dram_model
```

The core fetches instructions from an instruction memory initialized by each testbench. For data accesses, the router decodes the address and forwards the request to the matching target. The cache and memory interface use a request/busy/done handshake. The ROM has a synchronous read path handled by the router. The mock MMU uses memory-mapped registers and blocks the requesting core operation while a multiplication is in progress.

## Address map

| Address range | Target | Notes |
| --- | --- | --- |
| 0–99 | Cache and DRAM | Data memory region used by the test programs. |
| 100–109 | Weight ROM | Router converts this to a local ROM address. |
| 110 | Mock MMU data operand | Write the signed data operand. |
| 111 | Mock MMU weight operand and start | Write the weight operand to start one multiply. |
| 112 | Mock MMU result | Read the signed product. |
| 90–95 | DRAM parameters in Stage C | Testbench-provided image height, image width, window height, window width, stride, and channel count. |
| 70–89 | DRAM output region in Stage C | Output values, one signed 8-bit value per window position. |

## RTL blocks

| File | Responsibility |
| --- | --- |
| `rtl/rv32i_core_integrated.v` | Core used with the external router and memory system. It supports the subset of RV32I instructions listed in the README. |
| `rtl/rv32i_core.v` | Earlier standalone core with its own data memory, covered by a separate testbench. |
| `rtl/periph_router.v` | Address decoding and request routing among cache, ROM, and MMU. |
| `rtl/cache.v` | Eight-entry direct-mapped, write-through cache. |
| `rtl/memory_interface.v` | DRAM request handshake and fixed wait latency. |
| `rtl/dram_model.v` | Small synchronous 256 x 8-bit DRAM model. |
| `rtl/nvm_rom.v` | 256 x 8-bit ROM model for weights. |
| `rtl/mock_mmu.v` | Behavioral signed multiplier with a modeled compute delay. |

## Test organization

The testbenches in `tb/` exercise individual blocks, integration stages, and Stage C convolution cases. `run_all.sh` is the POSIX-shell HDL runner. `run_all.ps1` is the Windows runner: it runs the Python self-test, compiles and simulates HDL benches, and compiles/runs the C model and validation test. It stores output and logs under `build/`. In the Windows environment used for this project, Icarus may exit abnormally after producing an artifact; the runner reports that condition separately and still attempts simulation when a fresh artifact exists. If Icarus 13 produces no artifact, the runner retries that bench with the existing Icarus 12 installation and uses its matching VVP runtime. Use `-RequireHdlCompilerExit` to make compiler exit status required.

`tools/assemble.py` emits the Stage B program, while `tools/assemble_conv.py` emits the Stage C program and includes an encoder self-test. The C programs in `c_model/` are independent software references and are not built into the RTL simulation flow.

## Known design boundaries

- Simulation only; there are no synthesis, FPGA, area, power, or clock-speed results.
- The real systolic-array MMU and its separate clock are not integrated. Clock-domain crossing is outside this repository's current implementation.
- Testbenches initialize memories directly; there is no boot flow, loader, or host interface.
- The model uses small memories and fixed delays. Stage C's testbench limits and signed 8-bit output behavior are described in the README.
