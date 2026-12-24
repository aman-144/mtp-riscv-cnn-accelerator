// Standalone test: periph_router talking to nvm_rom only.
// Cache side and MMU side are tied to dummy "always done" stubs so we
// can isolate and nail down the exact NVM read timing before trusting it.
`timescale 1ns/1ps

module router_nvm_tb;
    reg clk, rst;
    reg req, we;
    reg [7:0] addr;
    reg signed [7:0] data_in;
    wire signed [7:0] data_out;
    wire busy, done;

    wire c_req, c_we;
    wire [7:0] c_addr;
    wire signed [7:0] c_data_in;
    reg  signed [7:0] c_data_out;
    reg  c_done;

    wire [7:0] nvm_addr;
    wire signed [7:0] nvm_data_out;

    wire m_req, m_we;
    wire [1:0] m_addr;
    wire signed [7:0] m_data_in;
    reg  signed [7:0] m_data_out;
    reg  m_done;

    integer errors = 0;
    integer cyc;

    periph_router dut (
        .clk(clk), .rst(rst),
        .req(req), .we(we), .addr(addr), .data_in(data_in),
        .data_out(data_out), .busy(busy), .done(done),
        .c_req(c_req), .c_we(c_we), .c_addr(c_addr), .c_data_in(c_data_in),
        .c_data_out(c_data_out), .c_done(c_done),
        .nvm_addr(nvm_addr), .nvm_data_out(nvm_data_out),
        .m_req(m_req), .m_we(m_we), .m_addr(m_addr), .m_data_in(m_data_in),
        .m_data_out(m_data_out), .m_done(m_done)
    );

    nvm_rom #(.ADDR_WIDTH(8), .DATA_WIDTH(8)) rom (
        .clk(clk), .addr(nvm_addr), .data_out(nvm_data_out)
    );

    // tie off unused sides (never asserted done so router can't get stuck there)
    initial begin c_data_out = 0; c_done = 0; m_data_out = 0; m_done = 0; end

    initial clk = 0;
    always #5 clk = ~clk;

    task do_read(input [7:0] a, output integer cycles_taken);
        integer c;
        begin
            @(posedge clk);
            #1;
            addr = a; we = 0; data_in = 0; req = 1;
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
        $display("---- periph_router + nvm_rom timing test ----");
        rst = 1; req = 0; we = 0; addr = 0; data_in = 0;
        @(posedge clk); @(posedge clk);
        rst = 0;
        @(posedge clk);

        // nvm_rom contents (unchanged file): mem[0]=3, mem[1]=5, mem[2]=-2, mem[3]=0
        do_read(8'd100, cyc); // local 0 -> expect 3
        $display("read addr=100 (local 0): data_out=%0d expected=3  (%0d cycles)", data_out, cyc);
        if (data_out !== 8'sd3) begin errors = errors+1; $display("FAIL"); end else $display("PASS");

        do_read(8'd101, cyc); // local 1 -> expect 5
        $display("read addr=101 (local 1): data_out=%0d expected=5  (%0d cycles)", data_out, cyc);
        if (data_out !== 8'sd5) begin errors = errors+1; $display("FAIL"); end else $display("PASS");

        do_read(8'd102, cyc); // local 2 -> expect -2
        $display("read addr=102 (local 2): data_out=%0d expected=-2  (%0d cycles)", data_out, cyc);
        if (data_out !== -8'sd2) begin errors = errors+1; $display("FAIL"); end else $display("PASS");

        do_read(8'd100, cyc); // re-read local 0 again -> expect 3 still
        $display("re-read addr=100: data_out=%0d expected=3  (%0d cycles)", data_out, cyc);
        if (data_out !== 8'sd3) begin errors = errors+1; $display("FAIL"); end else $display("PASS");

        if (errors == 0)
            $display("---- ALL TESTS PASSED ----");
        else
            $display("---- %0d TEST(S) FAILED ----", errors);
        $finish;
    end
endmodule
