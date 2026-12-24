# Contributing

## Before submitting a change

1. Keep changes focused and preserve the existing simulated behavior unless the change explicitly
   updates the design contract.
2. For RTL changes, run the relevant testbench and the complete suite with `./run_all.sh` on a
   POSIX system or `powershell -ExecutionPolicy Bypass -File .\run_all.ps1` on Windows. Report HDL
   compiler exit status separately from VVP simulation output. This project’s current Windows
   Icarus installations have shown abnormal compiler exits even when generated artifacts ran.
3. For assembler changes, run `python3 tools/assemble_conv.py --selftest` and any affected
   integration testbench.
4. For C model changes, compile with a C11 compiler and enable warnings, for example
   `cc -std=c11 -Wall -Wextra`.
5. Describe what was changed and include actual test output or a clear note when a check could not
   run in the available environment.

## Design boundaries

Keep the mock MMU behavior clearly distinguished from the real systolic-array design. Do not
describe simulation output as FPGA or hardware measurements. Update `README.md` and
`ARCHITECTURE.md` when changing the address map, supported core instructions, handshake behavior,
or known limits.
