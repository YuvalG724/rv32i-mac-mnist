// RAM unit test: init file, one-cycle read latency, read data holds when
// re = 0, byte enables (random), against a byte-array model.
`include "tb_common.vh"
module tb_ram;
    localparam SIZE = 64;   // 16 words
    reg         clk = 0;
    reg         re, we;
    reg  [3:0]  be;
    reg  [29:0] addr;
    reg  [31:0] wdata;
    wire [31:0] rdata;
    ram #(.SIZE_BYTES(SIZE), .INIT_FILE("tb/ram_init.hex")) dut (
        .clk(clk), .re(re), .we(we), .be(be), .addr(addr), .wdata(wdata), .rdata(rdata));

    always #5 clk = ~clk;

    integer errors, checks, i, w, lane, seed;
    reg [31:0] model [0:15];
    reg [31:0] before;

    task rd;  // read word w; check latency and value
        input integer wi;
        begin
            @(negedge clk);
            re = 1; we = 0; addr = wi;
            before = rdata;
            #1 `CHECK32("no combinational read", rdata, before)
            @(posedge clk); #1;
            `CHECK32("read", rdata, model[wi])
            re = 0;
        end
    endtask

    initial begin
        errors = 0; checks = 0; seed = 21;
        re = 0; we = 0; be = 0; addr = 0; wdata = 0;
        for (i = 0; i < 16; i = i + 1) model[i] = 32'h11111111 * i + 32'h01020304;  // matches ram_init.hex

        for (i = 0; i < 16; i = i + 1) rd(i);

        // Hold: with re = 0 the output must not change even if addr changes
        rd(5);
        @(negedge clk); addr = 9;
        @(posedge clk); #1 `CHECK32("hold", rdata, model[5])
        @(posedge clk); #1 `CHECK32("hold2", rdata, model[5])

        // Upper address bits are ignored (aliasing)
        @(negedge clk); re = 1; addr = 30'h10 | 3;
        @(posedge clk); #1 `CHECK32("alias", rdata, model[3]); re = 0;

        for (i = 0; i < 2000; i = i + 1) begin
            @(negedge clk);
            w = $random(seed) & 15;
            re = 0; we = 1; addr = w; be = $random(seed); wdata = $random(seed);
            for (lane = 0; lane < 4; lane = lane + 1)
                if (be[lane]) model[w][lane*8 +: 8] = wdata[lane*8 +: 8];
            @(posedge clk); #1;
            we = 0;
            rd($random(seed) & 15);
            rd(w);
        end
        `FINISH("tb_ram")
    end
endmodule
