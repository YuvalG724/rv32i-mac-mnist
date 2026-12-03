// Branch unit test: all six conditions on corner and random operands,
// against a reference that uses sign-bit reasoning for signed compares.
`include "tb_common.vh"
module tb_branch_unit;
    reg  [31:0] a, b;
    reg  [2:0]  f3;
    wire        taken;
    branch_unit dut (.a(a), .b(b), .funct3(f3), .taken(taken));

    integer errors, checks, i, j, k, seed;
    reg [31:0] corner [0:6];

    function br_ref;
        input [2:0]  f;
        input [31:0] x;
        input [31:0] z;
        reg lt;
        begin
            lt = (x[31] != z[31]) ? x[31] : (x < z);
            case (f)
                3'b000: br_ref = (x == z);
                3'b001: br_ref = (x != z);
                3'b100: br_ref = lt;
                3'b101: br_ref = !lt;
                3'b110: br_ref = (x < z);
                3'b111: br_ref = !(x < z);
                default: br_ref = 1'b0;
            endcase
        end
    endfunction

    task check;
        begin
            #1;
            `CHECK32("branch", {31'd0, taken}, {31'd0, br_ref(f3, a, b)})
        end
    endtask

    initial begin
        errors = 0; checks = 0; seed = 5;
        corner[0] = 0; corner[1] = 1; corner[2] = 32'hffffffff; corner[3] = 32'h80000000;
        corner[4] = 32'h7fffffff; corner[5] = 32'hfffffffe; corner[6] = 32'h00000002;
        for (k = 0; k < 8; k = k + 1) begin
            if (k != 2 && k != 3) begin
                f3 = k;
                for (i = 0; i < 7; i = i + 1)
                    for (j = 0; j < 7; j = j + 1) begin a = corner[i]; b = corner[j]; check; end
                for (i = 0; i < 3000; i = i + 1) begin
                    a = $random(seed);
                    b = (i % 4 == 0) ? a : $random(seed);
                    check;
                end
            end
        end
        // Hand-checked: signed and unsigned disagree
        f3 = 3'b100; a = 32'hffffffff; b = 1; #1 `CHECK32("blt -1<1", {31'd0, taken}, 32'd1)
        f3 = 3'b110; a = 32'hffffffff; b = 1; #1 `CHECK32("bltu", {31'd0, taken}, 32'd0)
        // Undefined funct3 never takes
        f3 = 3'b010; a = 0; b = 0; #1 `CHECK32("f3=010", {31'd0, taken}, 32'd0)
        f3 = 3'b011; a = 0; b = 1; #1 `CHECK32("f3=011", {31'd0, taken}, 32'd0)
        `FINISH("tb_branch_unit")
    end
endmodule
