// Full periph_router test: all three peripherals wired in (cache chain,
// nvm_rom, mock_mmu), checking address-range routing is correct for each.
`timescale 1ns/1ps

module router_full_tb;
    reg clk, rst;
    reg req, we;
    reg [7:0] addr;
    reg signed [7:0] data_in;
    wire signed [7:0] data_out;
    wire busy, done;

    wire c_req, c_we;
    wire [7:0] c_addr;
    wire signed [7:0] c_data_in, c_data_out;
    wire c_busy, c_done, c_hit_flag;

    wire mi_req, mi_we;
    wire [7:0] mi_addr;
    wire signed [7:0] mi_data_in, mi_data_out;
    wire mi_busy, mi_done;

    wire dram_we;
    wire [7:0] dram_addr;
    wire signed [7:0] dram_data_in, dram_data_out;

    wire [7:0] nvm_addr;
    wire signed [7:0] nvm_data_out;

    wire m_req, m_we;
    wire [1:0] m_addr;
    wire signed [7:0] m_data_in, m_data_out;
    wire m_done;

    integer errors = 0;
    integer cyc;

    periph_router router (
        .clk(clk), .rst(rst),
        .req(req), .we(we), .addr(addr), .data_in(data_in),
        .data_out(data_out), .busy(busy), .done(done),
        .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_data_in(c_data_in),
        .c_data_out(c_data_out), .c_done(c_done),
        .nvm_addr(nvm_addr), .nvm_data_out(nvm_data_out),
        .m_req(m_req), .m_we(m_we), .m_addr(m_addr), .m_data_in(m_data_in),
        .m_data_out(m_data_out), .m_done(m_done)
    );

    cache #(.ADDR_WIDTH(8), .DATA_WIDTH(8), .INDEX_BITS(3)) c (
        .clk(clk), .rst(rst),
        .req(c_req), .we(c_we), .addr(c_addr), .data_in(c_data_in),
        .data_out(c_data_out), .busy(c_busy), .done(c_done), .hit_flag(c_hit_flag),
        .mi_req(mi_req), .mi_we(mi_we), .mi_addr(mi_addr), .mi_data_in(mi_data_in),
        .mi_data_out(mi_data_out), .mi_done(mi_done)
    );

    memory_interface #(.ADDR_WIDTH(8), .DATA_WIDTH(8), .LATENCY_CYCLES(3)) mi (
        .clk(clk), .rst(rst),
        .req(mi_req), .we(mi_we), .addr(mi_addr), .data_in(mi_data_in),
        .data_out(mi_data_out), .busy(mi_busy), .done(mi_done),
        .dram_we(dram_we), .dram_addr(dram_addr),
        .dram_data_in(dram_data_in), .dram_data_out(dram_data_out)
    );

    dram_model #(.ADDR_WIDTH(8), .DATA_WIDTH(8)) dram (
        .clk(clk),
        .we(dram_we), .addr(dram_addr),
        .data_in(dram_data_in), .data_out(dram_data_out)
    );

    nvm_rom #(.ADDR_WIDTH(8), .DATA_WIDTH(8)) rom (
        .clk(clk), .addr(nvm_addr), .data_out(nvm_data_out)
    );

    mock_mmu #(.DATA_WIDTH(8), .COMPUTE_LATENCY(2)) mmu (
        .clk(clk), .rst(rst),
        .req(m_req), .we(m_we), .addr(m_addr), .data_in(m_data_in),
        .data_out(m_data_out), .busy(), .done(m_done)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    task do_access(input [7:0] a, input we_val, input signed [7:0] din, output integer cycles_taken);
        integer cc;
        begin
            @(posedge clk);
            #1;
            addr = a; we = we_val; data_in = din; req = 1;
            @(posedge clk);
            #1;
            req = 0;
            cc = 1;
            while (!done) begin
                @(posedge clk);
                #1;
                cc = cc + 1;
            end
            cycles_taken = cc;
        end
    endtask

    initial begin
        $display("---- periph_router full (cache+NVM+MMU) address-routing test ----");
        rst = 1; req = 0; we = 0; addr = 0; data_in = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;
        @(posedge clk);

        // 1. Cache/DRAM region: write addr=4 then read it back (should hit)
        do_access(8'd4, 1, 42, cyc);
        $display("cache region write addr=4 val=42: %0d cycles", cyc);
        do_access(8'd4, 0, 0, cyc);
        $display("cache region read addr=4: got=%0d expected=42 (%0d cycles)", data_out, cyc);
        if (data_out === 8'sd42) $display("PASS"); else begin errors=errors+1; $display("FAIL"); end

        // 2. NVM region: read addr=100 (local 0) expect 3, addr=103 (local 3) expect 0
        do_access(8'd100, 0, 0, cyc);
        $display("NVM region read addr=100: got=%0d expected=3 (%0d cycles)", data_out, cyc);
        if (data_out === 8'sd3) $display("PASS"); else begin errors=errors+1; $display("FAIL"); end

        do_access(8'd103, 0, 0, cyc);
        $display("NVM region read addr=103: got=%0d expected=0 (%0d cycles)", data_out, cyc);
        if (data_out === 8'sd0) $display("PASS"); else begin errors=errors+1; $display("FAIL"); end

        // 3. MMU region: write D(110)=7, write W(111)=6 (compute), read RESULT(112)
        do_access(8'd110, 1, 7, cyc);
        $display("MMU write D(110)=7: %0d cycles", cyc);
        do_access(8'd111, 1, 6, cyc);
        $display("MMU write W(111)=6 (compute): %0d cycles", cyc);
        do_access(8'd112, 0, 0, cyc);
        $display("MMU read RESULT(112): got=%0d expected=42 (%0d cycles)", data_out, cyc);
        if (data_out === 8'sd42) $display("PASS"); else begin errors=errors+1; $display("FAIL"); end

        // 4. Interleave: cache region access again, make sure router didn't get stuck
        do_access(8'd4, 0, 0, cyc);
        $display("cache region re-read addr=4: got=%0d expected=42 (%0d cycles)", data_out, cyc);
        if (data_out === 8'sd42) $display("PASS"); else begin errors=errors+1; $display("FAIL"); end

        // Address range endpoints: cache 0 and 99, NVM 100 and 109, MMU 110 and 112.
        do_access(8'd0, 1, 11, cyc);
        do_access(8'd0, 0, 0, cyc);
        if (data_out === 8'sd11) $display("PASS: cache lower boundary 0"); else begin errors=errors+1; $display("FAIL: cache lower boundary"); end
        do_access(8'd99, 1, 12, cyc);
        do_access(8'd99, 0, 0, cyc);
        if (data_out === 8'sd12) $display("PASS: cache upper boundary 99"); else begin errors=errors+1; $display("FAIL: cache upper boundary"); end
        do_access(8'd109, 0, 0, cyc);
        if (data_out === 8'sd0) $display("PASS: NVM upper boundary 109"); else begin errors=errors+1; $display("FAIL: NVM upper boundary"); end
        do_access(8'd100, 1, 8'sd9, cyc);
        if (data_out === 8'sd0) $display("PASS: unsupported NVM write acknowledged"); else begin errors=errors+1; $display("FAIL: NVM write request"); end
        do_access(8'd100, 0, 0, cyc);
        if (data_out === 8'sd3) $display("PASS: NVM remains read-only"); else begin errors=errors+1; $display("FAIL: NVM modified by write"); end
        do_access(8'd110, 1, -3, cyc);
        do_access(8'd111, 1, 2, cyc);
        do_access(8'd112, 0, 0, cyc);
        if (data_out === -8'sd6) $display("PASS: MMU boundaries 110-112"); else begin errors=errors+1; $display("FAIL: MMU boundaries"); end

        do_access(8'd113, 0, 0, cyc);
        if (done && !busy && data_out === 8'sd0 && !c_req && !m_req)
            $display("PASS: unmapped address 113 acknowledged without peripheral request");
        else begin errors=errors+1; $display("FAIL: unmapped address 113"); end
        do_access(8'd255, 1, 8'sd7, cyc);
        if (done && !busy && data_out === 8'sd0 && !c_req && !m_req)
            $display("PASS: unsupported write at 255 acknowledged");
        else begin errors=errors+1; $display("FAIL: unsupported write at 255"); end

        if (errors == 0)
            $display("---- ALL TESTS PASSED ----");
        else
            $display("---- %0d TEST(S) FAILED ----", errors);
        $finish;
    end
endmodule
