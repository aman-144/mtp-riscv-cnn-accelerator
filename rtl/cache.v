// ============================================================
// cache.v
// Direct-mapped cache
//
// Sits between the requester (core) and the Memory Interface.
// On a READ: checks locally first.
//   - HIT  -> returns data in 1 cycle, never touches the
//             Memory Interface at all (the whole point of a cache).
//   - MISS -> forwards the request down to the Memory Interface,
//             waits for the result, stores it locally (so next
//             time it's a hit), then returns it.
// On a WRITE: write-through policy -- every write is forwarded
//   to the Memory Interface (so DRAM always has the correct,
//   up-to-date value), and the local cache line is updated too.
//   This avoids needing a separate "write-back"/dirty-bit scheme.
//
// Address split (matches the tag/index walkthrough from earlier):
//   addr = [ tag bits | index bits ]
//   index -> which of the NUM_LINES cache lines this address must use
//   tag   -> stored alongside the data, to tell WHICH memory block
//            currently occupies that line
//
// This model has no separate "offset" bits (no multi-word blocks)
// since the memory system built so far (dram_model, memory_interface)
// is word-addressed -- each address holds exactly one data word.
// ============================================================

module cache #(
    parameter ADDR_WIDTH  = 8,
    parameter DATA_WIDTH  = 8,
    parameter INDEX_BITS  = 3                      // 2^3 = 8 cache lines
)(
    input  wire                         clk,
    input  wire                         rst,

    // Requester-facing side (core/cache client)
    input  wire                         req,
    input  wire                         we,
    input  wire [ADDR_WIDTH-1:0]        addr,
    input  wire signed [DATA_WIDTH-1:0] data_in,
    output reg  signed [DATA_WIDTH-1:0] data_out,
    output reg                          busy,
    output reg                          done,
    output reg                          hit_flag,   // for observability in testbenches: did the last access hit?

    // Memory-Interface-facing side
    output reg                          mi_req,
    output reg                          mi_we,
    output reg  [ADDR_WIDTH-1:0]        mi_addr,
    output reg  signed [DATA_WIDTH-1:0] mi_data_in,
    input  wire signed [DATA_WIDTH-1:0] mi_data_out,
    input  wire                         mi_done
);

    localparam TAG_BITS = ADDR_WIDTH - INDEX_BITS;
    localparam NUM_LINES = (1 << INDEX_BITS);

    reg                          valid   [0:NUM_LINES-1];
    reg  [TAG_BITS-1:0]          tag_arr [0:NUM_LINES-1];
    reg  signed [DATA_WIDTH-1:0] data_arr[0:NUM_LINES-1];

    // Address breakdown (combinational -- addr is presented by the
    // requester at the same time as 'req', so this is valid immediately)
    wire [INDEX_BITS-1:0] idx = addr[INDEX_BITS-1:0];
    wire [TAG_BITS-1:0]   tg  = addr[ADDR_WIDTH-1:INDEX_BITS];
    wire                  is_hit = valid[idx] && (tag_arr[idx] == tg);

    localparam IDLE    = 2'd0;
    localparam WAIT_MI = 2'd1;

    reg [1:0] state;
    reg [INDEX_BITS-1:0] cur_index;
    reg [TAG_BITS-1:0]   cur_tag;
    reg                  cur_we;
    reg signed [DATA_WIDTH-1:0] cur_data_in;

    integer i;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state   <= IDLE;
            busy    <= 1'b0;
            done    <= 1'b0;
            mi_req  <= 1'b0;
            hit_flag <= 1'b0;
            for (i = 0; i < NUM_LINES; i = i + 1)
                valid[i] <= 1'b0;
        end else begin
            done   <= 1'b0;   // 1-cycle pulse, default low
            mi_req <= 1'b0;   // 1-cycle pulse, default low

            case (state)

                IDLE: begin
                    if (req) begin
                        if (!we && is_hit) begin
                            // READ HIT: fast path, no Memory Interface needed at all
                            data_out <= data_arr[idx];
                            hit_flag <= 1'b1;
                            done     <= 1'b1;
                            busy     <= 1'b0;
                        end else begin
                            // READ MISS, or any WRITE (write-through): go to Memory Interface
                            hit_flag    <= 1'b0;
                            busy        <= 1'b1;
                            cur_index   <= idx;
                            cur_tag     <= tg;
                            cur_we      <= we;
                            cur_data_in <= data_in;
                            mi_req      <= 1'b1;
                            mi_we       <= we;
                            mi_addr     <= addr;
                            mi_data_in  <= data_in;
                            state       <= WAIT_MI;
                        end
                    end
                end

                WAIT_MI: begin
                    if (mi_done) begin
                        if (cur_we) begin
                            // Write-through: update the cache line with the new value
                            data_arr[cur_index] <= cur_data_in;
                            tag_arr[cur_index]  <= cur_tag;
                            valid[cur_index]    <= 1'b1;
                            data_out            <= cur_data_in;
                        end else begin
                            // Read miss: store the fetched value for next time (a future hit)
                            data_arr[cur_index] <= mi_data_out;
                            tag_arr[cur_index]  <= cur_tag;
                            valid[cur_index]    <= 1'b1;
                            data_out            <= mi_data_out;
                        end
                        done  <= 1'b1;
                        busy  <= 1'b0;
                        state <= IDLE;
                    end
                end

                default: state <= IDLE;

            endcase
        end
    end

endmodule
