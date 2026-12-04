// Multiply-accumulate unit for the custom-0 instructions.
//   op (funct3[1:0]):  00 mac.clr  acc = 0
//                      01 mac4     acc += sum_{k<4} s8(a[8k+7:8k]) * s8(b[8k+7:8k])
//                      10 mac.rd   (read only; acc unchanged)
//                      11 mac1     acc += s8(a[7:0]) * s8(b[7:0])
// acc is a signed 32-bit accumulator that wraps on overflow.
// Single cycle: the update happens on the clock edge that ends EXEC.
module mac (
    input  wire        clk,
    input  wire        rst,
    input  wire        en,
    input  wire [1:0]  op,
    input  wire [31:0] a,
    input  wire [31:0] b,
    output reg  [31:0] acc
);
    wire signed [15:0] p0 = $signed(a[7:0])   * $signed(b[7:0]);
    wire signed [15:0] p1 = $signed(a[15:8])  * $signed(b[15:8]);
    wire signed [15:0] p2 = $signed(a[23:16]) * $signed(b[23:16]);
    wire signed [15:0] p3 = $signed(a[31:24]) * $signed(b[31:24]);

    // |sum| <= 4 * 2^14 = 2^16, fits in 18 signed bits
    wire signed [17:0] sum4 = {{2{p0[15]}}, p0} + {{2{p1[15]}}, p1} +
                              {{2{p2[15]}}, p2} + {{2{p3[15]}}, p3};

    wire [31:0] add1 = {{16{p0[15]}}, p0};
    wire [31:0] add4 = {{14{sum4[17]}}, sum4};

    always @(posedge clk) begin
        if (rst)
            acc <= 32'd0;
        else if (en) begin
            case (op)
                2'b00:   acc <= 32'd0;
                2'b01:   acc <= acc + add4;
                2'b11:   acc <= acc + add1;
                default: acc <= acc;      // mac.rd
            endcase
        end
    end
endmodule
