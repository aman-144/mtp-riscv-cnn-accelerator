// ============================================================
// stage_c_conv_tb.v   (Stage C: window size, stride and channels run by the core)
//
// The RISC-V core runs ONE program (tools/assemble_conv.py) that loops over output rows,
// output columns, channels, window rows and window columns. For every multiply it reads the data
// (cache/DRAM) and the weight (ROM), writes both to the mock MMU and reads the product back.
// The core adds the products up and stores one output value per window position into DRAM 70...
//
// The testbench runs the SAME program for several different parameter sets. For each one it
// computes the expected output with its own plain loops (a golden model) and compares.
//
// Limits of this test (on purpose, because of the existing address map):
//   - data is stored at DRAM 0..69, outputs at 70..89 (at most 20 outputs)
//   - weights live in the ROM at 100..109 (at most 10 weights)
//   - the mock MMU multiplies ONE pair at a time and the testbench loads the program/data/weights
// The program part below was generated with:  python3 tools/assemble_conv.py --verilog
// ============================================================
`timescale 1ns/1ps

module stage_c_conv_tb;
    reg clk, rst;

    wire core_req, core_we;
    wire [7:0] core_addr;
    wire signed [7:0] core_data_in, core_data_out;
    wire core_done;
    wire c_req, c_we; wire [7:0] c_addr; wire signed [7:0] c_data_in, c_data_out; wire c_busy, c_done, c_hit_flag;
    wire mi_req, mi_we; wire [7:0] mi_addr; wire signed [7:0] mi_data_in, mi_data_out; wire mi_busy, mi_done;
    wire dram_we; wire [7:0] dram_addr; wire signed [7:0] dram_data_in, dram_data_out;
    wire [7:0] nvm_addr; wire signed [7:0] nvm_data_out;
    wire m_req, m_we; wire [1:0] m_addr; wire signed [7:0] m_data_in, m_data_out; wire m_done;

    integer errors = 0;

    rv32i_core_integrated core (.clk(clk), .rst(rst),
        .cache_req(core_req), .cache_we(core_we), .cache_addr(core_addr),
        .cache_data_in(core_data_in), .cache_data_out(core_data_out), .cache_done(core_done));

    periph_router router (.clk(clk), .rst(rst),
        .req(core_req), .we(core_we), .addr(core_addr), .data_in(core_data_in),
        .data_out(core_data_out), .busy(), .done(core_done),
        .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_data_in(c_data_in),
        .c_data_out(c_data_out), .c_done(c_done),
        .nvm_addr(nvm_addr), .nvm_data_out(nvm_data_out),
        .m_req(m_req), .m_we(m_we), .m_addr(m_addr), .m_data_in(m_data_in),
        .m_data_out(m_data_out), .m_done(m_done));

    cache #(.ADDR_WIDTH(8), .DATA_WIDTH(8), .INDEX_BITS(3)) c (.clk(clk), .rst(rst),
        .req(c_req), .we(c_we), .addr(c_addr), .data_in(c_data_in),
        .data_out(c_data_out), .busy(c_busy), .done(c_done), .hit_flag(c_hit_flag),
        .mi_req(mi_req), .mi_we(mi_we), .mi_addr(mi_addr), .mi_data_in(mi_data_in),
        .mi_data_out(mi_data_out), .mi_done(mi_done));

    memory_interface #(.ADDR_WIDTH(8), .DATA_WIDTH(8), .LATENCY_CYCLES(3)) mi (.clk(clk), .rst(rst),
        .req(mi_req), .we(mi_we), .addr(mi_addr), .data_in(mi_data_in),
        .data_out(mi_data_out), .busy(mi_busy), .done(mi_done),
        .dram_we(dram_we), .dram_addr(dram_addr),
        .dram_data_in(dram_data_in), .dram_data_out(dram_data_out));

    dram_model #(.ADDR_WIDTH(8), .DATA_WIDTH(8)) dram (.clk(clk),
        .we(dram_we), .addr(dram_addr), .data_in(dram_data_in), .data_out(dram_data_out));

    nvm_rom #(.ADDR_WIDTH(8), .DATA_WIDTH(8)) rom (.clk(clk), .addr(nvm_addr), .data_out(nvm_data_out));

    mock_mmu #(.DATA_WIDTH(8), .COMPUTE_LATENCY(2)) mmu (.clk(clk), .rst(rst),
        .req(m_req), .we(m_we), .addr(m_addr), .data_in(m_data_in),
        .data_out(m_data_out), .busy(), .done(m_done));

    initial clk = 0;
    always #5 clk = ~clk;

    localparam EXIT_PC = 300;
    task load_program;
        begin
        core.imem[0] = 32'h05A02083; // lw   x1, 90(x0)
        core.imem[1] = 32'h05B02103; // lw   x2, 91(x0)
        core.imem[2] = 32'h05C02183; // lw   x3, 92(x0)
        core.imem[3] = 32'h05D02203; // lw   x4, 93(x0)
        core.imem[4] = 32'h05E02283; // lw   x5, 94(x0)
        core.imem[5] = 32'h05F02303; // lw   x6, 95(x0)
        core.imem[6] = 32'h06E00C13; // addi x24, x0, 110
        core.imem[7] = 32'h06F00C93; // addi x25, x0, 111
        core.imem[8] = 32'h07000D13; // addi x26, x0, 112
        core.imem[9] = 32'h00000393; // addi x7, x0, 0
        core.imem[10] = 32'h00018F33; // add  x30, x3, x0
        core.imem[11] = 32'h01E0AFB3; // slt  x31, x1, x30
        core.imem[12] = 32'h000F9863; // bne  x31, x0, OHD
        core.imem[13] = 32'h00138393; // addi x7, x7, 1
        core.imem[14] = 32'h005F0F33; // add  x30, x30, x5
        core.imem[15] = 32'hFF1FF06F; // jal  x0, OHL
        core.imem[16] = 32'h00000413; // addi x8, x0, 0
        core.imem[17] = 32'h00020F33; // add  x30, x4, x0
        core.imem[18] = 32'h01E12FB3; // slt  x31, x2, x30
        core.imem[19] = 32'h000F9863; // bne  x31, x0, OWD
        core.imem[20] = 32'h00140413; // addi x8, x8, 1
        core.imem[21] = 32'h005F0F33; // add  x30, x30, x5
        core.imem[22] = 32'hFF1FF06F; // jal  x0, OWL
        core.imem[23] = 32'h00000493; // addi x9, x0, 0
        core.imem[24] = 32'h00008F33; // add  x30, x1, x0
        core.imem[25] = 32'h002484B3; // add  x9, x9, x2
        core.imem[26] = 32'hFFFF0F13; // addi x30, x30, -1
        core.imem[27] = 32'hFE0F1CE3; // bne  x30, x0, HWL
        core.imem[28] = 32'h00000513; // addi x10, x0, 0
        core.imem[29] = 32'h00028F33; // add  x30, x5, x0
        core.imem[30] = 32'h00250533; // add  x10, x10, x2
        core.imem[31] = 32'hFFFF0F13; // addi x30, x30, -1
        core.imem[32] = 32'hFE0F1CE3; // bne  x30, x0, SWL
        core.imem[33] = 32'h04600B93; // addi x23, x0, 70
        core.imem[34] = 32'h00000613; // addi x12, x0, 0
        core.imem[35] = 32'h000385B3; // add  x11, x7, x0
        core.imem[36] = 32'h08058E63; // beq  x11, x0, EXIT
        core.imem[37] = 32'h00060733; // add  x14, x12, x0
        core.imem[38] = 32'h000406B3; // add  x13, x8, x0
        core.imem[39] = 32'h08068263; // beq  x13, x0, ROWNEXT
        core.imem[40] = 32'h00000793; // addi x15, x0, 0
        core.imem[41] = 32'h06400B13; // addi x22, x0, 100
        core.imem[42] = 32'h000708B3; // add  x17, x14, x0
        core.imem[43] = 32'h00030833; // add  x16, x6, x0
        core.imem[44] = 32'h04080E63; // beq  x16, x0, CHDONE
        core.imem[45] = 32'h000889B3; // add  x19, x17, x0
        core.imem[46] = 32'h00018933; // add  x18, x3, x0
        core.imem[47] = 32'h04090263; // beq  x18, x0, WRDONE
        core.imem[48] = 32'h00098AB3; // add  x21, x19, x0
        core.imem[49] = 32'h00020A33; // add  x20, x4, x0
        core.imem[50] = 32'h020A0663; // beq  x20, x0, WCDONE
        core.imem[51] = 32'h000AAD83; // lw   x27, 0(x21)
        core.imem[52] = 32'h000B2E03; // lw   x28, 0(x22)
        core.imem[53] = 32'h01BC2023; // sw   x27, 0(x24)
        core.imem[54] = 32'h01CCA023; // sw   x28, 0(x25)
        core.imem[55] = 32'h000D2E83; // lw   x29, 0(x26)
        core.imem[56] = 32'h01D787B3; // add  x15, x15, x29
        core.imem[57] = 32'h001A8A93; // addi x21, x21, 1
        core.imem[58] = 32'h001B0B13; // addi x22, x22, 1
        core.imem[59] = 32'hFFFA0A13; // addi x20, x20, -1
        core.imem[60] = 32'hFD9FF06F; // jal  x0, WC
        core.imem[61] = 32'h002989B3; // add  x19, x19, x2
        core.imem[62] = 32'hFFF90913; // addi x18, x18, -1
        core.imem[63] = 32'hFC1FF06F; // jal  x0, WR
        core.imem[64] = 32'h009888B3; // add  x17, x17, x9
        core.imem[65] = 32'hFFF80813; // addi x16, x16, -1
        core.imem[66] = 32'hFA9FF06F; // jal  x0, CH
        core.imem[67] = 32'h00FBA023; // sw   x15, 0(x23)
        core.imem[68] = 32'h001B8B93; // addi x23, x23, 1
        core.imem[69] = 32'h00570733; // add  x14, x14, x5
        core.imem[70] = 32'hFFF68693; // addi x13, x13, -1
        core.imem[71] = 32'hF81FF06F; // jal  x0, COL
        core.imem[72] = 32'h00A60633; // add  x12, x12, x10
        core.imem[73] = 32'hFFF58593; // addi x11, x11, -1
        core.imem[74] = 32'hF69FF06F; // jal  x0, ROW
        core.imem[75] = 32'h0000006F; // jal  x0, 0
        end
    endtask


    // ---- the test numbers (small, so every sum fits in a signed 8-bit output) ----
    function integer dval(input integer i); dval = ((i * 5 + 1) % 7) - 3; endfunction  // data   -3..3
    function integer wval(input integer j); wval = ((j * 3 + 2) % 5) - 2; endfunction  // weight -2..2

    integer k, orow, ocol, ch, wr, wc, oh, ow, exp_sum, got, ticks, n_out, macs, case_errors;

    task run_case(input integer H, input integer W, input integer WH, input integer WW,
                  input integer S, input integer C, input [255:0] name);
        begin
            // golden model sizes
            oh = (H - WH) / S + 1;  ow = (W - WW) / S + 1;  n_out = oh * ow;  macs = n_out * C * WH * WW;
            case_errors = 0;

            // reset, then load program, parameters, data, weights
            rst = 1; @(posedge clk); #1;
            load_program;
            for (k = 0; k < 256; k = k + 1) dram.mem[k] = 0;
            for (k = 0; k < C*H*W; k = k + 1)   dram.mem[k] = dval(k);
            for (k = 0; k < 20; k = k + 1)      dram.mem[70 + k] = 8'sd127;   // marker: "not written yet"
            dram.mem[90] = H; dram.mem[91] = W; dram.mem[92] = WH;
            dram.mem[93] = WW; dram.mem[94] = S; dram.mem[95] = C;
            for (k = 0; k < C*WH*WW; k = k + 1) rom.mem[k] = wval(k);
            @(posedge clk); #1; rst = 0;

            // wait until the core parks at EXIT
            ticks = 0;
            while (core.pc !== EXIT_PC && ticks < 60000) begin @(posedge clk); ticks = ticks + 1; end
            repeat (4) @(posedge clk); #1;      // let the last store finish
            if (core.pc !== EXIT_PC) begin
                $display("  FAIL: core never reached EXIT (timeout)"); case_errors = case_errors + 1;
            end

            // compare every output with the golden model
            for (orow = 0; orow < oh; orow = orow + 1)
                for (ocol = 0; ocol < ow; ocol = ocol + 1) begin
                    exp_sum = 0;
                    for (ch = 0; ch < C; ch = ch + 1)
                        for (wr = 0; wr < WH; wr = wr + 1)
                            for (wc = 0; wc < WW; wc = wc + 1)
                                exp_sum = exp_sum + dval(ch*H*W + (orow*S + wr)*W + (ocol*S + wc))
                                                  * wval(ch*WH*WW + wr*WW + wc);
                    got = dram.mem[70 + orow*ow + ocol];
                    if (got !== exp_sum) begin
                        $display("  FAIL: out[%0d][%0d] expected %0d got %0d", orow, ocol, exp_sum, got);
                        case_errors = case_errors + 1;
                    end
                end
            // no stray writes after the last output
            for (k = n_out; k < 20; k = k + 1)
                if (dram.mem[70 + k] !== 8'sd127) begin
                    $display("  FAIL: unexpected write at DRAM %0d", 70 + k); case_errors = case_errors + 1;
                end

            if (case_errors == 0)
                $display("PASS: %0s  image %0dx%0d, window %0dx%0d, stride %0d, channels %0d -> %0dx%0d outputs, %0d multiplies, %0d ticks",
                         name, H, W, WH, WW, S, C, oh, ow, macs, ticks);
            else begin
                $display("FAIL: %0s", name); errors = errors + case_errors;
            end
        end
    endtask

    initial begin
        $dumpfile("stage_c_dump.vcd");
        $dumpvars(0, stage_c_conv_tb);
        $display("---- Stage C: window / stride / channels run by the RISC-V core ----");
        rst = 1;

        //       H  W  WH WW S  C
        run_case(3, 3, 2, 2, 1, 2, "2 channels, stride 1          ");
        run_case(4, 4, 2, 2, 2, 1, "stride 2                     ");
        run_case(4, 4, 3, 3, 1, 1, "3x3 window                   ");
        run_case(3, 4, 2, 2, 1, 1, "non-square image             ");
        run_case(5, 5, 2, 3, 2, 1, "non-square window, stride 2  ");
        run_case(2, 2, 2, 2, 1, 2, "one output, 2 channels        ");
        run_case(4, 4, 1, 1, 1, 2, "1x1 window, 2 channels       ");
        run_case(5, 5, 2, 2, 3, 1, "stride larger than window    ");

        if (errors == 0) $display("---- ALL TESTS PASSED (Stage C verified) ----");
        else             $display("---- %0d TEST(S) FAILED ----", errors);
        $finish;
    end
endmodule
