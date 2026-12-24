// ============================================================
// dram_model.v
// Behavioral DRAM model
//
// Stage 1 of the memory path: a simple, correct read/write
// memory array standing in for real DRAM. No row/column
// addressing, no activate/precharge timing, no refresh yet --
// those real DRAM timing details belong in the Memory Interface
// (step 3), which will sit in front of this model later.
//
// Purpose right now: prove the rest of the system (cache, core)
// can correctly read and write data, before adding real DRAM
// timing complexity on top.
//
// Addressing note: this model is word-addressed for simplicity
// (address 0, 1, 2, 3 ... each hold one full data word). Real
// byte-addressing (like 0x10, 0x14, 0x18 from the earlier
// walkthrough) will be handled by the Memory Interface in the
// next step, which will translate byte addresses into word
// addresses for this model.
// ============================================================

module dram_model #(
    parameter ADDR_WIDTH = 8,
    parameter DATA_WIDTH = 8
)(
    input  wire                         clk,
    input  wire                         we,        // write enable: 1 = write, 0 = read
    input  wire [ADDR_WIDTH-1:0]        addr,
    input  wire signed [DATA_WIDTH-1:0] data_in,    // value to write (ignored on a read)
    output reg  signed [DATA_WIDTH-1:0] data_out    // value read back
);

    reg signed [DATA_WIDTH-1:0] mem [0:(1<<ADDR_WIDTH)-1];

    integer i;
    initial begin
        // Start everything at 0 so unread/unwritten locations are predictable
        // in simulation (real DRAM would be uninitialized/random at power-on,
        // but a known starting state makes testbenches easier to reason about).
        for (i = 0; i < (1<<ADDR_WIDTH); i = i + 1)
            mem[i] = 0;
    end

    always @(posedge clk) begin
        if (we) begin
            mem[addr] <= data_in;
        end
        data_out <= mem[addr];   // synchronous read, same as the NVM ROM
    end

endmodule
