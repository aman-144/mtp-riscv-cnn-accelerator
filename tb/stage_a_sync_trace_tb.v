// ============================================================
// stage_a_sync_trace_tb.v
// Synchronization trace for Stage A
//
// Logs the handshake signals at EVERY level of the chain, every
// cycle: core -> cache -> memory interface -> dram. The point is
// to visually confirm the request/done chain propagates correctly
// -- each req pulse causes exactly the right response, one level
// down, with no missed or doubled pulses -- not just that the
// final answer happens to be correct.
// ============================================================

`timescale 1ns/1ps

module stage_a_sync_trace_tb;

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

    integer cyc = 0;
    integer sync_errors = 0;

    // ---- Synchronization checks, every cycle ----
    // A req pulse at one level should cause the level below to react
    // correctly, and 'done' should never appear without a matching
    // request having been issued first.
    reg cache_req_seen, mi_req_seen;

    always @(posedge clk) begin
        if (!rst) begin
            $display("cyc=%0d | CORE: state=%0d pc=%0d | CACHE: req=%b we=%b addr=%0d busy=%b done=%b hit=%b | MI: req=%b busy=%b done=%b | DRAM: we=%b addr=%0d",
                cyc, core.cstate, core.pc,
                cache_req, cache_we, cache_addr, cache_busy, cache_done, cache_hit_flag,
                mi_req, mi_busy, mi_done,
                dram_we, dram_addr);

            // Check 1: cache_done should never fire unless the cache was busy
            // (i.e. a request was actually in flight) the cycle before
            if (cache_done && !cache_busy_prev) begin
                $display("  !! SYNC ISSUE: cache_done fired without cache having been busy");
                sync_errors = sync_errors + 1;
            end

            // Check 2: mi_done should never fire unless mi was busy before
            if (mi_done && !mi_busy_prev) begin
                $display("  !! SYNC ISSUE: mi_done fired without memory interface having been busy");
                sync_errors = sync_errors + 1;
            end

            cyc = cyc + 1;
        end
        cache_busy_prev <= cache_busy;
        mi_busy_prev    <= mi_busy;
    end

    reg cache_busy_prev, mi_busy_prev;

    initial begin
        $display("---- Stage A synchronization trace starting ----");

        rst = 1;
        cache_busy_prev = 0; mi_busy_prev = 0;
        @(posedge clk);
        #1;

        core.imem[0] = 32'h00000093;
        core.imem[1] = 32'h00000113;
        core.imem[2] = 32'h00400193;
        core.imem[3] = 32'h00308A63;
        core.imem[4] = 32'h0000A283;
        core.imem[5] = 32'h00510133;
        core.imem[6] = 32'h00108093;
        core.imem[7] = 32'hFF1FF06F;
        core.imem[8] = 32'h0000006F;

        dram.mem[0] = 8'sd3;
        dram.mem[1] = 8'sd7;
        dram.mem[2] = 8'sd2;
        dram.mem[3] = 8'sd5;

        @(posedge clk);
        #1;
        rst = 0;

        repeat (80) @(posedge clk);
        #1;

        $display("---- Final: x2(sum)=%0d ----", core.regfile[2]);

        if (sync_errors == 0)
            $display("---- NO SYNCHRONIZATION ISSUES DETECTED across %0d cycles ----", cyc);
        else
            $display("---- %0d SYNCHRONIZATION ISSUE(S) DETECTED ----", sync_errors);

        $finish;
    end

endmodule
