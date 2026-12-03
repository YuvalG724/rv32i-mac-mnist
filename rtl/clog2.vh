// Constant function: ceil(log2(value)). Verilog-2001 has no $clog2.
function integer clog2;
    input integer value;
    integer v;
    begin
        v = value - 1;
        clog2 = 0;
        while (v > 0) begin
            v = v >> 1;
            clog2 = clog2 + 1;
        end
    end
endfunction
