// Store-side alignment: byte enables and lane-replicated write data.
// Also reports misalignment for any access of the given size (used for
// both loads and stores). size = funct3[1:0]: 00 byte, 01 half, 10 word.
module lsu_store (
    input  wire [1:0]  size,
    input  wire [1:0]  off,
    input  wire [31:0] data,
    output reg  [31:0] wdata,
    output reg  [3:0]  be,
    output reg         misaligned
);
    always @(*) begin
        case (size)
            2'b00: begin
                wdata      = {4{data[7:0]}};
                be         = 4'b0001 << off;
                misaligned = 1'b0;
            end
            2'b01: begin
                wdata      = {2{data[15:0]}};
                be         = off[1] ? 4'b1100 : 4'b0011;
                misaligned = off[0];
            end
            default: begin  // 2'b10 word (2'b11 is illegal and trapped by the decoder)
                wdata      = data;
                be         = 4'b1111;
                misaligned = (off != 2'b00);
            end
        endcase
    end
endmodule
