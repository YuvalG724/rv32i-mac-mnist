// Single-port RAM, 32-bit words, byte write enables, synchronous read.
// rdata updates only on a clock edge with re = 1 and holds otherwise.
// Written in the style FPGA tools infer as block RAM.
// addr is a word address; bits above the RAM size are ignored (aliasing).
module ram #(
    parameter SIZE_BYTES = 65536,
    parameter INIT_FILE  = ""
) (
    input  wire        clk,
    input  wire        re,
    input  wire        we,
    input  wire [3:0]  be,
    input  wire [29:0] addr,
    input  wire [31:0] wdata,
    output reg  [31:0] rdata
);
    `include "clog2.vh"
    localparam WORDS = SIZE_BYTES / 4;
    localparam AW    = clog2(WORDS);

    reg [31:0] mem [0:WORDS-1];

    wire [AW-1:0] a = addr[AW-1:0];
    wire unused_ok = &{1'b0, addr[29:AW]};

    initial begin
        rdata = 32'd0;
        if (INIT_FILE != "")
            $readmemh(INIT_FILE, mem);
    end

`ifdef SIM_HEX_PLUSARG
    // Simulation only (Verilator harness): load the image named by +hex=<file>.
    reg [8*512-1:0] sim_hexfile;
    initial begin
        if ($value$plusargs("hex=%s", sim_hexfile))
            $readmemh(sim_hexfile, mem);
    end
`endif

    always @(posedge clk) begin
        if (we) begin
            if (be[0]) mem[a][7:0]   <= wdata[7:0];
            if (be[1]) mem[a][15:8]  <= wdata[15:8];
            if (be[2]) mem[a][23:16] <= wdata[23:16];
            if (be[3]) mem[a][31:24] <= wdata[31:24];
        end
        if (re)
            rdata <= mem[a];
    end
endmodule
