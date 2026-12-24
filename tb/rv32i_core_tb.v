// ============================================================
// rv32i_core_tb.v
// Testbench for rv32i_core
//
// Loads a small hand-assembled RV32I program directly into the
// core's instruction memory, preloads some test data into data
// memory, runs the core, and checks the final register values.
//
// The program (assembly, for reference -- machine code below):
//
//   ADDI x1, x0, 0      # i = 0                 (also used as word address, base=0)
//   ADDI x2, x0, 0      # sum = 0
//   ADDI x3, x0, 4       # limit = 4
//   LOOP:
//   BEQ  x1, x3, EXIT    # if (i == 4) goto EXIT
//   LW   x5, 0(x1)       # x5 = dmem[i]
//   ADD  x2, x2, x5      # sum += x5
//   ADDI x1, x1, 1       # i++
//   JAL  x0, LOOP        # goto LOOP (unconditional)
//   EXIT:
//   (NOP)
//
// This specifically exercises the thing a fixed FSM cannot do:
// looping a variable number of times based on runtime data,
// using BEQ to test the exit condition and JAL to repeat.
// ============================================================

`timescale 1ns/1ps

module rv32i_core_tb;

    reg clk, rst;

    rv32i_core dut (
        .clk(clk),
        .rst(rst)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    integer errors = 0;

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, rv32i_core_tb);

        $display("---- RV32I core testbench starting ----");

        rst = 1;
        @(posedge clk);
        #1;

        // ---- Load the hand-assembled program into instruction memory ----
        dut.imem[0] = 32'h00000093;  // ADDI x1, x0, 0
        dut.imem[1] = 32'h00000113;  // ADDI x2, x0, 0
        dut.imem[2] = 32'h00400193;  // ADDI x3, x0, 4
        dut.imem[3] = 32'h00308A63;  // BEQ  x1, x3, +20  (-> EXIT at word index 8)
        dut.imem[4] = 32'h0000A283;  // LW   x5, 0(x1)
        dut.imem[5] = 32'h00510133;  // ADD  x2, x2, x5
        dut.imem[6] = 32'h00108093;  // ADDI x1, x1, 1
        dut.imem[7] = 32'hFF1FF06F;  // JAL  x0, -16      (-> back to LOOP at word index 3)
        dut.imem[8] = 32'h0000006F;  // JAL x0, 0  (EXIT: infinite self-jump, parks safely instead of running into undefined memory)

        // ---- Preload data memory with the 4 values to sum ----
        dut.dmem[0] = 32'd3;
        dut.dmem[1] = 32'd7;
        dut.dmem[2] = 32'd2;
        dut.dmem[3] = 32'd5;
        // Expected sum = 3 + 7 + 2 + 5 = 17

        @(posedge clk);
        #1;
        rst = 0;

        // Run enough cycles for the loop to complete (4 iterations x 5 instructions
        // + 3 setup instructions + final BEQ exit comfortably fits well under 40 cycles)
        repeat (40) @(posedge clk);
        #1;

        $display("Final state: x1(i)=%0d  x2(sum)=%0d  x3(limit)=%0d  pc=%0d",
                   dut.regfile[1], dut.regfile[2], dut.regfile[3], dut.pc);

        if (dut.regfile[2] === 32'd17) begin
            $display("PASS: loop correctly summed dmem[0..3] = 3+7+2+5 = 17");
        end else begin
            $display("FAIL: expected sum=17, got sum=%0d", dut.regfile[2]);
            errors = errors + 1;
        end

        if (dut.regfile[1] === 32'd4) begin
            $display("PASS: loop counter correctly ended at i=4 (exited via BEQ)");
        end else begin
            $display("FAIL: expected final i=4, got i=%0d", dut.regfile[1]);
            errors = errors + 1;
        end

        // ---- A few extra direct checks of basic instructions, for confidence ----
        if (dut.regfile[3] === 32'd4) begin
            $display("PASS: x3 (limit) correctly holds 4 throughout");
        end else begin
            $display("FAIL: x3 expected 4, got %0d", dut.regfile[3]);
            errors = errors + 1;
        end

        if (errors == 0)
            $display("---- ALL TESTS PASSED ----");
        else
            $display("---- %0d TEST(S) FAILED ----", errors);

        $finish;
    end

endmodule
