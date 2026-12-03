// Immediate generator unit test: known encodings (from the RISC-V spec /
// GNU as) plus random instructions against an arithmetic reference.
`include "defs.vh"
`include "tb_common.vh"
module tb_immgen;
    reg  [31:0] instr;
    reg  [2:0]  sel;
    wire [31:0] imm;
    immgen dut (.ins(instr[31:7]), .sel(sel), .imm(imm));

    integer errors, checks, i, seed;

    // Reference via signed arithmetic shifts rather than concatenation.
    function [31:0] imm_ref;
        input [2:0]  s;
        input [31:0] x;
        reg signed [31:0] sx;
        reg [31:0] raw;
        begin
            sx = x;
            case (s)
                `IMM_I: imm_ref = sx >>> 20;
                `IMM_S: begin
                    sx = sx >>> 25;   // own statement: keeps the shift arithmetic
                    imm_ref = (sx << 5) | ((x >> 7) & 32'h1f);
                end
                `IMM_B: begin
                    raw = (((x >> 31) & 1) << 12) | (((x >> 7) & 1) << 11) |
                          (((x >> 25) & 32'h3f) << 5) | (((x >> 8) & 32'hf) << 1);
                    imm_ref = raw[12] ? (raw | 32'hffffe000) : raw;
                end
                `IMM_U: imm_ref = x & 32'hfffff000;
                `IMM_J: begin
                    raw = (((x >> 31) & 1) << 20) | (((x >> 12) & 32'hff) << 12) |
                          (((x >> 20) & 1) << 11) | (((x >> 21) & 32'h3ff) << 1);
                    imm_ref = raw[20] ? (raw | 32'hffe00000) : raw;
                end
                default: imm_ref = 32'd0;
            endcase
        end
    endfunction

    task known;
        input [31:0] ins;
        input [2:0]  s;
        input [31:0] exp;
        begin
            instr = ins; sel = s; #1;
            `CHECK32("known", imm, exp)
        end
    endtask

    initial begin
        errors = 0; checks = 0; seed = 99;
        known(32'hfff00093, `IMM_I, 32'hffffffff);  // addi ra, zero, -1
        known(32'h7ff00093, `IMM_I, 32'h000007ff);  // addi ra, zero, 2047
        known(32'h80000093, `IMM_I, 32'hfffff800);  // addi ra, zero, -2048
        known(32'hfe112e23, `IMM_S, 32'hfffffffc);  // sw ra, -4(sp)
        known(32'h00112623, `IMM_S, 32'h0000000c);  // sw ra, 12(sp)
        known(32'hfe000ee3, `IMM_B, 32'hfffffffc);  // beq zero, zero, -4
        known(32'h00000463, `IMM_B, 32'h00000008);  // beq zero, zero, +8
        known(32'h80000537, `IMM_U, 32'h80000000);  // lui a0, 0x80000
        known(32'hffdff06f, `IMM_J, 32'hfffffffc);  // jal zero, -4
        known(32'h0080006f, `IMM_J, 32'h00000008);  // jal zero, +8

        for (i = 0; i < 20000; i = i + 1) begin
            instr = $random(seed);
            sel = i % 5;
            #1;
            `CHECK32("random", imm, imm_ref(sel, instr))
        end
        `FINISH("tb_immgen")
    end
endmodule
