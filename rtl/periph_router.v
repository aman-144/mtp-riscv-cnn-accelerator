// ============================================================
// periph_router.v
// Sits between the RISC-V core and three peripherals, and decides
// which one a given address belongs to:
//   addr   0 -  99  -> cache/DRAM chain   (local addr = addr)
//   addr 100 - 109  -> nvm_rom (weights)  (local addr = addr - 100)
//   addr 110 - 112  -> mock_mmu           (local addr = addr - 110)
//
// This lets every already-tested module (cache, memory_interface,
// dram_model, nvm_rom) be reused completely unchanged.
// ============================================================

module periph_router #(
    parameter DATA_WIDTH = 8
)(
    input  wire                         clk,
    input  wire                         rst,

    // core-facing side (same shape as the cache's own core-facing side)
    input  wire                         req,
    input  wire                         we,
    input  wire [7:0]                   addr,
    input  wire signed [DATA_WIDTH-1:0] data_in,
    output reg  signed [DATA_WIDTH-1:0] data_out,
    output reg                          busy,
    output reg                          done,

    // cache-facing side
    output reg                          c_req,
    output reg                          c_we,
    output reg  [7:0]                   c_addr,
    output reg  signed [DATA_WIDTH-1:0] c_data_in,
    input  wire signed [DATA_WIDTH-1:0] c_data_out,
    input  wire                         c_done,

    // nvm_rom-facing side (nvm_rom has no req/done, it's a plain
    // synchronous ROM, so the router supplies the address continuously
    // and waits out the ROM's own 1-cycle read latency itself)
    output wire [7:0]                   nvm_addr,
    input  wire signed [DATA_WIDTH-1:0] nvm_data_out,

    // mock_mmu-facing side
    output reg                          m_req,
    output reg                          m_we,
    output reg  [1:0]                   m_addr,
    output reg  signed [DATA_WIDTH-1:0] m_data_in,
    input  wire signed [DATA_WIDTH-1:0] m_data_out,
    input  wire                         m_done
);

    localparam CACHE_BASE = 8'd0;
    localparam NVM_BASE   = 8'd100;
    localparam NVM_TOP    = 8'd109;
    localparam MMU_BASE   = 8'd110;
    localparam MMU_TOP    = 8'd112;

    wire is_cache = (addr < NVM_BASE);
    wire is_nvm   = (addr >= NVM_BASE) && (addr <= NVM_TOP);
    wire is_mmu   = (addr >= MMU_BASE) && (addr <= MMU_TOP);

    // nvm address is always driven combinationally from whatever addr
    // currently is; harmless when a different peripheral is selected,
    // since we only look at nvm_data_out while state==WAIT_NVM.
    assign nvm_addr = addr - NVM_BASE;

    localparam IDLE      = 3'd0,
               WAIT_CACHE = 3'd1,
               WAIT_NVM   = 3'd2,
               WAIT_MMU   = 3'd3;

    reg [2:0] state;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= IDLE;
            busy  <= 1'b0;
            done  <= 1'b0;
            c_req <= 1'b0;
            m_req <= 1'b0;
        end else begin
            done  <= 1'b0;

            case (state)
                IDLE: begin
                    busy <= 1'b0;
                    if (req) begin
                        if (is_cache) begin
                            c_req     <= 1'b1;
                            c_we      <= we;
                            c_addr    <= addr;
                            c_data_in <= data_in;
                            busy      <= 1'b1;
                            state     <= WAIT_CACHE;
                        end else if (is_nvm && !we) begin
                            busy  <= 1'b1;
                            state <= WAIT_NVM;
                        end else if (is_mmu) begin
                            m_req     <= 1'b1;
                            m_we      <= we;
                            m_addr    <= addr - MMU_BASE;
                            m_data_in <= data_in;
                            busy      <= 1'b1;
                            state     <= WAIT_MMU;
                        end else begin
                            // Complete unmapped accesses deterministically so the core cannot stall forever.
                            data_out <= '0;
                            done     <= 1'b1;
                            busy     <= 1'b0;
                        end
                    end
                end

                WAIT_CACHE: begin
                    c_req <= 1'b0;
                    if (c_done) begin
                        data_out <= c_data_out;
                        done     <= 1'b1;
                        busy     <= 1'b0;
                        state    <= IDLE;
                    end
                end

                WAIT_NVM: begin
                    // nvm_rom's own read latched the address one cycle
                    // ago, so nvm_data_out is valid now.
                    data_out <= nvm_data_out;
                    done     <= 1'b1;
                    busy     <= 1'b0;
                    state    <= IDLE;
                end

                WAIT_MMU: begin
                    m_req <= 1'b0;
                    if (m_done) begin
                        data_out <= m_data_out;
                        done     <= 1'b1;
                        busy     <= 1'b0;
                        state    <= IDLE;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
