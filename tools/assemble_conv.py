#!/usr/bin/env python3
"""
assemble_conv.py  --  assembler + program for Stage C (window / stride / channels on the core).

Usage:
    python3 tools/assemble_conv.py            # prints the program
    python3 tools/assemble_conv.py --verilog  # prints imem[...] lines for a testbench
    python3 tools/assemble_conv.py --selftest # checks the encoder against known Stage B words

The program is the same loop structure as the C model (c_model/conv_test.c):
    for each output row, for each output column:
        sum = 0
        for each channel, for each window row, for each window column:
            d = data[...]  w = weight[...]
            write d to MMU_D (110), write w to MMU_W (111, starts multiply), read MMU_RESULT (112)
            sum += result                       <- the core keeps the accumulator
        store sum to the output area
The core has no multiply instruction, so every address is built with ADD / ADDI only.

Memory map used by the program (all inside the existing address map):
    90..95   parameters written by the testbench: H, W, win_h, win_w, stride, channels
    0..69    input data, channel by channel: data[c*H*W + r*W + col]
    70..89   output values (one per window position, row by row)
    100..109 weights in the ROM: weights[c*win_h*win_w + wr*win_w + wc]  (so at most 10 weights)
    110..112 MMU: D, W (+start), RESULT
"""
import sys

# ---------------- instruction encoders (RV32I) ----------------
def _r(f7, rs2, rs1, f3, rd, op): return (f7<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|(rd<<7)|op
def addi(rd, rs1, imm): return ((imm & 0xFFF)<<20)|(rs1<<15)|(0<<12)|(rd<<7)|0x13
def add(rd, rs1, rs2):  return _r(0x00, rs2, rs1, 0, rd, 0x33)
def sub(rd, rs1, rs2):  return _r(0x20, rs2, rs1, 0, rd, 0x33)
def slt(rd, rs1, rs2):  return _r(0x00, rs2, rs1, 2, rd, 0x33)
def lw(rd, rs1, imm):   return ((imm & 0xFFF)<<20)|(rs1<<15)|(2<<12)|(rd<<7)|0x03
def sw(rs2, rs1, imm):
    i = imm & 0xFFF
    return ((i>>5)<<25)|(rs2<<20)|(rs1<<15)|(2<<12)|((i&0x1F)<<7)|0x23
def _b(f3, rs1, rs2, off):
    i = off & 0x1FFF
    return (((i>>12)&1)<<31)|(((i>>5)&0x3F)<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|(((i>>1)&0xF)<<8)|(((i>>11)&1)<<7)|0x63
def beq(rs1, rs2, off): return _b(0, rs1, rs2, off)
def bne(rs1, rs2, off): return _b(1, rs1, rs2, off)
def jal(rd, off):
    i = off & 0x1FFFFF
    return (((i>>20)&1)<<31)|(((i>>1)&0x3FF)<<21)|(((i>>11)&1)<<20)|(((i>>12)&0xFF)<<12)|(rd<<7)|0x6F

# ---------------- tiny two-pass assembler ----------------
def reg(s): return int(s.strip().lstrip('x'))
def assemble(lines):
    items, labels, pc = [], {}, 0
    for ln in lines:
        t = ln.split('#')[0].strip()
        if not t: continue
        if t.endswith(':'): labels[t[:-1]] = pc; continue
        items.append((pc, t, ln.split('#')[1].strip() if '#' in ln else '')); pc += 4
    words = []
    for pc, t, cm in items:
        op, _, rest = t.partition(' ')
        a = [x.strip() for x in rest.split(',')] if rest else []
        if op == 'addi': w = addi(reg(a[0]), reg(a[1]), int(a[2]))
        elif op == 'add': w = add(reg(a[0]), reg(a[1]), reg(a[2]))
        elif op == 'sub': w = sub(reg(a[0]), reg(a[1]), reg(a[2]))
        elif op == 'slt': w = slt(reg(a[0]), reg(a[1]), reg(a[2]))
        elif op == 'lw':  # lw rd, imm(rs1)
            imm, r1 = a[1].split('('); w = lw(reg(a[0]), reg(r1.rstrip(')')), int(imm or 0))
        elif op == 'sw':
            imm, r1 = a[1].split('('); w = sw(reg(a[0]), reg(r1.rstrip(')')), int(imm or 0))
        elif op == 'beq': w = beq(reg(a[0]), reg(a[1]), labels[a[2]] - pc)
        elif op == 'bne': w = bne(reg(a[0]), reg(a[1]), labels[a[2]] - pc)
        elif op == 'jal': w = jal(reg(a[0]), labels[a[1]] - pc if a[1] in labels else int(a[1]))
        else: raise SystemExit("unknown instruction: " + t)
        words.append((pc, w, t))
    return words, labels

PROGRAM = """
# ---- load the six parameters (written by the testbench into DRAM 90..95) ----
  lw   x1, 90(x0)      # H  = image height
  lw   x2, 91(x0)      # W  = image width
  lw   x3, 92(x0)      # WH = window height
  lw   x4, 93(x0)      # WW = window width
  lw   x5, 94(x0)      # S  = stride
  lw   x6, 95(x0)      # C  = channels
# ---- constants ----
  addi x24, x0, 110    # MMU_D
  addi x25, x0, 111    # MMU_W (writing here starts the multiply)
  addi x26, x0, 112    # MMU_RESULT
# ---- OH = number of window positions down: count while window still fits ----
  addi x7, x0, 0
  add  x30, x3, x0     # t = WH (bottom edge of the first window)
OHL:
  slt  x31, x1, x30    # 1 if H < t (window no longer fits)
  bne  x31, x0, OHD
  addi x7, x7, 1
  add  x30, x30, x5    # t += S
  jal  x0, OHL
OHD:
# ---- OW = number of window positions across ----
  addi x8, x0, 0
  add  x30, x4, x0     # t = WW
OWL:
  slt  x31, x2, x30    # 1 if W < t
  bne  x31, x0, OWD
  addi x8, x8, 1
  add  x30, x30, x5
  jal  x0, OWL
OWD:
# ---- HW = H*W by repeated addition ----
  addi x9, x0, 0
  add  x30, x1, x0
HWL:
  add  x9, x9, x2
  addi x30, x30, -1
  bne  x30, x0, HWL
# ---- SWR = S*W by repeated addition (how far the window moves down per output row) ----
  addi x10, x0, 0
  add  x30, x5, x0
SWL:
  add  x10, x10, x2
  addi x30, x30, -1
  bne  x30, x0, SWL
# ---- main loops ----
  addi x23, x0, 70     # output pointer
  addi x12, x0, 0      # row pointer (data index of the window's top-left corner)
  add  x11, x7, x0     # output rows left
ROW:
  beq  x11, x0, EXIT
  add  x14, x12, x0    # column pointer starts at the row pointer
  add  x13, x8, x0     # output columns left
COL:
  beq  x13, x0, ROWNEXT
  addi x15, x0, 0      # sum = 0
  addi x22, x0, 100    # weight address restarts at the ROM start
  add  x17, x14, x0    # channel pointer = window corner in channel 0
  add  x16, x6, x0     # channels left
CH:
  beq  x16, x0, CHDONE
  add  x19, x17, x0    # row pointer inside the window
  add  x18, x3, x0     # window rows left
WR:
  beq  x18, x0, WRDONE
  add  x21, x19, x0    # data pointer
  add  x20, x4, x0     # window columns left
WC:
  beq  x20, x0, WCDONE
  lw   x27, 0(x21)     # data value  (cache / DRAM)
  lw   x28, 0(x22)     # weight      (ROM)
  sw   x27, 0(x24)     # MMU D
  sw   x28, 0(x25)     # MMU W, starts multiply, waits for done
  lw   x29, 0(x26)     # MMU result
  add  x15, x15, x29   # sum += result  (the core accumulates)
  addi x21, x21, 1     # next data column
  addi x22, x22, 1     # next weight
  addi x20, x20, -1
  jal  x0, WC
WCDONE:
  add  x19, x19, x2    # next window row: add W
  addi x18, x18, -1
  jal  x0, WR
WRDONE:
  add  x17, x17, x9    # next channel: add H*W
  addi x16, x16, -1
  jal  x0, CH
CHDONE:
  sw   x15, 0(x23)     # store the output value
  addi x23, x23, 1
  add  x14, x14, x5    # move window right by the stride
  addi x13, x13, -1
  jal  x0, COL
ROWNEXT:
  add  x12, x12, x10   # move window down by stride rows
  addi x11, x11, -1
  jal  x0, ROW
EXIT:
  jal  x0, 0           # park here
""".splitlines()

def selftest():
    # words taken from the verified Stage B program (see tb/stage_b_integration_tb.v)
    known = [(addi(1,0,0),0x00000093),(addi(12,0,5),0x00500613),(addi(14,0,100),0x06400713),
             (add(13,12,1),0x001606B3),(lw(8,13,0),0x0006A403),(sw(8,16,0),0x00882023),
             (sw(9,17,0),0x0098A023),(add(6,6,10),0x00A30333),(beq(1,7,76-32),0x02708663),
             (jal(0,32-72),0xFD9FF06F),(jal(0,0),0x0000006F)]
    bad = [(hex(a),hex(b)) for a,b in known if a != b]
    print("encoder self-test:", "OK (11 known Stage B words match)" if not bad else "MISMATCH %s" % bad)
    return not bad

if __name__ == '__main__':
    if '--selftest' in sys.argv: sys.exit(0 if selftest() else 1)
    words, labels = assemble(PROGRAM)
    if '--verilog' in sys.argv:
        print("    localparam EXIT_PC = %d;" % labels['EXIT'])
        for i, (pc, w, t) in enumerate(words):
            print("        core.imem[%d] = 32'h%08X; // %s" % (i, w, t))
    else:
        print("%d instructions, EXIT at byte %d" % (len(words), labels['EXIT']))
        for i, (pc, w, t) in enumerate(words): print("  imem[%2d] = 32'h%08X;  // pc=%3d  %s" % (i, w, pc, t))
