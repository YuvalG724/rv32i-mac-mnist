// Multi-cycle (non-pipelined) RV32I CPU.
//
//   FETCH  : present PC to memory (synchronous read, data valid next cycle)
//   EXEC   : instruction on mem_rdata; decode, execute, write rd, update PC;
//            issue the load read or perform the store
//   LOADWB : align/extend the load data and write rd
//   HALT   : entered on any trap; trap stays high until reset
//
// CPI: 2 for all instructions except loads (3). This includes the custom
// MAC instructions (mac.clr, mac4, mac.rd, mac1).
`include "defs.vh"
module cpu #(
    parameter HAS_MAC = 1   // 0: no MAC unit; custom-0 instructions trap as illegal
) (
    input  wire        clk,
    input  wire        rst,
    output reg  [31:0] mem_addr,
    output reg         mem_re,
    output reg         mem_we,
    output reg  [3:0]  mem_be,
    output reg  [31:0] mem_wdata,
    input  wire [31:0] mem_rdata,
    output reg         trap,
    output reg  [3:0]  trap_cause,
    output wire [31:0] pc_o
);
    localparam S_FETCH  = 2'd0;
    localparam S_EXEC   = 2'd1;
    localparam S_LOADWB = 2'd2;
    localparam S_HALT   = 2'd3;

    reg [1:0]  state;
    reg [31:0] pc;

    // Latched for LOADWB (mem_rdata then holds the load data, not the instruction)
    reg [4:0]  ld_rd;
    reg [2:0]  ld_funct3;
    reg [1:0]  ld_off;

    assign pc_o = pc;

    wire [31:0] instr = mem_rdata;

    // ---------------- decode ----------------
    wire        d_legal, d_ecall, d_ebreak;
    wire [3:0]  d_alu_op;
    wire [1:0]  d_a_sel;
    wire        d_b_imm;
    wire [2:0]  d_imm_sel;
    wire        d_reg_we, d_wb_pc4, d_load, d_store, d_branch, d_jal, d_jalr;
    wire        d_mac, d_wb_mac;

    decoder #(.HAS_MAC(HAS_MAC)) u_dec (
        .instr(instr), .legal(d_legal), .is_ecall(d_ecall), .is_ebreak(d_ebreak),
        .alu_op(d_alu_op), .a_sel(d_a_sel), .b_imm(d_b_imm), .imm_sel(d_imm_sel),
        .reg_we(d_reg_we), .wb_pc4(d_wb_pc4), .is_load(d_load), .is_store(d_store),
        .is_branch(d_branch), .is_jal(d_jal), .is_jalr(d_jalr),
        .is_mac(d_mac), .wb_mac(d_wb_mac)
    );

    wire [31:0] imm;
    immgen u_imm (.ins(instr[31:7]), .sel(d_imm_sel), .imm(imm));

    // ---------------- register file ----------------
    wire [31:0] rs1v, rs2v;
    reg         rf_we;
    reg  [4:0]  rf_waddr;
    reg  [31:0] rf_wdata;

    regfile u_rf (
        .clk(clk), .we(rf_we), .waddr(rf_waddr), .wdata(rf_wdata),
        .raddr1(instr[19:15]), .raddr2(instr[24:20]), .rdata1(rs1v), .rdata2(rs2v)
    );

    // ---------------- execute ----------------
    reg  [31:0] alu_a;
    always @(*) begin
        case (d_a_sel)
            `ASEL_PC:   alu_a = pc;
            `ASEL_ZERO: alu_a = 32'd0;
            default:    alu_a = rs1v;
        endcase
    end
    wire [31:0] alu_b = d_b_imm ? imm : rs2v;
    wire [31:0] alu_y;
    alu u_alu (.a(alu_a), .b(alu_b), .op(d_alu_op), .y(alu_y));

    wire br_taken;
    branch_unit u_br (.a(rs1v), .b(rs2v), .funct3(instr[14:12]), .taken(br_taken));

    wire [31:0] pc_plus4   = pc + 32'd4;
    wire [31:0] pc_plus_imm = pc + imm;
    wire        take       = d_jal | d_jalr | (d_branch & br_taken);
    wire [31:0] target     = d_jalr ? {alu_y[31:1], 1'b0} : pc_plus_imm;
    wire [31:0] next_pc    = take ? target : pc_plus4;

    // Store alignment (also gives misalignment for loads of the same size)
    wire [31:0] st_wdata;
    wire [3:0]  st_be;
    wire        ls_mis;
    lsu_store u_st (.size(instr[13:12]), .off(alu_y[1:0]), .data(rs2v),
                    .wdata(st_wdata), .be(st_be), .misaligned(ls_mis));

    wire [31:0] ld_y;
    lsu_load u_ld (.rdata(mem_rdata), .off(ld_off), .funct3(ld_funct3), .y(ld_y));

    // ---------------- trap detection (EXEC) ----------------
    reg [3:0] ex_cause;
    always @(*) begin
        if (!d_legal)                ex_cause = `TRAP_ILLEGAL;
        else if (d_ecall)            ex_cause = `TRAP_ECALL;
        else if (d_ebreak)           ex_cause = `TRAP_EBREAK;
        else if (d_load  && ls_mis)  ex_cause = `TRAP_MIS_LOAD;
        else if (d_store && ls_mis)  ex_cause = `TRAP_MIS_STORE;
        else if (take && target[1])  ex_cause = `TRAP_MIS_PC;
        else                         ex_cause = `TRAP_NONE;
    end
    wire ex_trap = (ex_cause != `TRAP_NONE);

    // ---------------- MAC unit ----------------
    // Updates on the edge that ends EXEC of a legal MAC instruction.
    wire [31:0] mac_acc;
    generate
        if (HAS_MAC != 0) begin : g_mac
            wire mac_en = (state == S_EXEC) & d_mac & ~ex_trap;
            mac u_mac (.clk(clk), .rst(rst), .en(mac_en), .op(instr[13:12]),
                       .a(rs1v), .b(rs2v), .acc(mac_acc));
        end else begin : g_no_mac
            assign mac_acc = 32'd0;     // never selected: the decoder rejects custom-0
            wire unused_mac = &{1'b0, d_mac};
        end
    endgenerate

    // ---------------- memory interface and write-back ----------------
    always @(*) begin
        mem_addr  = pc;
        mem_re    = 1'b0;
        mem_we    = 1'b0;
        mem_be    = 4'b0000;
        mem_wdata = st_wdata;
        rf_we     = 1'b0;
        rf_waddr  = instr[11:7];
        rf_wdata  = d_wb_mac ? mac_acc : d_wb_pc4 ? pc_plus4 : alu_y;

        case (state)
            S_FETCH: begin
                mem_addr = pc;
                mem_re   = 1'b1;
            end
            S_EXEC: begin
                mem_addr = alu_y;
                mem_re   = d_load  & ~ex_trap;
                mem_we   = d_store & ~ex_trap;
                mem_be   = (d_store & ~ex_trap) ? st_be : 4'b0000;
                rf_we    = d_reg_we & ~ex_trap;
            end
            S_LOADWB: begin
                rf_we    = 1'b1;
                rf_waddr = ld_rd;
                rf_wdata = ld_y;
            end
            default: ;
        endcase
    end

    // ---------------- state machine ----------------
    always @(posedge clk) begin
        if (rst) begin
            state      <= S_FETCH;
            pc         <= 32'd0;
            trap       <= 1'b0;
            trap_cause <= `TRAP_NONE;
            ld_rd      <= 5'd0;
            ld_funct3  <= 3'd0;
            ld_off     <= 2'd0;
        end else begin
            case (state)
                S_FETCH: state <= S_EXEC;
                S_EXEC: begin
                    if (ex_trap) begin
                        state      <= S_HALT;
                        trap       <= 1'b1;
                        trap_cause <= ex_cause;
                    end else begin
                        pc        <= next_pc;
                        ld_rd     <= instr[11:7];
                        ld_funct3 <= instr[14:12];
                        ld_off    <= alu_y[1:0];
                        state     <= d_load ? S_LOADWB : S_FETCH;
                    end
                end
                S_LOADWB: state <= S_FETCH;
                default:  state <= S_HALT;
            endcase
        end
    end
endmodule
