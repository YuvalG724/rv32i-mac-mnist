// Immediate generator. ins is instr[31:7] (the opcode bits are not needed).
`include "defs.vh"
module immgen (
    input  wire [31:7] ins,
    input  wire [2:0]  sel,
    output reg  [31:0] imm
);
    always @(*) begin
        case (sel)
            `IMM_I:  imm = {{20{ins[31]}}, ins[31:20]};
            `IMM_S:  imm = {{20{ins[31]}}, ins[31:25], ins[11:7]};
            `IMM_B:  imm = {{19{ins[31]}}, ins[31], ins[7], ins[30:25], ins[11:8], 1'b0};
            `IMM_U:  imm = {ins[31:12], 12'd0};
            `IMM_J:  imm = {{11{ins[31]}}, ins[31], ins[19:12], ins[20], ins[30:21], 1'b0};
            default: imm = 32'd0;
        endcase
    end
endmodule
