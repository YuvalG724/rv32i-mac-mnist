// Memory-mapped I/O block at 0x1000_0000.
//   reg 0 (0x00) write: print character (putc_valid pulse, putc_data)
//   reg 1 (0x04) write: exit with code (first write wins, sticky)
//   reg 2 (0x08) read : free-running 32-bit cycle counter
//   reg 3 (0x0C) read : UART TX ready
// Read data is registered (same one-cycle latency as the RAM) and holds
// when re = 0.
module mmio (
    input  wire        clk,
    input  wire        rst,
    input  wire        re,
    input  wire        we,
    input  wire [3:0]  be,
    input  wire [1:0]  addr,      // register index (byte address [3:2])
    input  wire [31:0] wdata,
    input  wire        tx_ready,
    output reg  [31:0] rdata,
    output reg         putc_valid,
    output reg  [7:0]  putc_data,
    output reg         exit_valid,
    output reg  [31:0] exit_code
);
    reg [31:0] cycle;

    // be[3:1] are not needed: putc uses byte lane 0, exit takes the full word.
    wire unused_ok = &{1'b0, be[3:1]};

    always @(posedge clk) begin
        if (rst) begin
            cycle      <= 32'd0;
            rdata      <= 32'd0;
            putc_valid <= 1'b0;
            putc_data  <= 8'd0;
            exit_valid <= 1'b0;
            exit_code  <= 32'd0;
        end else begin
            cycle      <= cycle + 32'd1;
            putc_valid <= we && (addr == 2'd0) && be[0];
            if (we && (addr == 2'd0) && be[0])
                putc_data <= wdata[7:0];
            if (we && (addr == 2'd1) && !exit_valid) begin
                exit_valid <= 1'b1;
                exit_code  <= wdata;
            end
            if (re) begin
                case (addr)
                    2'd2:    rdata <= cycle;
                    2'd3:    rdata <= {31'd0, tx_ready};
                    default: rdata <= 32'd0;
                endcase
            end
        end
    end
endmodule
