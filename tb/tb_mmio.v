// MMIO unit test: cycle counter, tx_ready, read latency, putc pulse,
// exit register (first write wins).
`include "tb_common.vh"
module tb_mmio;
    reg         clk = 0, rst = 1;
    reg         re, we, tx_ready;
    reg  [3:0]  be;
    reg  [1:0]  addr;
    reg  [31:0] wdata;
    wire [31:0] rdata, exit_code;
    wire        putc_valid, exit_valid;
    wire [7:0]  putc_data;
    mmio dut (.clk(clk), .rst(rst), .re(re), .we(we), .be(be), .addr(addr), .wdata(wdata),
              .tx_ready(tx_ready), .rdata(rdata), .putc_valid(putc_valid), .putc_data(putc_data),
              .exit_valid(exit_valid), .exit_code(exit_code));

    always #5 clk = ~clk;

    integer errors, checks, n_putc;
    reg [31:0] c1, c2;

    always @(posedge clk) if (putc_valid) n_putc = n_putc + 1;

    task rd;
        input [1:0] r;
        output [31:0] v;
        begin
            @(negedge clk); re = 1; addr = r;
            @(posedge clk); #1; v = rdata;
            re = 0;
        end
    endtask

    initial begin
        errors = 0; checks = 0; n_putc = 0;
        re = 0; we = 0; be = 0; addr = 0; wdata = 0; tx_ready = 1;
        repeat (3) @(posedge clk);
        @(negedge clk) rst = 0;

        `CHECK32("exit_valid after reset", {31'd0, exit_valid}, 32'd0)

        // Counter: two reads 10 cycles apart differ by exactly 10
        rd(2'd2, c1);
        repeat (9) @(posedge clk);
        rd(2'd2, c2);
        `CHECK32("counter delta", c2 - c1, 32'd10)

        // Read data holds while re = 0
        repeat (3) @(posedge clk); #1;
        `CHECK32("hold", rdata, c2)

        tx_ready = 1; rd(2'd3, c1); `CHECK32("tx_ready=1", c1, 32'd1)
        tx_ready = 0; rd(2'd3, c1); `CHECK32("tx_ready=0", c1, 32'd0)
        rd(2'd0, c1); `CHECK32("reg0 reads 0", c1, 32'd0)

        // putc: byte lane 0, one-cycle pulse
        @(negedge clk); we = 1; addr = 0; be = 4'b0001; wdata = 32'h00000041;
        @(posedge clk); #1;
        `CHECK32("putc_valid", {31'd0, putc_valid}, 32'd1)
        `CHECK32("putc_data", {24'd0, putc_data}, 32'h41)
        we = 0;
        @(posedge clk); #1;
        `CHECK32("putc pulse ends", {31'd0, putc_valid}, 32'd0)
        `CHECK32("putc count", n_putc, 32'd1)

        // exit: first write wins
        @(negedge clk); we = 1; addr = 1; be = 4'b1111; wdata = 32'd7;
        @(negedge clk); wdata = 32'd0;
        @(negedge clk); we = 0;
        `CHECK32("exit_valid", {31'd0, exit_valid}, 32'd1)
        `CHECK32("exit_code", exit_code, 32'd7)
        `FINISH("tb_mmio")
    end
endmodule
