// Instruction decoder for RV32I. Purely combinational.
// legal = 0 for any encoding outside RV32I (the CPU traps on it).
// ecall/ebreak are reported as legal with their own flags; the CPU traps on them.
// custom-0 (opcode 0x0B) carries the MAC instructions (funct7 = 0):
//   funct3 000 mac.clr, 001 mac4 rs1,rs2, 010 mac.rd rd, 011 mac1 rs1,rs2
`include "defs.vh"
module decoder #(
    parameter HAS_MAC = 1   // 0: custom-0 is illegal (CPU without the MAC unit)
) (
    input  wire [31:0] instr,
    output reg         legal,
    output reg         is_ecall,
    output reg         is_ebreak,
    output reg  [3:0]  alu_op,
    output reg  [1:0]  a_sel,
    output reg         b_imm,     // 1: ALU operand B = immediate, 0: rs2
    output reg  [2:0]  imm_sel,
    output reg         reg_we,    // write rd in EXEC (loads write in LOADWB)
    output reg         wb_pc4,    // 1: rd = pc + 4 (jal/jalr), 0: rd = ALU result
    output reg         is_load,
    output reg         is_store,
    output reg         is_branch,
    output reg         is_jal,
    output reg         is_jalr,
    output reg         is_mac,    // custom-0 MAC instruction; op = funct3[1:0]
    output reg         wb_mac     // 1: rd = MAC accumulator (mac.rd)
);
    wire [4:0] rd  = instr[11:7];
    wire [4:0] rs1 = instr[19:15];
    wire [4:0] rs2 = instr[24:20];
    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    always @(*) begin
        legal     = 1'b0;
        is_ecall  = 1'b0;
        is_ebreak = 1'b0;
        alu_op    = `ALU_ADD;
        a_sel     = `ASEL_RS1;
        b_imm     = 1'b1;
        imm_sel   = `IMM_I;
        reg_we    = 1'b0;
        wb_pc4    = 1'b0;
        is_load   = 1'b0;
        is_store  = 1'b0;
        is_branch = 1'b0;
        is_jal    = 1'b0;
        is_jalr   = 1'b0;
        is_mac    = 1'b0;
        wb_mac    = 1'b0;

        case (opcode)
            `OP_LUI: begin
                legal   = 1'b1;
                a_sel   = `ASEL_ZERO;
                imm_sel = `IMM_U;
                reg_we  = 1'b1;
            end
            `OP_AUIPC: begin
                legal   = 1'b1;
                a_sel   = `ASEL_PC;
                imm_sel = `IMM_U;
                reg_we  = 1'b1;
            end
            `OP_JAL: begin
                legal   = 1'b1;
                imm_sel = `IMM_J;
                reg_we  = 1'b1;
                wb_pc4  = 1'b1;
                is_jal  = 1'b1;
            end
            `OP_JALR: begin
                legal   = (funct3 == 3'b000);
                imm_sel = `IMM_I;
                reg_we  = 1'b1;
                wb_pc4  = 1'b1;
                is_jalr = 1'b1;
            end
            `OP_BRANCH: begin
                legal     = (funct3 != 3'b010) && (funct3 != 3'b011);
                imm_sel   = `IMM_B;
                b_imm     = 1'b0;
                is_branch = 1'b1;
            end
            `OP_LOAD: begin
                legal   = (funct3 == 3'b000) || (funct3 == 3'b001) || (funct3 == 3'b010) ||
                          (funct3 == 3'b100) || (funct3 == 3'b101);
                imm_sel = `IMM_I;
                is_load = 1'b1;
            end
            `OP_STORE: begin
                legal    = (funct3 == 3'b000) || (funct3 == 3'b001) || (funct3 == 3'b010);
                imm_sel  = `IMM_S;
                is_store = 1'b1;
            end
            `OP_OPIMM: begin
                imm_sel = `IMM_I;
                reg_we  = 1'b1;
                case (funct3)
                    3'b001: begin  // slli
                        legal  = (funct7 == 7'b0000000);
                        alu_op = `ALU_SLL;
                    end
                    3'b101: begin  // srli / srai
                        legal  = (funct7 == 7'b0000000) || (funct7 == 7'b0100000);
                        alu_op = {instr[30], 3'b101};
                    end
                    default: begin // addi slti sltiu xori ori andi (no subi)
                        legal  = 1'b1;
                        alu_op = {1'b0, funct3};
                    end
                endcase
            end
            `OP_OP: begin
                legal  = (funct7 == 7'b0000000) ||
                         ((funct7 == 7'b0100000) && ((funct3 == 3'b000) || (funct3 == 3'b101)));
                b_imm  = 1'b0;
                reg_we = 1'b1;
                alu_op = {instr[30], funct3};
            end
            `OP_MISCMEM: begin  // fence, fence.i: no-ops
                legal = (funct3 == 3'b000) || (funct3 == 3'b001);
            end
            `OP_SYSTEM: begin
                is_ecall  = (instr == 32'h00000073);
                is_ebreak = (instr == 32'h00100073);
                legal     = is_ecall || is_ebreak;
            end
            `OP_CUSTOM0: if (HAS_MAC != 0) begin  // MAC unit; unused fields must be x0
                is_mac = 1'b1;
                b_imm  = 1'b0;
                case (funct3)
                    3'b000:  legal = (funct7 == 7'd0) && (rd == 5'd0) && (rs1 == 5'd0) && (rs2 == 5'd0); // mac.clr
                    3'b001:  legal = (funct7 == 7'd0) && (rd == 5'd0);                                  // mac4
                    3'b010: begin                                                                        // mac.rd
                        legal  = (funct7 == 7'd0) && (rs1 == 5'd0) && (rs2 == 5'd0);
                        reg_we = 1'b1;
                        wb_mac = 1'b1;
                    end
                    3'b011:  legal = (funct7 == 7'd0) && (rd == 5'd0);                                  // mac1
                    default: legal = 1'b0;
                endcase
            end
            default: legal = 1'b0;
        endcase

        // Never let side effects leak from an illegal encoding.
        if (!legal) begin
            is_mac    = 1'b0;
            wb_mac    = 1'b0;
            reg_we    = 1'b0;
            is_load   = 1'b0;
            is_store  = 1'b0;
            is_branch = 1'b0;
            is_jal    = 1'b0;
            is_jalr   = 1'b0;
        end
    end
endmodule
