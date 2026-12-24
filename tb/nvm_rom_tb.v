// ============================================================
// nvm_rom_tb.v
// Testbench for nvm_rom
//
// Feeds the ROM a sequence of addresses, waits for the
// synchronous read to complete, and checks the output against
// the expected weight value. Prints PASS/FAIL for each check.
// ============================================================

`timescale 1ns/1ps

module nvm_rom_tb;

    reg clk;
    reg [7:0] addr;
    wire signed [7:0] data_out;

    integer errors = 0;

    // Instantiate the module under test
    nvm_rom #(
        .ADDR_WIDTH(8),
        .DATA_WIDTH(8)
    ) dut (
        .clk(clk),
        .addr(addr),
        .data_out(data_out)
    );

    // Generate a clock: toggle every 5ns -> 10ns period
    initial clk = 0;
    always #5 clk = ~clk;

    // Task to check one address against its expected value
    task check(input [7:0] a, input signed [7:0] expected);
        begin
            addr = a;
            @(posedge clk);   // wait for the read to be sampled
            #1;               // small delay so data_out has settled
            if (data_out === expected) begin
                $display("PASS: addr=%0d  got=%0d  expected=%0d", a, data_out, expected);
            end else begin
                $display("FAIL: addr=%0d  got=%0d  expected=%0d", a, data_out, expected);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $display("---- NVM ROM testbench starting ----");

        addr = 0;
        @(posedge clk); // let the design settle for one cycle first

        check(0, 3);     // W0 = 3
        check(1, 5);     // W1 = 5
        check(2, -2);    // W2 = -2  (proves signed values are stored/read correctly)
        check(3, 0);     // W3 = 0
        check(1, 5);     // re-read W1 again, should still be 5 (read-only, doesn't change)

        if (errors == 0)
            $display("---- ALL TESTS PASSED ----");
        else
            $display("---- %0d TEST(S) FAILED ----", errors);

        $finish;
    end

endmodule
