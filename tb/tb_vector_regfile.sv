// Random reads and writes, compared with a simple model.
module tb_vector_regfile;
    logic clk = 0, rst_n = 0, we = 0;
    logic [3:0] waddr = 0, raddr1 = 0, raddr2 = 0;
    logic [127:0] wdata = 0, rdata1, rdata2;
    logic [127:0] model [0:15];
    int errors = 0;

    vector_regfile dut (.*);
    always #5 clk = ~clk;

    task automatic check_reads();
        for (int i = 0; i < 16; i++) begin
            raddr1 = 4'(i);
            raddr2 = 4'(15 - i);
            #1;
            if (rdata1 !== model[i] || rdata2 !== model[15 - i]) begin
                errors++;
                $display("FAIL: v%0d or v%0d differs from the model", i, 15 - i);
            end
        end
    endtask

    initial begin
        for (int i = 0; i < 16; i++) model[i] = '0;
        @(negedge clk) rst_n = 1;
        check_reads();                          // reset clears everything
        for (int n = 0; n < 500; n++) begin
            @(negedge clk);
            we    = 1'($urandom);
            waddr = 4'($urandom);
            wdata = {$urandom, $urandom, $urandom, $urandom};
            raddr1 = waddr;
            #1 if (rdata1 !== model[waddr]) errors++;  // old value until the edge
            @(posedge clk);
            if (we) model[waddr] = wdata;
            #1 check_reads();
        end
        we = 0;
        rst_n = 0;                              // reset is asynchronous
        for (int i = 0; i < 16; i++) model[i] = '0;
        check_reads();
        if (errors != 0) $fatal(1, "vector_regfile: %0d errors", errors);
        $display("PASS vector_regfile");
        $finish;
    end
endmodule
