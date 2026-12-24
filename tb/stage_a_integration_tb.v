// ============================================================
// stage_a_integration_tb.v
// Full own-side integration test:
//   RISC-V Core -> Cache -> Memory Interface -> DRAM
//
// Same program as the standalone core test (sum 4 values), but
// this time dmem[0..3] isn't an internal array the core can see
// instantly -- the values are preloaded directly into the DRAM
// model (simulating data that arrived there some other way), and
// the core has to genuinely fetch them through the real cache and
// memory interface chain, with real hit/miss timing.
// ============================================================

`timescale 1ns/1ps

module stage_a_integration_tb;

    reg clk, rst;

    wire cache_req, cache_we;
    wire [7:0] cache_addr;
    wire signed [7:0] cache_data_in, cache_data_out;
    wire cache_busy, cache_done, cache_hit_flag;

    wire mi_req, mi_we;
    wire [7:0] mi_addr;
    wire signed [7:0] mi_data_in, mi_data_out;
    wire mi_busy, mi_done;

    wire dram_we;
    wire [7:0] dram_addr;
    wire signed [7:0] dram_data_in, dram_data_out;

    rv32i_core_integrated core (
        .clk(clk), .rst(rst),
        .cache_req(cache_req), .cache_we(cache_we), .cache_addr(cache_addr),
        .cache_data_in(cache_data_in), .cache_data_out(cache_data_out), .cache_done(cache_done)
    );

    cache #(
        .ADDR_WIDTH(8), .DATA_WIDTH(8), .INDEX_BITS(3)
    ) c (
        .clk(clk), .rst(rst),
        .req(cache_req), .we(cache_we), .addr(cache_addr), .data_in(cache_data_in),
        .data_out(cache_data_out), .busy(cache_busy), .done(cache_done), .hit_flag(cache_hit_flag),
        .mi_req(mi_req), .mi_we(mi_we), .mi_addr(mi_addr), .mi_data_in(mi_data_in),
        .mi_data_out(mi_data_out), .mi_done(mi_done)
    );

    memory_interface #(
        .ADDR_WIDTH(8), .DATA_WIDTH(8), .LATENCY_CYCLES(3)
    ) mi (
        .clk(clk), .rst(rst),
        .req(mi_req), .we(mi_we), .addr(mi_addr), .data_in(mi_data_in),
        .data_out(mi_data_out), .busy(mi_busy), .done(mi_done),
        .dram_we(dram_we), .dram_addr(dram_addr),
        .dram_data_in(dram_data_in), .dram_data_out(dram_data_out)
    );

    dram_model #(
        .ADDR_WIDTH(8), .DATA_WIDTH(8)
    ) dram (
        .clk(clk),
        .we(dram_we), .addr(dram_addr),
        .data_in(dram_data_in), .data_out(dram_data_out)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    integer errors = 0;

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, stage_a_integration_tb);

        $display("---- Stage A full integration testbench starting ----");

        rst = 1;
        @(posedge clk);
        #1;

        // Same hand-assembled program as the standalone core test
        core.imem[0] = 32'h00000093;  // ADDI x1, x0, 0
        core.imem[1] = 32'h00000113;  // ADDI x2, x0, 0
        core.imem[2] = 32'h00400193;  // ADDI x3, x0, 4
        core.imem[3] = 32'h00308A63;  // BEQ  x1, x3, +20
        core.imem[4] = 32'h0000A283;  // LW   x5, 0(x1)
        core.imem[5] = 32'h00510133;  // ADD  x2, x2, x5
        core.imem[6] = 32'h00108093;  // ADDI x1, x1, 1
        core.imem[7] = 32'hFF1FF06F;  // JAL  x0, -16
        core.imem[8] = 32'h0000006F;  // JAL x0, 0 (EXIT, self-park)

        // This time, preload the REAL DRAM model directly (simulating data
        // that arrived there independently -- the core will have to fetch
        // it through cache + memory interface for real, not read it instantly)
        dram.mem[0] = 8'sd3;
        dram.mem[1] = 8'sd7;
        dram.mem[2] = 8'sd2;
        dram.mem[3] = 8'sd5;

        @(posedge clk);
        #1;
        rst = 0;

        // This will take noticeably longer than the standalone version,
        // since every LW is now a real cache miss (first access) going
        // all the way through the Memory Interface to DRAM (~9 cycles each)
        repeat (80) @(posedge clk);
        #1;

        $display("Final: x1(i)=%0d  x2(sum)=%0d  x3(limit)=%0d  pc=%0d",
                   core.regfile[1], core.regfile[2], core.regfile[3], core.pc);

        if (core.regfile[2] === 32'd17) begin
            $display("PASS: full chain (core->cache->memory interface->DRAM) correctly summed to 17");
        end else begin
            $display("FAIL: expected sum=17, got sum=%0d", core.regfile[2]);
            errors = errors + 1;
        end

        if (core.regfile[1] === 32'd4) begin
            $display("PASS: loop counter correctly ended at i=4");
        end else begin
            $display("FAIL: expected final i=4, got i=%0d", core.regfile[1]);
            errors = errors + 1;
        end

        if (errors == 0)
            $display("---- ALL TESTS PASSED (Stage A integration verified) ----");
        else
            $display("---- %0d TEST(S) FAILED ----", errors);

        $finish;
    end

endmodule
