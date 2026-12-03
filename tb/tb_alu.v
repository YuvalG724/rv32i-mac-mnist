// ALU unit test: directed corner pairs and random vectors for every op,
// checked against an independently written reference.
`include "defs.vh"
`include "tb_common.vh"
module tb_alu;
    reg  [31:0] a, b;
    reg  [3:0]  op;
    wire [31:0] y;
    alu dut (.a(a), .b(b), .op(op), .y(y));

    integer errors, checks, i, j, k, seed;
    reg [31:0] corner [0:11];
    reg [3:0]  ops    [0:9];

    // Reference: shifts by repeated single-bit shifts, compares by sign-bit rules.
    function [31:0] alu_ref;
        input [3:0]  o;
        input [31:0] x;
        input [31:0] z;
        integer n, s;
        reg [31:0] t;
        begin
            s = z[4:0];
            case (o)
                `ALU_ADD:  alu_ref = x + z;
                `ALU_SUB:  alu_ref = x + (~z) + 32'd1;
                `ALU_SLL:  begin t = x; for (n = 0; n < s; n = n + 1) t = {t[30:0], 1'b0}; alu_ref = t; end
                `ALU_SRL:  begin t = x; for (n = 0; n < s; n = n + 1) t = {1'b0, t[31:1]}; alu_ref = t; end
                `ALU_SRA:  begin t = x; for (n = 0; n < s; n = n + 1) t = {t[31], t[31:1]}; alu_ref = t; end
                `ALU_SLT:  alu_ref = (x[31] != z[31]) ? {31'd0, x[31]} : {31'd0, (x < z)};
                `ALU_SLTU: alu_ref = {31'd0, (x < z)};
                `ALU_XOR:  alu_ref = (x | z) & ~(x & z);
                `ALU_OR:   alu_ref = ~(~x & ~z);
                `ALU_AND:  alu_ref = ~(~x | ~z);
                default:   alu_ref = 32'hxxxxxxxx;
            endcase
        end
    endfunction

    task check;
        begin
            #1;
            `CHECK32("alu", y, alu_ref(op, a, b))
        end
    endtask

    initial begin
        errors = 0; checks = 0; seed = 32'h1234;
        corner[0] = 32'h00000000; corner[1]  = 32'h00000001; corner[2]  = 32'hffffffff;
        corner[3] = 32'h80000000; corner[4]  = 32'h7fffffff; corner[5]  = 32'h12345678;
        corner[6] = 32'h0000001f; corner[7]  = 32'h00000020; corner[8]  = 32'h00000021;
        corner[9] = 32'hffffffe1; corner[10] = 32'hfffffffe; corner[11] = 32'h81234567;
        ops[0] = `ALU_ADD; ops[1] = `ALU_SUB; ops[2] = `ALU_SLL;  ops[3] = `ALU_SLT;
        ops[4] = `ALU_SLTU; ops[5] = `ALU_XOR; ops[6] = `ALU_SRL; ops[7] = `ALU_SRA;
        ops[8] = `ALU_OR;  ops[9] = `ALU_AND;

        for (k = 0; k < 10; k = k + 1) begin
            op = ops[k];
            for (i = 0; i < 12; i = i + 1)
                for (j = 0; j < 12; j = j + 1) begin
                    a = corner[i]; b = corner[j]; check;
                end
            for (i = 0; i < 32; i = i + 1) begin   // every shift amount
                a = 32'h80000001; b = i; check;
                a = 32'h7ffffffe; b = i | 32'hffffffe0; check;   // upper bits ignored
            end
            for (i = 0; i < 5000; i = i + 1) begin
                a = $random(seed); b = $random(seed); check;
            end
        end

        // A few hand-computed values, independent of the reference function.
        op = `ALU_SRA;  a = 32'h80000000; b = 31; #1 `CHECK32("sra31", y, 32'hffffffff)
        op = `ALU_SRL;  a = 32'h80000000; b = 31; #1 `CHECK32("srl31", y, 32'h00000001)
        op = `ALU_SLT;  a = 32'hffffffff; b = 1;  #1 `CHECK32("slt-1<1", y, 32'h1)
        op = `ALU_SLTU; a = 32'hffffffff; b = 1;  #1 `CHECK32("sltu", y, 32'h0)
        op = `ALU_SUB;  a = 32'h0;        b = 1;  #1 `CHECK32("sub", y, 32'hffffffff)
        op = `ALU_SLL;  a = 32'h1;        b = 32; #1 `CHECK32("sll32", y, 32'h1)

        `FINISH("tb_alu")
    end
endmodule
