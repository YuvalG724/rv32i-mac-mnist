// Decoder unit test. Sweeps every opcode x funct3 x a set of funct7 values
// (other fields random) and checks legality and every control output against
// a reference written directly from the RV32I spec tables and the custom-0
// MAC encoding table.
`include "defs.vh"
`include "tb_common.vh"
module tb_decoder;
    reg  [31:0] instr;
    wire        legal, is_ecall, is_ebreak, b_imm, reg_we, wb_pc4;
    wire        is_load, is_store, is_branch, is_jal, is_jalr, is_mac, wb_mac;
    wire [3:0]  alu_op;
    wire [1:0]  a_sel;
    wire [2:0]  imm_sel;
    decoder dut (.instr(instr), .legal(legal), .is_ecall(is_ecall), .is_ebreak(is_ebreak),
                 .alu_op(alu_op), .a_sel(a_sel), .b_imm(b_imm), .imm_sel(imm_sel),
                 .reg_we(reg_we), .wb_pc4(wb_pc4), .is_load(is_load), .is_store(is_store),
                 .is_branch(is_branch), .is_jal(is_jal), .is_jalr(is_jalr),
                 .is_mac(is_mac), .wb_mac(wb_mac));

    integer errors, checks, opc, f3, f7i, rep, seed, n_legal, n_mac;
    reg [6:0] f7set [0:6];
    reg [6:0] o, f7;
    reg [2:0] f;
    reg [4:0] frd, frs1, frs2;
    reg       e_legal;

    task check_ctrl;
        reg [3:0] e_alu;
        begin
            o = instr[6:0]; f = instr[14:12]; f7 = instr[31:25];
            frd = instr[11:7]; frs1 = instr[19:15]; frs2 = instr[24:20];
            case (o)
                `OP_LUI, `OP_AUIPC, `OP_JAL: e_legal = 1;
                `OP_JALR:    e_legal = (f == 0);
                `OP_BRANCH:  e_legal = (f != 2) && (f != 3);
                `OP_LOAD:    e_legal = (f == 0) || (f == 1) || (f == 2) || (f == 4) || (f == 5);
                `OP_STORE:   e_legal = (f <= 2);
                `OP_OPIMM:   e_legal = (f == 1) ? (f7 == 0) : (f == 5) ? (f7 == 0 || f7 == 7'h20) : 1;
                `OP_OP:      e_legal = (f7 == 0) || (f7 == 7'h20 && (f == 0 || f == 5));
                `OP_MISCMEM: e_legal = (f == 0) || (f == 1);
                `OP_SYSTEM:  e_legal = (instr == 32'h00000073) || (instr == 32'h00100073);
                // custom-0 MAC: funct7 = 0; fields an instruction does not use must be x0
                `OP_CUSTOM0: e_legal = (f7 == 0) && (
                                 (f == 0 && frd == 0 && frs1 == 0 && frs2 == 0) ||   // mac.clr
                                 (f == 1 && frd == 0) ||                             // mac4
                                 (f == 2 && frs1 == 0 && frs2 == 0) ||               // mac.rd
                                 (f == 3 && frd == 0));                              // mac1
                default:     e_legal = 0;
            endcase
            #1;
            `CHECK32("is_mac", {31'd0, is_mac}, {31'd0, e_legal && o == `OP_CUSTOM0})
            `CHECK32("wb_mac", {31'd0, wb_mac}, {31'd0, e_legal && o == `OP_CUSTOM0 && f == 2})
            if (e_legal && o == `OP_CUSTOM0) begin
                n_mac = n_mac + 1;
                `CHECK32("mac b_imm", {31'd0, b_imm}, 32'd0)
            end
            `CHECK32("legal", {31'd0, legal}, {31'd0, e_legal})
            `CHECK32("ecall",  {31'd0, is_ecall},  {31'd0, instr == 32'h00000073})
            `CHECK32("ebreak", {31'd0, is_ebreak}, {31'd0, instr == 32'h00100073})
            // Illegal encodings must have no side effects.
            `CHECK32("side effects", {26'd0, reg_we, is_load, is_store, is_branch, is_jal, is_jalr},
                     e_legal ? {26'd0, reg_we, is_load, is_store, is_branch, is_jal, is_jalr} : 32'd0)
            if (e_legal) begin
                n_legal = n_legal + 1;
                `CHECK32("reg_we", {31'd0, reg_we},
                         {31'd0, (o == `OP_LUI || o == `OP_AUIPC || o == `OP_JAL || o == `OP_JALR ||
                                  o == `OP_OPIMM || o == `OP_OP || (o == `OP_CUSTOM0 && f == 2))})
                `CHECK32("is_load",   {31'd0, is_load},   {31'd0, o == `OP_LOAD})
                `CHECK32("is_store",  {31'd0, is_store},  {31'd0, o == `OP_STORE})
                `CHECK32("is_branch", {31'd0, is_branch}, {31'd0, o == `OP_BRANCH})
                `CHECK32("is_jal",    {31'd0, is_jal},    {31'd0, o == `OP_JAL})
                `CHECK32("is_jalr",   {31'd0, is_jalr},   {31'd0, o == `OP_JALR})
                `CHECK32("wb_pc4",    {31'd0, wb_pc4},    {31'd0, o == `OP_JAL || o == `OP_JALR})
                if (o == `OP_OP || o == `OP_OPIMM || o == `OP_LOAD || o == `OP_STORE ||
                    o == `OP_JALR || o == `OP_LUI || o == `OP_AUIPC) begin
                    if (o == `OP_OP)
                        e_alu = {instr[30], f};
                    else if (o == `OP_OPIMM)
                        e_alu = (f == 5) ? {instr[30], f} : {1'b0, f};
                    else
                        e_alu = `ALU_ADD;
                    `CHECK32("alu_op", {28'd0, alu_op}, {28'd0, e_alu})
                    `CHECK32("b_imm", {31'd0, b_imm}, {31'd0, o != `OP_OP})
                    `CHECK32("a_sel", {30'd0, a_sel},
                             {30'd0, (o == `OP_LUI) ? `ASEL_ZERO : (o == `OP_AUIPC) ? `ASEL_PC : `ASEL_RS1})
                end
                if (o == `OP_BRANCH)
                    `CHECK32("b_imm br", {31'd0, b_imm}, 32'd0)
                case (o)
                    `OP_LUI, `OP_AUIPC:                    `CHECK32("imm_sel", {29'd0, imm_sel}, {29'd0, `IMM_U})
                    `OP_JAL:                               `CHECK32("imm_sel", {29'd0, imm_sel}, {29'd0, `IMM_J})
                    `OP_BRANCH:                            `CHECK32("imm_sel", {29'd0, imm_sel}, {29'd0, `IMM_B})
                    `OP_STORE:                             `CHECK32("imm_sel", {29'd0, imm_sel}, {29'd0, `IMM_S})
                    `OP_JALR, `OP_LOAD, `OP_OPIMM:         `CHECK32("imm_sel", {29'd0, imm_sel}, {29'd0, `IMM_I})
                    default: ;
                endcase
            end
        end
    endtask

    initial begin
        errors = 0; checks = 0; seed = 3; n_legal = 0; n_mac = 0;
        f7set[0] = 7'h00; f7set[1] = 7'h20; f7set[2] = 7'h01; f7set[3] = 7'h40;
        f7set[4] = 7'h7f; f7set[5] = 7'h21; f7set[6] = 7'h10;

        for (opc = 0; opc < 128; opc = opc + 1)
            for (f3 = 0; f3 < 8; f3 = f3 + 1)
                for (f7i = 0; f7i < 7; f7i = f7i + 1)
                    for (rep = 0; rep < 4; rep = rep + 1) begin
                        instr = $random(seed);
                        if (rep == 0) instr[24:7] = 18'd0;   // also try zero register fields
                        instr[6:0]   = opc;
                        instr[14:12] = f3;
                        instr[31:25] = f7set[f7i];
                        check_ctrl;
                    end

        // SYSTEM: only the exact ecall/ebreak encodings are legal
        instr = 32'h00000073; check_ctrl;   // ecall
        instr = 32'h00100073; check_ctrl;   // ebreak
        instr = 32'h00000873; check_ctrl;   // ecall with rd != 0  -> illegal
        instr = 32'h00008073; check_ctrl;   // ecall with rs1 != 0 -> illegal
        instr = 32'h30200073; check_ctrl;   // mret -> illegal
        instr = 32'hb0002573; check_ctrl;   // csrrs a0, mcycle, x0 -> illegal
        instr = 32'h00000000; check_ctrl;   // all zeros -> illegal
        instr = 32'hffffffff; check_ctrl;   // all ones  -> illegal
        instr = 32'h02a50533; check_ctrl;   // mul (M extension) -> illegal
        instr = 32'h0000100f; check_ctrl;   // fence.i -> legal
        instr = 32'h0ff0000f; check_ctrl;   // fence iorw,iorw -> legal

        // custom-0 MAC: every funct3, with each register field zero or non-zero
        for (f3 = 0; f3 < 8; f3 = f3 + 1)
            for (rep = 0; rep < 8; rep = rep + 1)
                for (f7i = 0; f7i < 7; f7i = f7i + 1) begin
                    instr = {f7set[f7i], 5'd0, 5'd0, f3[2:0], 5'd0, `OP_CUSTOM0};
                    if (rep[0]) instr[11:7]  = 1 + ($random(seed) & 30);   // rd  != 0
                    if (rep[1]) instr[19:15] = 1 + ($random(seed) & 30);   // rs1 != 0
                    if (rep[2]) instr[24:20] = 1 + ($random(seed) & 30);   // rs2 != 0
                    check_ctrl;
                end
        // Known encodings (as produced by GNU as for .insn r 0x0B, f3, 0, rd, rs1, rs2)
        instr = 32'h0000000b; check_ctrl;   // mac.clr                  -> legal
        instr = 32'h00b5100b; check_ctrl;   // mac4  x0, a0, a1         -> legal
        instr = 32'h0000250b; check_ctrl;   // mac.rd a0                -> legal
        instr = 32'h00b5300b; check_ctrl;   // mac1  x0, a0, a1         -> legal
        instr = 32'h00b5150b; check_ctrl;   // mac4 with rd = a0        -> illegal
        instr = 32'h0200000b; check_ctrl;   // mac.clr with funct7 = 1  -> illegal
        instr = 32'h0000400b; check_ctrl;   // funct3 = 100             -> illegal

        if (n_legal == 0) begin errors = errors + 1; $display("no legal instruction exercised"); end
        if (n_mac == 0) begin errors = errors + 1; $display("no legal MAC instruction exercised"); end
        $display("legal encodings exercised: %0d (MAC: %0d)", n_legal, n_mac);
        `FINISH("tb_decoder")
    end
endmodule
