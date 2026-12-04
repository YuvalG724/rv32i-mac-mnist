// MAC unit test: randomised op sequences against an independent reference
// (32-bit products of explicitly sign-extended bytes), directed
// corners (-128 * -128, 127 * -128, mixed signs), en = 0 holds the
// accumulator, and wrap-around in both directions.
`include "tb_common.vh"
module tb_mac;
    reg         clk = 0, rst = 1, en = 0;
    reg  [1:0]  op;
    reg  [31:0] a, b;
    wire [31:0] acc;
    mac dut (.clk(clk), .rst(rst), .en(en), .op(op), .a(a), .b(b), .acc(acc));

    always #5 clk = ~clk;

    integer errors, checks, i, k, seed, n_ops;
    reg [31:0] model;
    reg [31:0] byte_vals [0:7];

    // signed byte -> 32-bit, by explicit sign test
    function [31:0] sx8;
        input [7:0] v;
        sx8 = v[7] ? (32'hffffff00 | v) : {24'd0, v};
    endfunction

    // product of two signed bytes, computed as a 32-bit multiply of the
    // sign-extended values (the RTL uses 8x8 signed multipliers)
    function [31:0] mul8;
        input [7:0] x;
        input [7:0] y;
        mul8 = sx8(x) * sx8(y);
    endfunction

    task step;  // apply one op for one cycle and update the model
        input [1:0]  o;
        input [31:0] x;
        input [31:0] y;
        input        e;
        begin
            @(negedge clk);
            op = o; a = x; b = y; en = e;
            if (e) begin
                case (o)
                    2'b00: model = 0;
                    2'b01: model = model + mul8(x[7:0], y[7:0]) + mul8(x[15:8], y[15:8]) +
                                   mul8(x[23:16], y[23:16]) + mul8(x[31:24], y[31:24]);
                    2'b11: model = model + mul8(x[7:0], y[7:0]);
                    default: ;
                endcase
            end
            @(posedge clk); #1;
            n_ops = n_ops + 1;
            `CHECK32("acc", acc, model)
        end
    endtask

    function [31:0] rnd_word;  // random word biased towards byte corner values
        input integer dummy;
        integer l;
        reg [31:0] w;
        begin
            w = $random(seed);
            for (l = 0; l < 4; l = l + 1)
                if (($random(seed) & 3) == 0) w[8*l +: 8] = byte_vals[$random(seed) & 7];
            rnd_word = w;
        end
    endfunction

    initial begin
        errors = 0; checks = 0; seed = 77; n_ops = 0; model = 0;
        byte_vals[0] = 8'h80; byte_vals[1] = 8'h7f; byte_vals[2] = 8'hff; byte_vals[3] = 8'h00;
        byte_vals[4] = 8'h01; byte_vals[5] = 8'h81; byte_vals[6] = 8'hfe; byte_vals[7] = 8'h40;
        op = 0; a = 0; b = 0;
        repeat (2) @(posedge clk);
        @(negedge clk) rst = 0;
        #1 `CHECK32("acc after reset", acc, 32'd0)

        // Hand-computed directed cases
        step(2'b11, 32'h00000080, 32'h00000080, 1);   `CHECK32("mac1 -128*-128", acc, 32'd16384)
        step(2'b00, 32'hffffffff, 32'hffffffff, 1);   `CHECK32("clr", acc, 32'd0)
        step(2'b11, 32'h0000007f, 32'h00000080, 1);   `CHECK32("mac1 127*-128", acc, 32'hffffc080)  // -16256
        step(2'b11, 32'hdeadbe03, 32'h123456fd, 1);   `CHECK32("mac1 low bytes only", acc, 32'hffffc077) // + 3*-3
        step(2'b00, 0, 0, 1);
        step(2'b01, 32'h80808080, 32'h80808080, 1);   `CHECK32("mac4 4*(-128*-128)", acc, 32'd65536)
        step(2'b01, 32'h7f7f7f7f, 32'h80808080, 1);   `CHECK32("mac4 4*(127*-128)", acc, 32'd512)   // 65536 - 65024
        step(2'b01, 32'h01ff7f80, 32'hff01807f, 1);   // -1 + -1 + -16256 + -16256 = -32514
        `CHECK32("mac4 mixed signs", acc, 32'd512 - 32'd32514)
        step(2'b10, 32'h12345678, 32'h9abcdef0, 1);   `CHECK32("mac.rd leaves acc", acc, 32'd512 - 32'd32514)
        step(2'b01, 32'h80808080, 32'h80808080, 0);   `CHECK32("en=0 holds", acc, 32'd512 - 32'd32514)
        step(2'b00, 0, 0, 0);                         `CHECK32("en=0 clr ignored", acc, 32'd512 - 32'd32514)

        // Positive wrap: 32768 x 65536 = 2^31 -> 0x80000000
        step(2'b00, 0, 0, 1);
        for (i = 0; i < 32768; i = i + 1) step(2'b01, 32'h80808080, 32'h80808080, 1);
        `CHECK32("wrap to INT_MIN", acc, 32'h80000000)
        step(2'b01, 32'h80808080, 32'h80808080, 1);
        `CHECK32("past wrap", acc, 32'h80010000)
        // Negative wrap from 0: mac1 -16256 repeatedly; 132104 x -16256 < -2^31
        step(2'b00, 0, 0, 1);
        for (i = 0; i < 132200; i = i + 1) step(2'b11, 32'h7f, 32'h80, 1);
        `CHECK32("negative wrap", acc, 32'd0 - 32'd16256 * 32'd132200)

        // Random sequences: runs of back-to-back accumulates with occasional clr/rd/en=0
        step(2'b00, 0, 0, 1);
        for (i = 0; i < 40000; i = i + 1) begin
            k = $random(seed) & 31;
            if (k == 0)      step(2'b00, rnd_word(0), rnd_word(0), 1);
            else if (k == 1) step(2'b10, rnd_word(0), rnd_word(0), 1);
            else if (k == 2) step($random(seed), rnd_word(0), rnd_word(0), 0);
            else if (k < 17) step(2'b01, rnd_word(0), rnd_word(0), 1);
            else             step(2'b11, rnd_word(0), rnd_word(0), 1);
        end
        $display("mac ops applied: %0d", n_ops);
        `FINISH("tb_mac")
    end
endmodule
