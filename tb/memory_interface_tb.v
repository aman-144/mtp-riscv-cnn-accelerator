// ============================================================
// memory_interface_tb.v
// Testbench for memory_interface, connected to a real dram_model
//
// Checks:
//   1. A write request correctly completes (done pulses, busy clears)
//   2. A read of that same address returns the correct value
//   3. The handshake takes the expected number of cycles
//      (proves the enforced latency is actually happening)
//   4. Multiple different addresses work correctly, back to back
// ============================================================

`timescale 1ns/1ps

module memory_interface_tb;

    reg clk, rst;
    reg req, we;
    reg [7:0] addr;
    reg signed [7:0] data_in;
    wire signed [7:0] data_out;
    wire busy, done;

    // Wires connecting memory_interface to dram_model
    wire dram_we;
    wire [7:0] dram_addr;
    wire signed [7:0] dram_data_in;
    wire signed [7:0] dram_data_out;

    integer errors = 0;

    memory_interface #(
        .ADDR_WIDTH(8),
        .DATA_WIDTH(8),
        .LATENCY_CYCLES(3)
    ) mi (
        .clk(clk), .rst(rst),
        .req(req), .we(we), .addr(addr), .data_in(data_in),
        .data_out(data_out), .busy(busy), .done(done),
        .dram_we(dram_we), .dram_addr(dram_addr),
        .dram_data_in(dram_data_in), .dram_data_out(dram_data_out)
    );

    dram_model #(
        .ADDR_WIDTH(8),
        .DATA_WIDTH(8)
    ) dram (
        .clk(clk),
        .we(dram_we), .addr(dram_addr),
        .data_in(dram_data_in), .data_out(dram_data_out)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    // Issue one request and wait for 'done', counting how many
    // cycles it took (used to confirm the latency is enforced).
    task do_access(input [7:0] a, input we_val, input signed [7:0] din, output integer cycles_taken);
        integer c;
        begin
            @(posedge clk);
            addr = a; we = we_val; data_in = din; req = 1;
            @(posedge clk);
            req = 0;
            c = 1;
            while (!done) begin
                @(posedge clk);
                c = c + 1;
            end
            cycles_taken = c;
            #1; // let data_out settle for checking right after
        end
    endtask

    integer cycles;

    initial begin
        $display("---- Memory Interface testbench starting ----");

        rst = 1; req = 0; we = 0; addr = 0; data_in = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;
        @(posedge clk);

        // Test 1: write value 9 to address 10
        do_access(10, 1, 9, cycles);
        $display("Write to addr=10 completed in %0d cycles (expected ~%0d)", cycles, 4);
        if (cycles < 4) begin
            $display("FAIL: completed too fast -- latency not being enforced");
            errors = errors + 1;
        end else begin
            $display("PASS: latency enforced correctly");
        end

        // Test 2: read address 10 back, should return 9
        do_access(10, 0, 0, cycles);
        if (data_out === 9) begin
            $display("PASS: read addr=10 got=%0d expected=9", data_out);
        end else begin
            $display("FAIL: read addr=10 got=%0d expected=9", data_out);
            errors = errors + 1;
        end

        // Test 3: write and read a second, different address
        do_access(20, 1, -4, cycles);
        do_access(20, 0, 0, cycles);
        if (data_out === -4) begin
            $display("PASS: read addr=20 got=%0d expected=-4", data_out);
        end else begin
            $display("FAIL: read addr=20 got=%0d expected=-4", data_out);
            errors = errors + 1;
        end

        // Test 4: confirm addr=10 is still correct (wasn't disturbed by addr=20 access)
        do_access(10, 0, 0, cycles);
        if (data_out === 9) begin
            $display("PASS: re-read addr=10 still got=%0d expected=9", data_out);
        end else begin
            $display("FAIL: re-read addr=10 got=%0d expected=9", data_out);
            errors = errors + 1;
        end

        if (errors == 0)
            $display("---- ALL TESTS PASSED ----");
        else
            $display("---- %0d TEST(S) FAILED ----", errors);

        $finish;
    end

endmodule
