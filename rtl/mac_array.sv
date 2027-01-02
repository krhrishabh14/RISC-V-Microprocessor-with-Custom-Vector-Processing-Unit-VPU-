// 4x4 array of multiply-accumulate cells for signed 8-bit matrices.
//
// `start` begins acc += A * B, where A and B hold 16 bytes in row-major order.
// Cycle k adds the outer product of column k of A and row k of B, so each of
// the 16 cells does one multiplication per cycle and the product takes four.
// A and B must stay stable until `done`, which is high in the fourth cycle.
module mac_array (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         clear,
    input  logic         start,
    input  logic [127:0] a,
    input  logic [127:0] b,
    output logic         done,
    input  logic [1:0]   row,
    output logic [127:0] row_data
);
    logic [1:0]  k;
    logic [31:0] acc [0:3][0:3];

    assign done = start && k == 2'd3;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)     k <= '0;
        else if (start) k <= k + 2'd1;
    end

    for (genvar i = 0; i < 4; i++) begin : g_row
        for (genvar j = 0; j < 4; j++) begin : g_col
            logic signed [7:0]  a_ik, b_kj;
            logic signed [15:0] product;
            assign a_ik    = a[8*(4*i + 32'(k)) +: 8];
            assign b_kj    = b[8*(4*32'(k) + j) +: 8];
            assign product = a_ik * b_kj;

            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n)     acc[i][j] <= '0;
                else if (clear) acc[i][j] <= '0;
                else if (start) acc[i][j] <= acc[i][j] + 32'(product);
            end
        end
        assign row_data[32*i +: 32] = acc[row][i];
    end
endmodule
