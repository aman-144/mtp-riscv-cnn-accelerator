// ============================================================
// nvm_rom.v
// NVM (Non-Volatile Memory) weight ROM
//
// Stores the constant, trained weights for the CNN accelerator.
// Read-only: no write port at all, since weights never change
// during operation (confirmed earlier in the design discussion).
//
// Simple synchronous read: give it an address, get the weight
// back on the next clock edge.
// ============================================================

module nvm_rom #(
    parameter ADDR_WIDTH = 8,     // how many bits wide an address is
    parameter DATA_WIDTH = 8      // weight values are 8-bit, signed (confirmed with teammate)
)(
    input  wire                    clk,
    input  wire [ADDR_WIDTH-1:0]   addr,      // which weight to read
    output reg  signed [DATA_WIDTH-1:0] data_out   // the weight value at that address
);

    // The actual storage: 2^ADDR_WIDTH locations, each DATA_WIDTH bits wide.
    reg signed [DATA_WIDTH-1:0] mem [0:(1<<ADDR_WIDTH)-1];

    // Preload the ROM with known weight values at simulation start.
    // In real deployment this would be programmed once (e.g. via a
    // memory initialization file) and never changed again.
    initial begin
        integer i;
        for (i = 0; i < (1 << ADDR_WIDTH); i = i + 1)
            mem[i] = '0;
        mem[0] = 8'sd3;    // W0 = 3   (matches the earlier worked example)
        mem[1] = 8'sd5;    // W1 = 5
        mem[2] = -8'sd2;   // W2 = -2  (a negative weight, to prove signed values work)
        mem[3] = 8'sd0;    // W3 = 0
    end

    // Synchronous read: address is sampled on the clock edge,
    // data_out updates one cycle later. This matches how a real
    // memory block behaves (not an instant combinational lookup).
    always @(posedge clk) begin
        data_out <= mem[addr];
    end

endmodule
