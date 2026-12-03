// Shared constants for the RV32I core.
`ifndef DEFS_VH
`define DEFS_VH

// Major opcodes (instr[6:0])
`define OP_LUI     7'b0110111
`define OP_AUIPC   7'b0010111
`define OP_JAL     7'b1101111
`define OP_JALR    7'b1100111
`define OP_BRANCH  7'b1100011
`define OP_LOAD    7'b0000011
`define OP_STORE   7'b0100011
`define OP_OPIMM   7'b0010011
`define OP_OP      7'b0110011
`define OP_MISCMEM 7'b0001111
`define OP_SYSTEM  7'b1110011
`define OP_CUSTOM0 7'b0001011

// ALU operations: encoding is {funct7[5], funct3} of the R-type instruction
`define ALU_ADD  4'b0000
`define ALU_SUB  4'b1000
`define ALU_SLL  4'b0001
`define ALU_SLT  4'b0010
`define ALU_SLTU 4'b0011
`define ALU_XOR  4'b0100
`define ALU_SRL  4'b0101
`define ALU_SRA  4'b1101
`define ALU_OR   4'b0110
`define ALU_AND  4'b0111

// Immediate formats
`define IMM_I 3'd0
`define IMM_S 3'd1
`define IMM_B 3'd2
`define IMM_U 3'd3
`define IMM_J 3'd4

// ALU operand A select
`define ASEL_RS1  2'd0
`define ASEL_PC   2'd1
`define ASEL_ZERO 2'd2

// Trap causes (diagnostic only; there are no CSRs)
`define TRAP_NONE      4'd0
`define TRAP_ILLEGAL   4'd1
`define TRAP_ECALL     4'd2
`define TRAP_EBREAK    4'd3
`define TRAP_MIS_LOAD  4'd4
`define TRAP_MIS_STORE 4'd5
`define TRAP_MIS_PC    4'd6

// MMIO
`define MMIO_BASE_HI 28'h1000000   // addr[31:4] for 0x1000_0000..0x1000_000F

`endif
