#!/usr/bin/env python3
# Small RV32I assembler for just the instructions this project needs.
# Reduces hand-encoding mistakes for larger programs.

def addi(rd, rs1, imm):
    imm12 = imm & 0xFFF
    return (imm12 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x13

def add(rd, rs1, rs2):
    return (0 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (rd << 7) | 0x33

def lw(rd, rs1, imm):
    imm12 = imm & 0xFFF
    return (imm12 << 20) | (rs1 << 15) | (2 << 12) | (rd << 7) | 0x03

def sw(rs2, rs1, imm):
    imm12 = imm & 0xFFF
    imm_11_5 = (imm12 >> 5) & 0x7F
    imm_4_0  = imm12 & 0x1F
    return (imm_11_5 << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | (imm_4_0 << 7) | 0x23

def beq(rs1, rs2, offset):
    imm = offset & 0x1FFF
    imm12   = (imm >> 12) & 0x1
    imm10_5 = (imm >> 5) & 0x3F
    imm4_1  = (imm >> 1) & 0xF
    imm11   = (imm >> 11) & 0x1
    return (imm12 << 31) | (imm10_5 << 25) | (rs2 << 20) | (rs1 << 15) | (0 << 12) | (imm4_1 << 8) | (imm11 << 7) | 0x63

def jal(rd, offset):
    imm = offset & 0x1FFFFF
    imm20    = (imm >> 20) & 0x1
    imm10_1  = (imm >> 1) & 0x3FF
    imm11    = (imm >> 11) & 0x1
    imm19_12 = (imm >> 12) & 0xFF
    return (imm20 << 31) | (imm10_1 << 21) | (imm11 << 20) | (imm19_12 << 12) | (rd << 7) | 0x6F

# ---- Register assignments ----
# x1=i, x6=sum, x7=limit(3)
# x12=data_base(5), x13=data_addr temp
# x14=nvm_base(100), x15=nvm_addr temp
# x8=loaded data, x9=loaded weight, x10=mmu result
# x16=110 (MMU_D reg), x17=111 (MMU_W+trigger), x18=112 (MMU_RESULT)
#
# Address map (via periph_router):
#   0-99    cache/DRAM region (unchanged)
#   100-109 nvm_rom region (local addr = addr-100)
#   110-112 mock_mmu region (local addr = addr-110)

prog = []
prog.append(("ADDI x1,x0,0",    addi(1, 0, 0)))      # 0:  i = 0
prog.append(("ADDI x6,x0,0",    addi(6, 0, 0)))      # 4:  sum = 0
prog.append(("ADDI x7,x0,3",    addi(7, 0, 3)))      # 8:  limit = 3
prog.append(("ADDI x12,x0,5",   addi(12, 0, 5)))     # 12: data_base = 5
prog.append(("ADDI x14,x0,100", addi(14, 0, 100)))   # 16: nvm_base = 100
prog.append(("ADDI x16,x0,110", addi(16, 0, 110)))   # 20: MMU_D addr const
prog.append(("ADDI x17,x0,111", addi(17, 0, 111)))   # 24: MMU_W addr const
prog.append(("ADDI x18,x0,112", addi(18, 0, 112)))   # 28: MMU_RESULT addr const
# LOOP starts at byte 32
prog.append(("BEQ x1,x7,EXIT",  None))               # 32: placeholder, patched below
prog.append(("ADD x13,x12,x1",  add(13, 12, 1)))     # 36: data_addr = data_base + i
prog.append(("LW x8,0(x13)",    lw(8, 13, 0)))       # 40: x8 = dmem[data_addr]  (data value)
prog.append(("ADD x15,x14,x1",  add(15, 14, 1)))     # 44: nvm_addr = nvm_base + i
prog.append(("LW x9,0(x15)",    lw(9, 15, 0)))       # 48: x9 = nvm weight[i]
prog.append(("SW x8,0(x16)",    sw(8, 16, 0)))       # 52: MMU_D = x8  (latch data operand)
prog.append(("SW x9,0(x17)",    sw(9, 17, 0)))       # 56: MMU_W = x9  (latch weight + trigger compute, blocks until done)
prog.append(("LW x10,0(x18)",   lw(10, 18, 0)))      # 60: x10 = MMU result
prog.append(("ADD x6,x6,x10",   add(6, 6, 10)))      # 64: sum += result
prog.append(("ADDI x1,x1,1",    addi(1, 1, 1)))      # 68: i++
prog.append(("JAL x0,LOOP",     None))               # 72: placeholder, patched below
# EXIT at byte 76
prog.append(("JAL x0,0 (EXIT)", jal(0, 0)))          # 76: self-park

LOOP_ADDR = 32
EXIT_ADDR = 76
BEQ_ADDR  = 32
JAL_ADDR  = 72

beq_instr = beq(1, 7, EXIT_ADDR - BEQ_ADDR)
jal_instr = jal(0, LOOP_ADDR - JAL_ADDR)

prog[8] = (prog[8][0], beq_instr)
prog[18] = (prog[18][0], jal_instr)

print("Program (word index : byte addr : mnemonic : hex):")
for i, (mnem, val) in enumerate(prog):
    print(f"  imem[{i}] = 32'h{val:08X};  // addr={i*4:3d}  {mnem}")
