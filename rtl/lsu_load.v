// Load-side alignment: select byte/half lane and sign/zero extend.
// funct3: 000 lb, 001 lh, 010 lw, 100 lbu, 101 lhu.
module lsu_load (
    input  wire [31:0] rdata,
    input  wire [1:0]  off,
    input  wire [2:0]  funct3,
    output reg  [31:0] y
);
    reg [7:0]  b;
    reg [15:0] h;

    always @(*) begin
        case (off)
            2'b00:   b = rdata[7:0];
            2'b01:   b = rdata[15:8];
            2'b10:   b = rdata[23:16];
            default: b = rdata[31:24];
        endcase
        h = off[1] ? rdata[31:16] : rdata[15:0];

        case (funct3)
            3'b000:  y = {{24{b[7]}}, b};
            3'b001:  y = {{16{h[15]}}, h};
            3'b100:  y = {24'd0, b};
            3'b101:  y = {16'd0, h};
            default: y = rdata;  // lw
        endcase
    end
endmodule
