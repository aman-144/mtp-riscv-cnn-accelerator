// ============================================================
// mock_mmu.v
// Stand-in for the teammate's real systolic-array MMU, so Stage B
// can be built and tested end-to-end before the real module exists.
//
// Memory-mapped registers (local address, after periph_router offset):
//   0 (D)      - write: latch one data operand. Instant ack.
//   1 (W)      - write: latch one weight operand AND trigger a multiply.
//                This write blocks (no done) for COMPUTE_LATENCY cycles.
//   2 (RESULT) - read: returns the 8-bit signed (truncated) product.
//
// Notes / known simplifications (documented on purpose):
//  - Only computes one multiply per D/W pair. It does NOT accumulate
//    across channels itself -- per the confirmed design, the core owns
//    accumulation (ADD x6,x6,result each loop iteration).
//  - Overflow is simply truncated to 8 bits here. The real MMU handles
//    overflow itself (per teammate's confirmed answer); this mock does
//    not need to reproduce that.
//  - No clock-domain-crossing synchronizers yet. The real MMU runs on
//    its own clock; this simplification must be revisited once the
//    real module is swapped in.
// ============================================================

module mock_mmu #(
    parameter DATA_WIDTH       = 8,
    parameter COMPUTE_LATENCY  = 2
)(
    input  wire                         clk,
    input  wire                         rst,
    input  wire                         req,
    input  wire                         we,
    input  wire [1:0]                   addr,   // 0=D, 1=W, 2=RESULT
    input  wire signed [DATA_WIDTH-1:0] data_in,
    output reg  signed [DATA_WIDTH-1:0] data_out,
    output reg                          busy,
    output reg                          done
);

    reg signed [DATA_WIDTH-1:0] D_reg, W_reg, result_reg;

    localparam IDLE    = 1'b0,
               COMPUTE = 1'b1;

    reg state;
    reg [7:0] cnt;

    wire signed [2*DATA_WIDTH-1:0] product_full = D_reg * W_reg;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state      <= IDLE;
            busy       <= 1'b0;
            done       <= 1'b0;
            D_reg      <= 0;
            W_reg      <= 0;
            result_reg <= 0;
            cnt        <= 0;
        end else begin
            done <= 1'b0;

            case (state)
                IDLE: begin
                    busy <= 1'b0;
                    if (req) begin
                        if (we && addr == 2'd0) begin
                            D_reg    <= data_in;
                            done     <= 1'b1;
                        end else if (we && addr == 2'd1) begin
                            W_reg <= data_in;
                            busy  <= 1'b1;
                            cnt   <= 0;
                            state <= COMPUTE;
                        end else if (!we && addr == 2'd2) begin
                            data_out <= result_reg;
                            done     <= 1'b1;
                        end else if (!we && addr == 2'd0) begin
                            data_out <= D_reg;
                            done     <= 1'b1;
                        end else begin
                            // writes to RESULT, or other odd combos: just ack
                            done <= 1'b1;
                        end
                    end
                end

                COMPUTE: begin
                    if (cnt < COMPUTE_LATENCY) begin
                        cnt <= cnt + 1;
                    end else begin
                        result_reg <= product_full[DATA_WIDTH-1:0];
                        busy       <= 1'b0;
                        done       <= 1'b1;
                        state      <= IDLE;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
