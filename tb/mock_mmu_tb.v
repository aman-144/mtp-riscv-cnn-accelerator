// Standalone test for mock_mmu: write D, write W (triggers compute),
// read RESULT. Checked against hand-computed D*W for a few signed pairs.
`timescale 1ns/1ps

module mock_mmu_tb;
    reg clk, rst;
    reg req, we;
    reg [1:0] addr;
    reg signed [7:0] data_in;
    wire signed [7:0] data_out;
    wire busy, done;

    integer errors = 0;
    integer cyc;

    mock_mmu #(.DATA_WIDTH(8), .COMPUTE_LATENCY(2)) dut (
        .clk(clk), .rst(rst),
        .req(req), .we(we), .addr(addr), .data_in(data_in),
        .data_out(data_out), .busy(busy), .done(done)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    task do_access(input [1:0] a, input we_val, input signed [7:0] din, output integer cycles_taken);
        integer c;
        begin
            @(posedge clk);
            #1;
            addr = a; we = we_val; data_in = din; req = 1;
            @(posedge clk);
            #1;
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
        $display("---- mock_mmu testbench starting ----");
        rst = 1; req = 0; we = 0; addr = 0; data_in = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;
        @(posedge clk);

        // Case 1: D=4, W=3 -> expect 12
        do_access(2'd0, 1, 4, cyc);
        $display("write D=4: %0d cycles", cyc);
        do_access(2'd1, 1, 3, cyc);
        $display("write W=3 (triggers compute): %0d cycles", cyc);
        do_access(2'd2, 0, 0, cyc);
        $display("read RESULT: got=%0d expected=12 (%0d cycles)", data_out, cyc);
        if (data_out === 8'sd12) $display("PASS"); else begin errors=errors+1; $display("FAIL"); end

        // Case 2: D=-5, W=6 -> expect -30
        do_access(2'd0, 1, -5, cyc);
        do_access(2'd1, 1, 6, cyc);
        do_access(2'd2, 0, 0, cyc);
        $display("D=-5,W=6: got=%0d expected=-30 (%0d cycles)", data_out, cyc);
        if (data_out === -8'sd30) $display("PASS"); else begin errors=errors+1; $display("FAIL"); end

        // Case 3: D=0, W=9 -> expect 0
        do_access(2'd0, 1, 0, cyc);
        do_access(2'd1, 1, 9, cyc);
        do_access(2'd2, 0, 0, cyc);
        $display("D=0,W=9: got=%0d expected=0 (%0d cycles)", data_out, cyc);
        if (data_out === 8'sd0) $display("PASS"); else begin errors=errors+1; $display("FAIL"); end

        // Case 4: D=-3, W=-4 -> expect 12
        do_access(2'd0, 1, -3, cyc);
        do_access(2'd1, 1, -4, cyc);
        do_access(2'd2, 0, 0, cyc);
        $display("D=-3,W=-4: got=%0d expected=12 (%0d cycles)", data_out, cyc);
        if (data_out === 8'sd12) $display("PASS"); else begin errors=errors+1; $display("FAIL"); end

        if (errors == 0)
            $display("---- ALL TESTS PASSED ----");
        else
            $display("---- %0d TEST(S) FAILED ----", errors);
        $finish;
    end
endmodule
