// ============================================================
// rv32i_core_integrated.v
// RV32I core -- Stage A integration version
//
// Difference from the standalone core (rv32i_core.v, step 5):
// data memory (dmem) is REMOVED. All LW/SW instructions now
// issue a real request out to the cache and WAIT for its
// 'done' signal, instead of getting data instantly.
//
// This needs a small FSM (RUN / MEM_WAIT) because cache access
// is no longer 1 cycle guaranteed -- a hit completes in ~1 cycle,
// a miss takes ~9 (through the Memory Interface to DRAM). The
// core cannot just assume data is ready next cycle anymore; it
// has to genuinely wait for 'cache_done'.
//
// Instruction memory (imem) stays internal for now -- only DATA
// accesses (LW/SW) are routed out to the real memory subsystem.
// Fetching instructions from memory too would be a further step.
// ============================================================

module rv32i_core_integrated (
    input  wire        clk,
    input  wire        rst,

    // ---- Cache-facing interface (matches cache.v's requester side) ----
    output reg          cache_req,
    output reg          cache_we,
    output reg  [7:0]   cache_addr,
    output reg  signed [7:0] cache_data_in,
    input  wire signed [7:0] cache_data_out,
    input  wire          cache_done
);

    reg [31:0] regfile [0:31];
    reg [31:0] imem    [0:255];   // instruction memory stays internal

    reg [31:0] pc;

    wire [31:0] instr = imem[pc[9:2]];

    wire [6:0] opcode = instr[6:0];
    wire [4:0] rd     = instr[11:7];
    wire [2:0] funct3 = instr[14:12];
    wire [4:0] rs1    = instr[19:15];
    wire [4:0] rs2    = instr[24:20];
    wire [6:0] funct7 = instr[31:25];

    wire [31:0] imm_i = {{20{instr[31]}}, instr[31:20]};
    wire [31:0] imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    wire [31:0] rs1_val = (rs1 == 5'd0) ? 32'b0 : regfile[rs1];
    wire [31:0] rs2_val = (rs2 == 5'd0) ? 32'b0 : regfile[rs2];

    wire is_rtype  = (opcode == 7'b0110011);
    wire is_itype  = (opcode == 7'b0010011);
    wire is_load   = (opcode == 7'b0000011);
    wire is_store  = (opcode == 7'b0100011);
    wire is_branch = (opcode == 7'b1100011);
    wire is_jal    = (opcode == 7'b1101111);

    reg [31:0] alu_result;
    always @(*) begin
        if (is_rtype) begin
            case (funct3)
                3'b000:  alu_result = funct7[5] ? (rs1_val - rs2_val) : (rs1_val + rs2_val);
                3'b111:  alu_result = rs1_val & rs2_val;
                3'b110:  alu_result = rs1_val | rs2_val;
                3'b100:  alu_result = rs1_val ^ rs2_val;
                3'b010:  alu_result = ($signed(rs1_val) < $signed(rs2_val)) ? 32'd1 : 32'd0;
                default: alu_result = 32'b0;
            endcase
        end else if (is_itype) begin
            alu_result = rs1_val + imm_i;
        end else if (is_load) begin
            alu_result = rs1_val + imm_i;
        end else if (is_store) begin
            alu_result = rs1_val + imm_s;
        end else begin
            alu_result = 32'b0;
        end
    end

    wire branch_taken = is_branch &&
        ( (funct3 == 3'b000 && (rs1_val == rs2_val)) ||
          (funct3 == 3'b001 && (rs1_val != rs2_val)) );

    wire [31:0] pc_plus4 = pc + 32'd4;
    wire [31:0] pc_next  = is_jal        ? (pc + imm_j) :
                            branch_taken  ? (pc + imm_b) :
                                            pc_plus4;

    // write-back value for non-memory instructions (LW's value comes from
    // cache_data_out instead, handled separately in the FSM below)
    wire [31:0] wb_value = is_jal ? pc_plus4 : alu_result;
    wire reg_write_now   = (is_rtype || is_itype || is_jal) && (rd != 5'd0);

    // ---- Small FSM: RUN (normal single-cycle execution) / MEM_WAIT (stalled on cache) ----
    localparam RUN      = 1'b0;
    localparam MEM_WAIT = 1'b1;
    reg cstate;

    integer k;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            pc        <= 32'b0;
            cstate    <= RUN;
            cache_req <= 1'b0;
            for (k = 0; k < 32; k = k + 1)
                regfile[k] <= 32'b0;
        end else begin
            cache_req <= 1'b0;   // 1-cycle pulse, default low

            case (cstate)

                RUN: begin
                    if (is_load || is_store) begin
                        // Issue the request to the cache, and STALL -- don't
                        // advance PC or write any register until it's done.
                        cache_req     <= 1'b1;
                        cache_we      <= is_store;
                        cache_addr    <= alu_result[7:0];
                        cache_data_in <= rs2_val;   // only meaningful for a store
                        cstate        <= MEM_WAIT;
                    end else begin
                        // Every other instruction still completes in 1 cycle, same
                        // as the standalone core.
                        if (reg_write_now)
                            regfile[rd] <= wb_value;
                        pc <= pc_next;
                    end
                end

                MEM_WAIT: begin
                    if (cache_done) begin
                        if (is_load)
                            regfile[rd] <= cache_data_out;   // store needs no register write
                        pc     <= pc_next;   // safe to advance now that the access is complete
                        cstate <= RUN;
                    end
                    // else: keep waiting, nothing changes this cycle
                end

                default: cstate <= RUN;

            endcase
        end
    end

endmodule
