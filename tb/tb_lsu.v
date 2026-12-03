// Load/store alignment unit test: exhaustive over size/funct3 and offset,
// with random data, against byte-lane loop references.
`include "tb_common.vh"
module tb_lsu;
    // store side
    reg  [1:0]  size, off;
    reg  [31:0] data;
    wire [31:0] wdata;
    wire [3:0]  be;
    wire        mis;
    lsu_store u_st (.size(size), .off(off), .data(data), .wdata(wdata), .be(be), .misaligned(mis));

    // load side
    reg  [31:0] rdata;
    reg  [1:0]  loff;
    reg  [2:0]  f3;
    wire [31:0] ly;
    lsu_load u_ld (.rdata(rdata), .off(loff), .funct3(f3), .y(ly));

    integer errors, checks, i, s, o, lane, seed, nbytes;
    reg [3:0]  exp_be;
    reg [31:0] exp_val;
    reg        exp_mis;

    initial begin
        errors = 0; checks = 0; seed = 11;

        // ---------------- store ----------------
        for (i = 0; i < 200; i = i + 1) begin
            data = $random(seed);
            for (s = 0; s < 3; s = s + 1) begin
                for (o = 0; o < 4; o = o + 1) begin
                    size = s; off = o; #1;
                    nbytes  = 1 << s;
                    exp_mis = (o % nbytes) != 0;
                    `CHECK32("st mis", {31'd0, mis}, {31'd0, exp_mis})
                    if (!exp_mis) begin
                        exp_be = 4'b0000;
                        for (lane = 0; lane < 4; lane = lane + 1)
                            if (lane >= o && lane < o + nbytes) exp_be[lane] = 1'b1;
                        `CHECK32("st be", {28'd0, be}, {28'd0, exp_be})
                        // The enabled lanes must carry the low bytes of data, in order.
                        for (lane = 0; lane < 4; lane = lane + 1)
                            if (exp_be[lane])
                                `CHECK32("st lane", {24'd0, wdata[lane*8 +: 8]},
                                         {24'd0, data[(lane - o)*8 +: 8]})
                    end
                end
            end
        end

        // ---------------- load ----------------
        for (i = 0; i < 200; i = i + 1) begin
            rdata = (i == 0) ? 32'h8a7b6c5d : (i == 1) ? 32'h7f80ff01 : $random(seed);
            for (o = 0; o < 4; o = o + 1) begin
                loff = o;
                // lb / lbu
                f3 = 3'b000; #1;
                exp_val = (rdata >> (o * 8)) & 32'hff;
                if (exp_val[7]) exp_val = exp_val | 32'hffffff00;
                `CHECK32("lb", ly, exp_val)
                f3 = 3'b100; #1;
                `CHECK32("lbu", ly, (rdata >> (o * 8)) & 32'hff)
                if (o % 2 == 0) begin
                    f3 = 3'b001; #1;
                    exp_val = (rdata >> (o * 8)) & 32'hffff;
                    if (exp_val[15]) exp_val = exp_val | 32'hffff0000;
                    `CHECK32("lh", ly, exp_val)
                    f3 = 3'b101; #1;
                    `CHECK32("lhu", ly, (rdata >> (o * 8)) & 32'hffff)
                end
                if (o == 0) begin
                    f3 = 3'b010; #1;
                    `CHECK32("lw", ly, rdata)
                end
            end
        end
        // Hand-checked values
        rdata = 32'h8a7b6c5d;
        loff = 3; f3 = 3'b000; #1 `CHECK32("lb byte3", ly, 32'hffffff8a)
        loff = 2; f3 = 3'b001; #1 `CHECK32("lh half1", ly, 32'hffff8a7b)
        loff = 2; f3 = 3'b101; #1 `CHECK32("lhu half1", ly, 32'h00008a7b)
        `FINISH("tb_lsu")
    end
endmodule
