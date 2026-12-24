// ============================================================
// memory_interface.v
// Memory Interface
//
// Sits between the core/cache and the DRAM model. Takes a
// simple request (address + read/write), and handles talking
// to DRAM on the requester's behalf -- including enforcing a
// multi-cycle delay (LATENCY_CYCLES) to represent the real
// activate/CAS-latency delay a real DRAM chip would have, even
// though our behavioral DRAM model itself responds in 1 cycle.
//
// This is the layer that would be extended with real
// activate/read-or-write/precharge/refresh states if the
// project later targets real DRAM timing accuracy. For now,
// it proves the *handshake* (request -> busy -> done) works
// correctly, which the cache and core will rely on.
//
// Interface to the requester (core/cache side):
//   req       : pulse high for 1 cycle to start a new access
//   we        : 1 = write, 0 = read (sampled when req is asserted)
//   addr      : address to access
//   data_in   : value to write (ignored on a read)
//   data_out  : value read back (valid when 'done' is high)
//   busy      : high while an access is in progress
//   done      : pulses high for 1 cycle when the access completes
//
// Interface to the DRAM model (dram_* signals): wired directly
// to a dram_model instance's we/addr/data_in/data_out ports.
// ============================================================

module memory_interface #(
    parameter ADDR_WIDTH    = 8,
    parameter DATA_WIDTH    = 8,
    parameter LATENCY_CYCLES = 3   // extra cycles to simulate real DRAM access delay
)(
    input  wire                         clk,
    input  wire                         rst,

    // Requester-facing side
    input  wire                         req,
    input  wire                         we,
    input  wire [ADDR_WIDTH-1:0]        addr,
    input  wire signed [DATA_WIDTH-1:0] data_in,
    output reg  signed [DATA_WIDTH-1:0] data_out,
    output reg                          busy,
    output reg                          done,

    // DRAM-facing side
    output reg                          dram_we,
    output reg  [ADDR_WIDTH-1:0]        dram_addr,
    output reg  signed [DATA_WIDTH-1:0] dram_data_in,
    input  wire signed [DATA_WIDTH-1:0] dram_data_out
);

    localparam IDLE     = 2'd0;
    localparam ISSUE     = 2'd1;
    localparam WAIT      = 2'd2;
    localparam FINISH    = 2'd3;

    reg [1:0] state;
    reg [7:0] wait_cnt;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state        <= IDLE;
            busy         <= 1'b0;
            done         <= 1'b0;
            dram_we      <= 1'b0;
            wait_cnt     <= 0;
        end else begin
            done <= 1'b0;  // 'done' is a 1-cycle pulse; default low unless set below

            case (state)

                IDLE: begin
                    busy <= 1'b0;
                    if (req) begin
                        dram_addr    <= addr;
                        dram_data_in <= data_in;
                        dram_we      <= we;
                        busy         <= 1'b1;
                        wait_cnt     <= 0;
                        state        <= ISSUE;
                    end
                end

                ISSUE: begin
                    // Write pulse to DRAM lasts exactly 1 cycle
                    dram_we <= 1'b0;
                    state   <= WAIT;
                end

                WAIT: begin
                    // Hold here for LATENCY_CYCLES to represent real DRAM
                    // access delay (activate + CAS latency, simplified)
                    if (wait_cnt < LATENCY_CYCLES) begin
                        wait_cnt <= wait_cnt + 1;
                    end else begin
                        state <= FINISH;
                    end
                end

                FINISH: begin
                    data_out <= dram_data_out;
                    done     <= 1'b1;
                    busy     <= 1'b0;
                    state    <= IDLE;
                end

                default: state <= IDLE;

            endcase
        end
    end

endmodule
