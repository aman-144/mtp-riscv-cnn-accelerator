#!/bin/sh
# Runs the HDL testbench suite with Icarus Verilog. Requires iverilog and vvp on PATH.
cd "$(dirname "$0")" || exit 1
R=rtl; T=tb; fail=0
OUT=$(mktemp -d "${TMPDIR:-/tmp}/mtp-riscv-cnn-accelerator.XXXXXX") || {
  echo '[FAIL] could not create temporary build directory' >&2
  exit 1
}
cleanup() {
  if [ -n "$OUT" ] && [ -d "$OUT" ]; then rm -rf "$OUT"; fi
}
trap cleanup 0
trap 'exit 1' HUP INT TERM
run() {  # name, testbench, design files...
  name=$1; tb=$2; shift 2
  files=""; for f in "$@"; do files="$files $R/$f.v"; done
  if ! iverilog -g2012 -o "$OUT/$name" $T/$tb.v $files 2>"$OUT/err"; then
    echo "[FAIL] $name (compile error)"; head -3 "$OUT/err"; fail=1; return; fi
  vvp "$OUT/$name" > "$OUT/$name.log" 2>&1
  if grep -q "ALL TESTS PASSED\|NO SYNCHRONIZATION ISSUES" "$OUT/$name.log" && ! grep -q "FAIL" "$OUT/$name.log"; then
    echo "[PASS] $name"; else echo "[FAIL] $name"; grep -E "FAIL" "$OUT/$name.log" | head -3; fail=1; fi
}
run dram_model       dram_model_tb          dram_model
run nvm_rom          nvm_rom_tb             nvm_rom
run memory_interface memory_interface_tb    memory_interface dram_model
run cache            cache_tb               cache memory_interface dram_model
run rv32i_core       rv32i_core_tb          rv32i_core
run mock_mmu         mock_mmu_tb            mock_mmu
run router_nvm       router_nvm_tb          periph_router nvm_rom
run router_full      router_full_tb         periph_router cache memory_interface dram_model nvm_rom mock_mmu
run stage_a          stage_a_integration_tb rv32i_core_integrated cache memory_interface dram_model
run stage_a_sync     stage_a_sync_trace_tb  rv32i_core_integrated cache memory_interface dram_model
run stage_b          stage_b_integration_tb rv32i_core_integrated periph_router cache memory_interface dram_model nvm_rom mock_mmu
run stage_c          stage_c_conv_tb        rv32i_core_integrated periph_router cache memory_interface dram_model nvm_rom mock_mmu
# timing measurement (watches Stage B wires, changes no design file)
files=""; for f in rv32i_core_integrated periph_router cache memory_interface dram_model nvm_rom mock_mmu; do files="$files $R/$f.v"; done
if iverilog -g2012 -s stage_b_integration_tb -s stage_b_timing_tb -o "$OUT/timing" $T/stage_b_integration_tb.v $T/stage_b_timing_tb.v $files 2>"$OUT/err"; then
  vvp "$OUT/timing" > "$OUT/timing.log" 2>&1; echo "[PASS] stage_b_timing (measurement ran)"; else echo "[FAIL] stage_b_timing"; fail=1; fi
echo; echo "Stage C (window/stride/channels):"; grep -E "^PASS: " "$OUT/stage_c.log" | cut -c1-150
echo; echo "Stage A result:"; grep "Final" "$OUT/stage_a.log"
echo "Stage B result:"; grep "Final" "$OUT/stage_b.log"
echo "Timing (ticks per core access, Stage B):"; grep "TIMING" "$OUT/timing.log" | head -5; grep "parked" "$OUT/timing.log"
[ $fail -eq 0 ] && echo "ALL TEST GROUPS PASSED" || echo "SOME TESTS FAILED"
exit $fail
