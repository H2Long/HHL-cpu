`timescale 1ns/1ps

// 在项目根目录 risc-v-cpu/ 运行：
// iverilog -g2005 -s tb_regfile -o /tmp/tb_regfile.vvp rtl/regfile.v tb/tb_regfile.v
// (cd /tmp && vvp /tmp/tb_regfile.vvp)
// gtkwave /tmp/tb_regfile.vcd
module tb_regfile;
    reg clk;
    reg rst;
    reg we_in;
    reg [31:0] wdata_in;
    reg [4:0] waddr_in;
    reg [4:0] raddr1_in;
    reg [4:0] raddr2_in;
    wire [31:0] rdata1_out;
    wire [31:0] rdata2_out;

    integer checks;
    integer i;

    regfile dut (
        .clk(clk),
        .rst(rst),
        .we_in(we_in),
        .wdata_in(wdata_in),
        .waddr_in(waddr_in),
        .raddr1_in(raddr1_in),
        .raddr2_in(raddr2_in),
        .rdata1_out(rdata1_out),
        .rdata2_out(rdata2_out)
    );

    // 每 5 ns 翻转一次，两个上升沿之间相隔 10 ns。
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // 检查两个读口。!== 还能发现意外的未知值 X。
    // 任何一项不符合预期，立即停止并显示原因。
    task check_outputs;
        input [31:0] expected1;
        input [31:0] expected2;
        input [8*96-1:0] description;
        begin
            checks = checks + 1;
            if ((rdata1_out !== expected1) ||
                (rdata2_out !== expected2)) begin
                $display("FAIL: %0s, time=%0t", description, $time);
                $display("  port1: expected=%h actual=%h",
                         expected1, rdata1_out);
                $display("  port2: expected=%h actual=%h",
                         expected2, rdata2_out);
                $fatal(1, "Register file test failed");
            end
            $display("PASS: %0s", description);
        end
    endtask

    // 在下降沿准备写入，让数据在下一个上升沿之前稳定。
    // 上升沿后稍等，再关闭写使能，避免检查时只看到了旁路。
    task write_register;
        input [4:0] addr;
        input [31:0] data;
        begin
            @(negedge clk);
            we_in = 1'b1;
            waddr_in = addr;
            wdata_in = data;
            @(posedge clk);
            #1;
            we_in = 1'b0;
            #1;
        end
    endtask

    initial begin
        $dumpfile("tb_regfile.vcd");
        $dumpvars(0, tb_regfile);

        checks = 0;
        rst = 1'b1;
        we_in = 1'b0;
        waddr_in = 5'd0;
        wdata_in = 32'd0;
        raddr1_in = 5'd0;
        raddr2_in = 5'd0;

        // 1. 没有初始化其他寄存器，也必须能读出 x0=0。
        #1;
        check_outputs(32'd0, 32'd0, "x0 is zero during reset");
        @(negedge clk);
        rst = 1'b0;

        // 2. 普通写入，关闭旁路后再读；两个读口互不干扰。
        write_register(5'd1, 32'd10);
        write_register(5'd2, 32'd20);
        @(negedge clk);
        raddr1_in = 5'd1;
        raddr2_in = 5'd2;
        #1;
        check_outputs(32'd10, 32'd20, "read x1 and x2 after writes");

        // 不经过上升沿就更换读编号，输出也应随之改变。
        raddr1_in = 5'd2;
        raddr2_in = 5'd1;
        #1;
        check_outputs(32'd20, 32'd10, "read addresses change without a clock edge");

        // 3. 写 x0 无效；即使地址匹配，也不能旁路出非零数据。
        @(negedge clk);
        we_in = 1'b1;
        waddr_in = 5'd0;
        wdata_in = 32'd100;
        raddr1_in = 5'd0;
        raddr2_in = 5'd0;
        #1;
        check_outputs(32'd0, 32'd0, "x0 overrides bypass");
        @(posedge clk);
        #1;
        we_in = 1'b0;
        #1;
        check_outputs(32'd0, 32'd0, "write to x0 is ignored");

        // 4. we=0：不能覆盖原值，也不能启用旁路。
        @(negedge clk);
        waddr_in = 5'd1;
        wdata_in = 32'd99;
        raddr1_in = 5'd1;
        raddr2_in = 5'd2;
        #1;
        check_outputs(32'd10, 32'd20, "disabled write has no bypass");
        @(posedge clk);
        #1;
        check_outputs(32'd10, 32'd20, "disabled write preserves stored values");

        // 5. 上升沿之前两个读口都应得到旁路值。
        // 然后在上升沿之前取消写入，证明旁路不等于已经存入。
        @(negedge clk);
        we_in = 1'b1;
        waddr_in = 5'd1;
        wdata_in = 32'd77;
        raddr1_in = 5'd1;
        raddr2_in = 5'd1;
        #1;
        check_outputs(32'd77, 32'd77, "both ports bypass before a rising edge");
        we_in = 1'b0;
        #1;
        check_outputs(32'd10, 32'd10, "cancelled write has not changed storage");
        @(posedge clk);
        #1;
        check_outputs(32'd10, 32'd10, "cancelled write stays cancelled");

        // 6. 分别检查两个端口的旁路，另一个端口仍读原有数据。
        write_register(5'd3, 32'd30);
        @(negedge clk);
        we_in = 1'b1;
        waddr_in = 5'd3;
        wdata_in = 32'd300;
        raddr1_in = 5'd3;
        raddr2_in = 5'd2;
        #1;
        check_outputs(32'd300, 32'd20, "port1 bypass only");
        raddr1_in = 5'd1;
        raddr2_in = 5'd3;
        #1;
        check_outputs(32'd10, 32'd300, "port2 bypass only");
        raddr1_in = 5'd3;
        #1;
        check_outputs(32'd300, 32'd300, "both ports bypass the same write");
        @(posedge clk);
        #1;
        we_in = 1'b0;
        #1;
        check_outputs(32'd300, 32'd300, "new data remains after bypass is disabled");

        // 7. 复位不清零已有数据，但必须阻止写入和旁路。
        @(negedge clk);
        rst = 1'b1;
        we_in = 1'b1;
        waddr_in = 5'd1;
        wdata_in = 32'd999;
        raddr1_in = 5'd1;
        raddr2_in = 5'd2;
        #1;
        check_outputs(32'd10, 32'd20, "reset blocks bypass and preserves old data");
        @(posedge clk);
        #1;
        check_outputs(32'd10, 32'd20, "reset blocks storage updates");
        @(negedge clk);
        we_in = 1'b0;
        rst = 1'b0;
        #1;
        check_outputs(32'd10, 32'd20, "old data remains after reset is released");

        // 8. 边界数据：全零、全一、只有最高位为一。
        write_register(5'd4, 32'h00000000);
        write_register(5'd5, 32'hffffffff);
        write_register(5'd31, 32'h80000000);
        @(negedge clk);
        raddr1_in = 5'd4;
        raddr2_in = 5'd5;
        #1;
        check_outputs(32'h00000000, 32'hffffffff, "zero and all-one values");
        raddr1_in = 5'd31;
        raddr2_in = 5'd3;
        #1;
        check_outputs(32'h80000000, 32'd300, "highest address and unrelated register preserved");

        // 9. 每个非零编号写入不同数据，再用两个端口逐项读回。
        // 防止部分编号选错位置；先全部写完，避免读取未初始化项。
        for (i = 1; i < 32; i = i + 1)
            write_register(i, 32'h12340000 + i);

        for (i = 1; i < 32; i = i + 1) begin
            @(negedge clk);
            raddr1_in = i;
            raddr2_in = 32 - i;
            #1;
            check_outputs(32'h12340000 + i,
                          32'h12340000 + (32 - i),
                          "all register addresses, two independent ports");
        end

        $display("ALL PASS: %0d checks completed", checks);
        $finish;
    end

    // 有问题导致一直等待时，明确报错退出。
    initial begin
        #10000;
        $fatal(1, "Timeout: simulation did not finish");
    end
endmodule
