// ============================================================
// dram_model_tb.v
// Testbench for dram_model
//
// Checks:
//   1. Writing a value and reading it back gives the same value
//   2. Multiple different addresses don't interfere with each other
//   3. An address that was never written reads back as 0
//   4. Overwriting an address updates it correctly (not stuck)
// ============================================================

`timescale 1ns/1ps

module dram_model_tb;

    reg clk;
    reg we;
    reg [7:0] addr;
    reg signed [7:0] data_in;
    wire signed [7:0] data_out;

    integer errors = 0;

    dram_model #(
        .ADDR_WIDTH(8),
        .DATA_WIDTH(8)
    ) dut (
        .clk(clk),
        .we(we),
        .addr(addr),
        .data_in(data_in),
        .data_out(data_out)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    task write_val(input [7:0] a, input signed [7:0] v);
        begin
            addr = a;
            data_in = v;
            we = 1;
            @(posedge clk);
        end
    endtask

    task read_check(input [7:0] a, input signed [7:0] expected);
        begin
            we = 0;
            addr = a;
            @(posedge clk);
            #1;
            if (data_out === expected) begin
                $display("PASS: read addr=%0d  got=%0d  expected=%0d", a, data_out, expected);
            end else begin
                $display("FAIL: read addr=%0d  got=%0d  expected=%0d", a, data_out, expected);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $display("---- DRAM model testbench starting ----");

        we = 0; addr = 0; data_in = 0;
        @(posedge clk);

        // Test 1: address never written should read back as 0
        read_check(5, 0);

        // Test 2: write the 4 activation values from the earlier worked example
        // (D0=2, D1=4, D2=6, D3=8), word-addressed at 0,1,2,3
        write_val(0, 2);
        write_val(1, 4);
        write_val(2, 6);
        write_val(3, 8);

        // Test 3: read them all back, confirm no interference between addresses
        read_check(0, 2);
        read_check(1, 4);
        read_check(2, 6);
        read_check(3, 8);

        // Test 4: overwrite address 1 with a new value, confirm it updates
        write_val(1, -7);   // also tests a negative/signed value
        read_check(1, -7);
        read_check(0, 2);   // address 0 should be unaffected by writing address 1

        if (errors == 0)
            $display("---- ALL TESTS PASSED ----");
        else
            $display("---- %0d TEST(S) FAILED ----", errors);

        $finish;
    end

endmodule
