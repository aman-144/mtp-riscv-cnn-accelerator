// ============================================================
// cache_tb.v
// Testbench for cache, connected to a real memory_interface + dram_model
// (the full 3-level chain: Cache -> Memory Interface -> DRAM)
//
// This specifically re-creates the tag/index/conflict-miss example
// worked through earlier: two addresses that map to the SAME index
// but have DIFFERENT tags, proving eviction happens correctly, and
// that write-through means data survives correctly in DRAM even
// after being evicted from the cache.
//
// With INDEX_BITS=3: index = addr[2:0], tag = addr[7:3]
//   addr=4  (00000_100) -> index=4, tag=0
//   addr=36 (00100_100) -> index=4, tag=4   <- same index, different tag
// ============================================================

`timescale 1ns/1ps

module cache_tb;

    reg clk, rst;
    reg req, we;
    reg [7:0] addr;
    reg signed [7:0] data_in;
    wire signed [7:0] data_out;
    wire busy, done, hit_flag;

    wire mi_req, mi_we;
    wire [7:0] mi_addr;
    wire signed [7:0] mi_data_in, mi_data_out;
    wire mi_busy, mi_done;

    integer errors = 0;

    cache #(
        .ADDR_WIDTH(8), .DATA_WIDTH(8), .INDEX_BITS(3)
    ) c (
        .clk(clk), .rst(rst),
        .req(req), .we(we), .addr(addr), .data_in(data_in),
        .data_out(data_out), .busy(busy), .done(done), .hit_flag(hit_flag),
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

    wire dram_we;
    wire [7:0] dram_addr;
    wire signed [7:0] dram_data_in, dram_data_out;

    dram_model #(
        .ADDR_WIDTH(8), .DATA_WIDTH(8)
    ) dram (
        .clk(clk),
        .we(dram_we), .addr(dram_addr),
        .data_in(dram_data_in), .data_out(dram_data_out)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    integer cyc;

    task do_access(input [7:0] a, input we_val, input signed [7:0] din, output integer cycles_taken);
        integer c;
        begin
            @(posedge clk);
            #1;  // settle before driving new signals, avoids a same-edge race with the DUT's own always block
            addr = a; we = we_val; data_in = din; req = 1;
            @(posedge clk);
            #1;  // settle again before sampling/clearing, same reason
            req = 0;
            c = 1;
            while (!done) begin
                @(posedge clk);
                #1;
                c = c + 1;
            end
            cycles_taken = c;
        end
    endtask

    initial begin
        $display("---- Cache testbench starting ----");

        rst = 1; req = 0; we = 0; addr = 0; data_in = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;
        @(posedge clk);

        // Step 1: write 10 to addr=4 (tag=0, index=4). Write-through -> goes to DRAM too.
        do_access(4, 1, 10, cyc);
        $display("Write addr=4 val=10: %0d cycles, hit_flag=%0d", cyc, hit_flag);

        // Step 2: read addr=4 again -> should be a fast HIT (cache line now valid)
        do_access(4, 0, 0, cyc);
        if (hit_flag && data_out === 10 && cyc <= 2) begin
            $display("PASS: read addr=4 HIT, got=%0d in %0d cycles (fast)", data_out, cyc);
        end else begin
            $display("FAIL: read addr=4 expected HIT with 10, got hit=%0d data=%0d cycles=%0d", hit_flag, data_out, cyc);
            errors = errors + 1;
        end

        // Step 3: write 20 to addr=36 (tag=4, index=4) -- SAME index as addr=4, different tag.
        // This write-through updates DRAM at addr=36 AND evicts/overwrites cache line 4.
        do_access(36, 1, 20, cyc);
        $display("Write addr=36 val=20 (same index as addr=4, different tag): %0d cycles", cyc);

        // Step 4: read addr=4 again -> cache line 4 now holds tag for addr=36, so this
        // MUST be a miss (conflict eviction happened). Correct data (10) must still come
        // back correctly from DRAM, proving write-through kept DRAM correct even after eviction.
        do_access(4, 0, 0, cyc);
        if (!hit_flag && data_out === 10) begin
            $display("PASS: read addr=4 correctly MISSED (evicted) but still got correct data=%0d in %0d cycles", data_out, cyc);
        end else begin
            $display("FAIL: read addr=4 expected MISS with correct data=10, got hit=%0d data=%0d", hit_flag, data_out);
            errors = errors + 1;
        end

        // Step 5: read addr=36 -- NOTE: step 4's read of addr=4 just re-populated line 4
        // with tag=0 again, which EVICTS the tag=4 (addr=36) data that was there.
        // So this is correctly ANOTHER miss -- this is real cache thrashing, two
        // addresses with the same index repeatedly evicting each other.
        do_access(36, 0, 0, cyc);
        if (!hit_flag && data_out === 20) begin
            $display("PASS: read addr=36 correctly MISSED again (thrashing with addr=4), still got correct data=%0d", data_out);
        end else begin
            $display("FAIL: read addr=36 expected MISS (thrashing) with data=20, got hit=%0d data=%0d", hit_flag, data_out);
            errors = errors + 1;
        end

        // Step 6: prove a real HIT still works when there's no conflict --
        // read addr=36 a SECOND time in a row, nothing else touched line 4 in between.
        do_access(36, 0, 0, cyc);
        if (hit_flag && data_out === 20 && cyc <= 2) begin
            $display("PASS: immediate re-read of addr=36 is a HIT, got=%0d in %0d cycles (fast)", data_out, cyc);
        end else begin
            $display("FAIL: re-read addr=36 expected HIT with 20, got hit=%0d data=%0d cycles=%0d", hit_flag, data_out, cyc);
            errors = errors + 1;
        end

        if (errors == 0)
            $display("---- ALL TESTS PASSED ----");
        else
            $display("---- %0d TEST(S) FAILED ----", errors);

        $finish;
    end

endmodule
