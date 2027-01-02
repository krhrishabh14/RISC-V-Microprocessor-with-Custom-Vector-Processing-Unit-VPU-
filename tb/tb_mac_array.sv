// Random signed matrices, including back-to-back accumulation.
module tb_mac_array;
    logic clk = 0, rst_n = 0, clear = 0, start = 0, done;
    logic [127:0] a = 0, b = 0, row_data;
    logic [1:0] row = 0;
    int expected [0:3][0:3];
    int errors = 0, cycles;

    mac_array dut (.*);
    always #5 clk = ~clk;

    function automatic int element(logic [127:0] m, int r, int c);
        logic signed [7:0] e = m[8*(4*r + c) +: 8];
        return 32'(e);
    endfunction

    initial begin
        foreach (expected[i, j]) expected[i][j] = 0;
        @(negedge clk) rst_n = 1;
        for (int n = 0; n < 2000; n++) begin
            @(negedge clk);
            if (n % 7 == 0) begin
                clear = 1;
                @(negedge clk) clear = 0;
                foreach (expected[i, j]) expected[i][j] = 0;
            end
            a = (n < 4) ? {16{8'h80}} : {$urandom, $urandom, $urandom, $urandom};
            b = (n < 2) ? {16{8'h80}} : (n < 4) ? {16{8'h7f}}
                                      : {$urandom, $urandom, $urandom, $urandom};
            foreach (expected[i, j])
                for (int k = 0; k < 4; k++)
                    expected[i][j] += element(a, i, k) * element(b, k, j);
            start = 1;
            cycles = 1;
            #1;
            while (!done) begin
                @(negedge clk) cycles++;
                #1;
            end
            @(negedge clk) start = 0;
            if (cycles != 4) errors++;
            for (int i = 0; i < 4; i++) begin
                row = 2'(i);
                #1;
                for (int j = 0; j < 4; j++)
                    if (row_data[32*j +: 32] !== expected[i][j]) errors++;
            end
        end
        if (errors != 0) $fatal(1, "mac_array: %0d errors", errors);
        $display("PASS mac_array");
        $finish;
    end
endmodule
