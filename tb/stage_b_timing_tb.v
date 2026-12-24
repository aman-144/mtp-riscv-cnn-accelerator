// ============================================================
// stage_b_timing_tb.v
// Measures, in clock ticks, how long each core memory access takes in Stage B
// (from the tick the core's request is seen until the router's done pulse),
// and the tick when the program first parks at pc = 76.
// It does not change any design file: it only watches wires of stage_b_integration_tb.
// Run:  iverilog -g2012 -o t tb/stage_b_integration_tb.v tb/stage_b_timing_tb.v rtl/*.v  (see run_all.sh)
// ============================================================
`timescale 1ns/1ps
module stage_b_timing_tb;
    integer tick = 0, t_req = 0, a_addr = 0, a_we = 0, busy_acc = 0, parked = 0;
    always @(posedge stage_b_integration_tb.clk) begin
        if (!stage_b_integration_tb.rst) begin
            tick = tick + 1;
            if (stage_b_integration_tb.core_req && !busy_acc) begin
                busy_acc = 1; t_req = tick; a_addr = stage_b_integration_tb.core_addr; a_we = stage_b_integration_tb.core_we;
            end
            if (stage_b_integration_tb.core_done && busy_acc) begin
                $display("TIMING: addr=%0d %s  took %0d ticks (request seen at tick %0d, done at tick %0d)",
                         a_addr, a_we ? "write" : "read ", tick - t_req, t_req, tick);
                busy_acc = 0;
            end
            if (!parked && stage_b_integration_tb.core.pc == 76) begin
                parked = 1; $display("TIMING: program parked at pc=76 after %0d ticks", tick);
            end
        end
    end
endmodule
