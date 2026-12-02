module regfile(
    input wire clk,
    input wire rst,

    input wire we_in,
    input wire [31:0] wdata_in,
    input wire [4:0] waddr_in,

    input wire [4:0] raddr1_in,
    input wire [4:0] raddr2_in,
    output reg [31:0] rdata1_out,
    output reg [31:0] rdata2_out
);
    reg [31:0] regfile [0:31];//宽度 名称 数量
    reg write_ok;
    always @(posedge clk) begin
        if (write_ok) begin
            regfile[waddr_in] <= wdata_in;
        end
    end
    always @(*) begin
        
        write_ok = (!rst) && (we_in) && (waddr_in != 5'd0);

        if (raddr1_in == 5'd0) begin
            rdata1_out = 32'd0;
        end else if((write_ok)&&(raddr1_in == waddr_in))begin //注意判断写入的有效性与否,否则写入无效也会会输出wdata
            rdata1_out = wdata_in;
        end else begin
            rdata1_out = regfile[raddr1_in];
        end


        if (raddr2_in == 5'd0) begin
            rdata2_out =32'd0;
        end else if ((write_ok)&&(raddr2_in == waddr_in))begin
            rdata2_out = wdata_in;
        end else begin
            rdata2_out = regfile[raddr2_in];
        end
    end
endmodule
