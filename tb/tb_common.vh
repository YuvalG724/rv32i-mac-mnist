// Shared testbench helpers. Requires `integer errors, checks;` in the module.
// CHECK32(name, got, exp): compare two 32-bit values, report mismatches.
`define CHECK32(name, got, exp) \
    begin \
        checks = checks + 1; \
        if ((got) !== (exp)) begin \
            errors = errors + 1; \
            if (errors <= 20) \
                $display("MISMATCH %0s: got %08h expected %08h", name, got, exp); \
        end \
    end

// FINISH(tbname): print summary and exit with a non-zero code on any error.
`define FINISH(tbname) \
    begin \
        if (errors == 0 && checks > 0) begin \
            $display("PASS %0s (%0d checks)", tbname, checks); \
            $finish_and_return(0); \
        end else begin \
            $display("FAIL %0s (%0d errors / %0d checks)", tbname, errors, checks); \
            $finish_and_return(1); \
        end \
    end
