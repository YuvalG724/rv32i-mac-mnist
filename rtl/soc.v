// SoC: CPU + unified RAM + MMIO.
// Addresses 0x1000_0000..0x1000_000F go to MMIO; every other address goes
// to RAM (upper address bits are ignored, so RAM aliases).
`include "defs.vh"
module soc #(
    parameter SIZE_BYTES = 65536,
    parameter INIT_FILE  = "",
    parameter HAS_MAC    = 1
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        tx_ready,
    output wire        putc_valid,
    output wire [7:0]  putc_data,
    output wire        exit_valid,
    output wire [31:0] exit_code,
    output wire        trap,
    output wire [3:0]  trap_cause,
    output wire [31:0] pc
);
    wire [31:0] mem_addr, mem_wdata, mem_rdata, ram_rdata, mmio_rdata;
    wire        mem_re, mem_we;
    wire [3:0]  mem_be;

    cpu #(.HAS_MAC(HAS_MAC)) u_cpu (
        .clk(clk), .rst(rst),
        .mem_addr(mem_addr), .mem_re(mem_re), .mem_we(mem_we), .mem_be(mem_be),
        .mem_wdata(mem_wdata), .mem_rdata(mem_rdata),
        .trap(trap), .trap_cause(trap_cause), .pc_o(pc)
    );

    wire is_mmio = (mem_addr[31:4] == `MMIO_BASE_HI);

    ram #(.SIZE_BYTES(SIZE_BYTES), .INIT_FILE(INIT_FILE)) u_ram (
        .clk(clk), .re(mem_re & ~is_mmio), .we(mem_we & ~is_mmio), .be(mem_be),
        .addr(mem_addr[31:2]), .wdata(mem_wdata), .rdata(ram_rdata)
    );

    mmio u_mmio (
        .clk(clk), .rst(rst), .re(mem_re & is_mmio), .we(mem_we & is_mmio), .be(mem_be),
        .addr(mem_addr[3:2]), .wdata(mem_wdata), .tx_ready(tx_ready),
        .rdata(mmio_rdata), .putc_valid(putc_valid), .putc_data(putc_data),
        .exit_valid(exit_valid), .exit_code(exit_code)
    );

    // Read-data select follows the address of the last read.
    reg rsel_mmio;
    initial rsel_mmio = 1'b0;
    always @(posedge clk) begin
        if (mem_re)
            rsel_mmio <= is_mmio;
    end
    assign mem_rdata = rsel_mmio ? mmio_rdata : ram_rdata;

    // Byte offset within a word is carried by mem_be.
    wire unused_ok = &{1'b0, mem_addr[1:0]};
endmodule
