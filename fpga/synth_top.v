// Top level for board-independent synthesis and place-and-route.
// Exposes only the program-visible outputs so that no logic is kept alive
// artificially; everything the CPU does can reach putc/exit through memory
// and MMIO, so nothing that matters is optimised away. tx_ready is tied
// high: there is no UART in this flow.
module synth_top #(
    parameter HAS_MAC   = 1,
    parameter INIT_FILE = ""
) (
    input  wire       clk,
    input  wire       rst,
    output wire       putc_valid,
    output wire [7:0] putc_data,
    output wire       exit_valid,
    output wire       exit_pass,   // exit code == 0
    output wire       trap
);
    wire [31:0] exit_code;
    wire [31:0] pc;
    wire [3:0]  trap_cause;

    soc #(.SIZE_BYTES(65536), .INIT_FILE(INIT_FILE), .HAS_MAC(HAS_MAC)) u_soc (
        .clk(clk), .rst(rst), .tx_ready(1'b1),
        .putc_valid(putc_valid), .putc_data(putc_data),
        .exit_valid(exit_valid), .exit_code(exit_code),
        .trap(trap), .trap_cause(trap_cause), .pc(pc)
    );

    assign exit_pass = (exit_code == 32'd0);
    wire unused_ok = &{1'b0, pc, trap_cause};
endmodule
