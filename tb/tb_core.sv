// Runs a program from a hex file on the core.
//   +hex=FILE   program, one 32-bit word per line, loaded at address 0
//   +dump=FILE  write the final registers and memory to FILE
//   +check      fail unless the program halts with a0 = 0
module tb_core;
    localparam int WORDS = 16384;   // 64 KB, shared by code and data

    logic clk = 0, rst_n = 0;
    logic [31:0]  imem_addr, imem_rdata, dmem_addr;
    logic [15:0]  dmem_wstrb;
    logic [127:0] dmem_wdata, dmem_rdata;
    logic retired, halted, trapped;

    logic [31:0] mem [0:WORDS-1];
    string hex, dump;
    int cycles = 0, instret = 0, fd;

    rv32_vpu_core dut (.*);
    always #5 clk = ~clk;

    assign imem_rdata = mem[imem_addr[15:2]];
    for (genvar i = 0; i < 4; i++) begin : g_lane
        assign dmem_rdata[32*i +: 32] = mem[{dmem_addr[15:4], 2'(i)}];
    end

    always @(posedge clk) begin
        for (int i = 0; i < 16; i++)
            if (dmem_wstrb[i])
                mem[{dmem_addr[15:4], 2'(i / 4)}][8*(i % 4) +: 8] <= dmem_wdata[8*i +: 8];
        if (rst_n && !halted && !trapped) begin
            cycles  <= cycles + 1;
            instret <= instret + 32'(retired);
        end
    end

    initial begin
        for (int i = 0; i < WORDS; i++) mem[i] = '0;
        if (!$value$plusargs("hex=%s", hex)) $fatal(1, "missing +hex=FILE");
        $readmemh(hex, mem);
        #12 rst_n = 1;
        while (!halted && !trapped && cycles < 200000) @(negedge clk);
        repeat (20) @(negedge clk);     // a stopped core must stay stopped

        if ($value$plusargs("dump=%s", dump)) begin
            fd = $fopen(dump, "w");
            $fdisplay(fd, "halted %0d trapped %0d instret %0d", halted, trapped, instret);
            for (int i = 0; i < 32; i++) $fdisplay(fd, "x%0d %08x", i, dut.u_regfile.regs[i]);
            for (int i = 0; i < 16; i++) $fdisplay(fd, "v%0d %032x", i, dut.u_vregfile.regs[i]);
            for (int i = 0; i < 16; i++)
                $fdisplay(fd, "acc%0d %08x", i, dut.u_mac.acc[i / 4][i % 4]);
            for (int i = 0; i < WORDS; i++)
                if (mem[i] != 0) $fdisplay(fd, "m%0d %08x", 4 * i, mem[i]);
            $fclose(fd);
        end
        if ($test$plusargs("check")) begin
            if (!halted || dut.u_regfile.regs[10] != 0)
                $fatal(1, "FAIL %s: halted=%0d trapped=%0d a0=%0d", hex, halted, trapped,
                       dut.u_regfile.regs[10]);
            $display("PASS %s: %0d instructions, %0d cycles", hex, instret, cycles);
        end
        $finish;
    end
endmodule
