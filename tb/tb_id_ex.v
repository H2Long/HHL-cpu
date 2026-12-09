`timescale 1ns/1ps

module tb_id_ex;
  localparam PACK_WIDTH = 186;
  reg clk, rst, flush_in, hold_in;
  reg [PACK_WIDTH-1:0] stimulus;
  wire [PACK_WIDTH-1:0] actual;
  reg [PACK_WIDTH-1:0] expected_q;
  reg [PACK_WIDTH-1:0] pattern;
  integer checks, i;

  wire [31:0] pc_in, pc_out;
  wire [31:0] instr_in, instr_out;
  wire valid_in, valid_out;
  wire [4:0] rs1_addr_in, rs1_addr_out;
  wire [4:0] rs2_addr_in, rs2_addr_out;
  wire [31:0] rs1_data_in, rs1_data_out;
  wire [31:0] rs2_data_in, rs2_data_out;
  wire rs1_used_in, rs1_used_out;
  wire rs2_used_in, rs2_used_out;
  wire [4:0] rd_addr_in, rd_addr_out;
  wire [31:0] imm_in, imm_out;
  wire [4:0] alu_op_in, alu_op_out;
  wire alu_src2_imm_in, alu_src2_imm_out;
  wire reg_write_in, reg_write_out;
  wire illegal_in, illegal_out;

  // 打包只用于测试比较；每一位都用 !== 检查，未知值不会误通过。
  assign {pc_in, instr_in, valid_in, rs1_addr_in, rs2_addr_in, rs1_data_in, rs2_data_in, rs1_used_in, rs2_used_in, rd_addr_in, imm_in, alu_op_in, alu_src2_imm_in, reg_write_in, illegal_in} = stimulus;
  assign actual = {pc_out, instr_out, valid_out, rs1_addr_out, rs2_addr_out, rs1_data_out, rs2_data_out, rs1_used_out, rs2_used_out, rd_addr_out, imm_out, alu_op_out, alu_src2_imm_out, reg_write_out, illegal_out};

  id_ex dut(
    .clk(clk), .rst(rst), .flush_in(flush_in), .hold_in(hold_in),
    .pc_in(pc_in), .pc_out(pc_out),
    .instr_in(instr_in), .instr_out(instr_out),
    .valid_in(valid_in), .valid_out(valid_out),
    .rs1_addr_in(rs1_addr_in), .rs1_addr_out(rs1_addr_out),
    .rs2_addr_in(rs2_addr_in), .rs2_addr_out(rs2_addr_out),
    .rs1_data_in(rs1_data_in), .rs1_data_out(rs1_data_out),
    .rs2_data_in(rs2_data_in), .rs2_data_out(rs2_data_out),
    .rs1_used_in(rs1_used_in), .rs1_used_out(rs1_used_out),
    .rs2_used_in(rs2_used_in), .rs2_used_out(rs2_used_out),
    .rd_addr_in(rd_addr_in), .rd_addr_out(rd_addr_out),
    .imm_in(imm_in), .imm_out(imm_out),
    .alu_op_in(alu_op_in), .alu_op_out(alu_op_out),
    .alu_src2_imm_in(alu_src2_imm_in), .alu_src2_imm_out(alu_src2_imm_out),
    .reg_write_in(reg_write_in), .reg_write_out(reg_write_out),
    .illegal_in(illegal_in), .illegal_out(illegal_out)
  );

  task expect_packet;
    input [PACK_WIDTH-1:0] expected;
    input [255:0] label;
    begin
      checks = checks + 1;
      if(actual !== expected)begin
        $display("FAIL %0s expected=%h actual=%h", label, expected, actual);
        $finish_and_return(1);
      end
    end
  endtask

  // 由场景明确传入沿后的预期，沿前和下降沿均必须保持原保存值。
  task cycle;
    input [PACK_WIDTH-1:0] expected_after;
    begin
      #1;
      expect_packet(expected_q, "before rising edge");
      clk = 1;
      #1;
      expect_packet(expected_after, "after rising edge");
      expected_q = expected_after;
      clk = 0;
      #1;
      expect_packet(expected_q, "after falling edge");
    end
  endtask

  initial begin
    checks = 0;
    clk = 0;
    rst = 1;
    flush_in = 0;
    hold_in = 0;
    stimulus = 0;
    // 第一个复位沿前没有初始化保证，因此先建立确定状态。
    #1; clk = 1;
    #1; clk = 0;
    expected_q = 0;
    expect_packet(0, "initial reset");
    rst = 0;
    pattern = {32'h12345678, 32'h00508193, 1'b1, 5'd1, 5'd5,
      32'd10, 32'd50, 1'b1, 1'b0, 5'd3, 32'd5, 5'd0, 1'b1, 1'b1, 1'b0};
    stimulus = pattern;
    cycle(pattern);
    // 控制信号在一拍中途变化，不应立即清零或改动输出。
    stimulus = ~pattern;
    rst = 1;
    #1; expect_packet(pattern, "synchronous reset before edge");
    cycle(0);
    rst = 0;
    stimulus = pattern;
    cycle(pattern);
    flush_in = 1;
    #1; expect_packet(pattern, "synchronous flush before edge");
    cycle(0);
    flush_in = 0;

    // 穷举 rst/flush/hold 八种组合，每次先装入非零数据。
    for(i = 0; i < 8; i = i + 1)begin
      rst = 0; flush_in = 0; hold_in = 0;
      stimulus = pattern;
      cycle(pattern);
      {rst, flush_in, hold_in} = i[2:0];
      stimulus = ~pattern;
      case(i)
        0: cycle(~pattern);
        1: cycle(pattern);
        default: cycle(0);
      endcase
    end
    rst = 0; flush_in = 0; hold_in = 0;
    // 逐位传播，覆盖所有字段及高位，不依赖某个示例恰好为零。
    for(i = 0; i < PACK_WIDTH; i = i + 1)begin
      stimulus = {{(PACK_WIDTH-1){1'b0}}, 1'b1} << i;
      cycle(stimulus);
    end
    stimulus = {PACK_WIDTH{1'b1}};
    cycle(stimulus);
    hold_in = 1;
    stimulus = 0;
    cycle({PACK_WIDTH{1'b1}});
    cycle({PACK_WIDTH{1'b1}});
    hold_in = 0;
    // valid=0 仍装入原始数据，不保留旧 valid，也不强制清空其他字段。
    stimulus = {32'd4, 32'h00608213, 1'b0, 5'd1, 5'd6,
      32'd10, 32'd60, 1'b0, 1'b0, 5'd4, 32'd6, 5'd0, 1'b0, 1'b0, 1'b0};
    cycle(stimulus);
    hold_in = 1;
    pattern = stimulus;
    stimulus = ~stimulus;
    cycle(pattern);
    hold_in = 0;
    // 合法 NOP 与有效非法指令都要保存 valid，非法指令还要保留 PC。
    stimulus = {32'd8, 32'h00000013, 1'b1, 5'd0, 5'd0,
      32'd0, 32'd0, 1'b1, 1'b0, 5'd0, 32'd0, 5'd0, 1'b1, 1'b1, 1'b0};
    cycle(stimulus);
    stimulus = {32'd12, 32'h00000000, 1'b1, 5'd0, 5'd0,
      32'd0, 32'd0, 1'b0, 1'b0, 5'd0, 32'd0, 5'd0, 1'b0, 1'b0, 1'b1};
    cycle(stimulus);
    // 未使用读口中的 X 也应如实保存，不能污染其他字段。
    stimulus = {32'd0, 32'h00508193, 1'b1, 5'd1, 5'd5,
      32'd10, 32'hxxxxxxxx, 1'b1, 1'b0, 5'd3, 32'd5, 5'd0, 1'b1, 1'b1, 1'b0};
    cycle(stimulus);
    $display("ALL PASS: %0d ID/EX standalone checks completed", checks);
    $finish;
  end

  initial begin
    #10000;
    $display("FAIL: ID/EX standalone test timed out");
    $finish_and_return(1);
  end
endmodule
