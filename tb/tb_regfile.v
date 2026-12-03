// Register file unit test: random writes (including to x0 and with we = 0),
// both read ports checked against a model after every cycle.
`include "tb_common.vh"
module tb_regfile;
    reg         clk = 0;
    reg         we;
    reg  [4:0]  waddr, raddr1, raddr2;
    reg  [31:0] wdata;
    wire [31:0] rdata1, rdata2;
    regfile dut (.clk(clk), .we(we), .waddr(waddr), .wdata(wdata),
                 .raddr1(raddr1), .raddr2(raddr2), .rdata1(rdata1), .rdata2(rdata2));

    always #5 clk = ~clk;

    integer errors, checks, i, r, seed;
    reg [31:0] model [0:31];

    initial begin
        errors = 0; checks = 0; seed = 7;
        for (r = 0; r < 32; r = r + 1) model[r] = 32'd0;
        we = 0; waddr = 0; wdata = 0; raddr1 = 0; raddr2 = 0;

        // Explicit x0 write attempt
        @(negedge clk); we = 1; waddr = 0; wdata = 32'hdeadbeef;
        @(negedge clk); we = 0; raddr1 = 0; raddr2 = 0; #1;
        `CHECK32("x0 port1", rdata1, 32'd0)
        `CHECK32("x0 port2", rdata2, 32'd0)

        for (i = 0; i < 3000; i = i + 1) begin
            @(negedge clk);
            we    = ($random(seed) & 3) != 0;
            waddr = (i % 8 == 0) ? 5'd0 : $random(seed);
            wdata = $random(seed);
            if (we && waddr != 0) model[waddr] = wdata;
            @(posedge clk); #1;
            for (r = 0; r < 32; r = r + 1) begin
                raddr1 = r; raddr2 = 31 - r; #1;
                `CHECK32("port1", rdata1, (r == 0) ? 32'd0 : model[r])
                `CHECK32("port2", rdata2, (r == 31) ? 32'd0 : model[31 - r])
            end
        end
        `FINISH("tb_regfile")
    end
endmodule
