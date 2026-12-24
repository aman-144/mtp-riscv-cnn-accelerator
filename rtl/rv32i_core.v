// ============================================================
// rv32i_core.v
// Minimal single-cycle RV32I RISC-V core
//
// Standalone version: instruction memory (imem) and data memory
// (dmem) are internal to the core for now, so the core can be
// tested completely on its own -- no cache/memory interface/DRAM
// needed yet. That integration is step 6.
//
// Supported instructions (deliberately prioritizing branches and
// loops -- the actual reason this project uses a core instead of
// a fixed FSM):
//   R-type : ADD, SUB, AND, OR, XOR, SLT
//   I-type : ADDI
//   Load   : LW
//   Store  : SW
//   Branch : BEQ, BNE
//   Jump   : JAL
//
// Addressing simplification: LW/SW use (rs1 + immediate) directly
// as a WORD index into dmem (no byte-to-word shifting yet). This
// matches the word-addressed convention already used in
// dram_model/memory_interface/cache. Real byte addressing gets
// introduced when this core is connected to that memory subsystem
// in step 6.
// ============================================================

module rv32i_core (
    input wire clk,
    input wire rst
);

    // ---- Internal memories (hierarchically accessible for test setup/checking) ----
    reg [31:0] regfile [0:31];
    reg [31:0] imem    [0:255];   // instruction memory, word-indexed by pc[9:2]
    reg [31:0] dmem    [0:255];   // data memory, word-indexed

    reg [31:0] pc;

    // ---- Fetch ----
    wire [31:0] instr = imem[pc[9:2]];

    // ---- Decode ----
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

    // x0 always reads as 0, regardless of what was ever written to it
    wire [31:0] rs1_val = (rs1 == 5'd0) ? 32'b0 : regfile[rs1];
    wire [31:0] rs2_val = (rs2 == 5'd0) ? 32'b0 : regfile[rs2];

    wire is_rtype  = (opcode == 7'b0110011);
    wire is_itype  = (opcode == 7'b0010011);   // ADDI
    wire is_load   = (opcode == 7'b0000011);   // LW
    wire is_store  = (opcode == 7'b0100011);   // SW
    wire is_branch = (opcode == 7'b1100011);   // BEQ / BNE
    wire is_jal    = (opcode == 7'b1101111);   // JAL

    // ---- ALU (combinational) ----
    reg [31:0] alu_result;
    always @(*) begin
        if (is_rtype) begin
            case (funct3)
                3'b000:  alu_result = funct7[5] ? (rs1_val - rs2_val) : (rs1_val + rs2_val); // SUB : ADD
                3'b111:  alu_result = rs1_val & rs2_val;  // AND
                3'b110:  alu_result = rs1_val | rs2_val;  // OR
                3'b100:  alu_result = rs1_val ^ rs2_val;  // XOR
                3'b010:  alu_result = ($signed(rs1_val) < $signed(rs2_val)) ? 32'd1 : 32'd0; // SLT
                default: alu_result = 32'b0;
            endcase
        end else if (is_itype) begin
            alu_result = rs1_val + imm_i;             // ADDI
        end else if (is_load) begin
            alu_result = rs1_val + imm_i;              // effective load address
        end else if (is_store) begin
            alu_result = rs1_val + imm_s;              // effective store address
        end else begin
            alu_result = 32'b0;
        end
    end

    // ---- Branch decision ----
    wire branch_taken = is_branch &&
        ( (funct3 == 3'b000 && (rs1_val == rs2_val)) ||   // BEQ
          (funct3 == 3'b001 && (rs1_val != rs2_val)) );   // BNE

    // ---- Next PC ----
    wire [31:0] pc_plus4 = pc + 32'd4;
    wire [31:0] pc_next  = is_jal        ? (pc + imm_j) :
                            branch_taken  ? (pc + imm_b) :
                                            pc_plus4;

    // ---- Write-back value ----
    wire [31:0] wb_value = is_load ? dmem[alu_result[7:0]] :
                            is_jal  ? pc_plus4 :
                                      alu_result;

    wire reg_write = (is_rtype || is_itype || is_load || is_jal) && (rd != 5'd0);

    integer k;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            pc <= 32'b0;
            for (k = 0; k < 32; k = k + 1)
                regfile[k] <= 32'b0;
        end else begin
            pc <= pc_next;
            if (reg_write)
                regfile[rd] <= wb_value;
            if (is_store)
                dmem[alu_result[7:0]] <= rs2_val;
        end
    end

endmodule
