// Whole-SoC testbench for programs (Icarus).
//   +hex=<file>          memory image ($readmemh, 32-bit words)   [required]
//   +max_cycles=<n>      timeout (default 2,000,000)
//   +expect_trap=<n>     pass only if the CPU traps with this cause
//   +expect_pc=<hex>     ... at this PC (required with +expect_trap)
//   +out=<file>          also write the program's putc output to <file>
// Without +expect_trap: pass only if the program writes 0 to the exit register.
// Exit status: 0 pass, 1 fail. Last line is "PASS ..." or "FAIL ...".
module tb_soc;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    wire        putc_valid, exit_valid, trap;
    wire [7:0]  putc_data;
    wire [31:0] exit_code, pc;
    wire [3:0]  trap_cause;

`ifdef NO_MAC
    soc #(.SIZE_BYTES(65536), .HAS_MAC(0)) dut (
`else
    soc #(.SIZE_BYTES(65536)) dut (
`endif
        .clk(clk), .rst(rst), .tx_ready(1'b1),
        .putc_valid(putc_valid), .putc_data(putc_data),
        .exit_valid(exit_valid), .exit_code(exit_code),
        .trap(trap), .trap_cause(trap_cause), .pc(pc));

    reg [8*512-1:0] hexfile;
    integer max_cycles, expect_trap, cycles;
    reg [31:0] expect_pc;
    reg [8*512-1:0] outfile;
    integer outfd;

    initial begin
        if (!$value$plusargs("hex=%s", hexfile)) begin
            $display("FAIL no +hex=<file>");
            $finish_and_return(1);
        end
        if (!$value$plusargs("max_cycles=%d", max_cycles)) max_cycles = 2000000;
        if (!$value$plusargs("expect_trap=%d", expect_trap)) expect_trap = 0;
        if (!$value$plusargs("expect_pc=%h", expect_pc)) begin
            if (expect_trap != 0) begin
                $display("FAIL +expect_trap requires +expect_pc");
                $finish_and_return(1);
            end
            expect_pc = 0;
        end
        if ($value$plusargs("out=%s", outfile)) begin
            outfd = $fopen(outfile, "w");
            if (outfd == 0) begin
                $display("FAIL cannot open +out file");
                $finish_and_return(1);
            end
        end else
            outfd = 0;
        $readmemh(hexfile, dut.u_ram.mem);
        cycles = 0;
        repeat (4) @(posedge clk);
        @(negedge clk) rst = 0;
    end

    always @(posedge clk) begin
        if (!rst) begin
            cycles = cycles + 1;
            if (putc_valid) begin
                $write("%c", putc_data);
                if (outfd != 0) $fwrite(outfd, "%c", putc_data);
            end
            if ((exit_valid || trap || cycles >= max_cycles) && outfd != 0)
                $fclose(outfd);
            if (exit_valid) begin
                $fflush;
                if (expect_trap != 0) begin
                    $display("\nFAIL expected trap cause %0d, but program exited with code %0d",
                             expect_trap, exit_code);
                    $finish_and_return(1);
                end else if (exit_code == 0) begin
                    $display("\nPASS exit code 0 after %0d cycles", cycles);
                    $finish_and_return(0);
                end else begin
                    $display("\nFAIL exit code %0d (0x%08h) after %0d cycles", exit_code, exit_code, cycles);
                    $finish_and_return(1);
                end
            end
            if (trap) begin
                $fflush;
                if (expect_trap == 0) begin
                    $display("\nFAIL unexpected trap cause %0d at pc %08h", trap_cause, pc);
                    $finish_and_return(1);
                end else if (trap_cause == expect_trap && pc == expect_pc) begin
                    $display("\nPASS expected trap cause %0d at pc %08h", trap_cause, pc);
                    $finish_and_return(0);
                end else begin
                    $display("\nFAIL trap cause %0d at pc %08h, expected cause %0d at pc %08h",
                             trap_cause, pc, expect_trap, expect_pc);
                    $finish_and_return(1);
                end
            end
            if (cycles >= max_cycles) begin
                $display("\nFAIL timeout after %0d cycles (pc %08h)", cycles, pc);
                $finish_and_return(1);
            end
        end
    end
endmodule
