`timescale 1ns/1ps

module tb_id_stage;
  reg clk;
  reg rst;
  reg [31:0] pc_in;
  reg [31:0] instr_in;
  reg valid_in;
  reg wb_reg_write_in;
  reg [4:0] wb_rd_addr_in;
  reg [31:0] wb_rd_data_in;
  wire [31:0] pc_out, instr_out;
  wire valid_out;
  wire [4:0] rs1_addr_out, rs2_addr_out, rd_addr_out, alu_op_out;
  wire [31:0] rs1_data_out, rs2_data_out, imm_out;
  wire rs1_used_out, rs2_used_out, alu_src2_imm_out;
  wire reg_write_out, illegal_out;
  reg [31:0] expected_regs [0:31];
  integer checks;
  integer i;

  id_stage dut(
    .clk(clk), .rst(rst),
    .pc_in(pc_in), .instr_in(instr_in), .valid_in(valid_in),
    .wb_reg_write_in(wb_reg_write_in),
    .wb_rd_addr_in(wb_rd_addr_in), .wb_rd_data_in(wb_rd_data_in),
    .pc_out(pc_out), .instr_out(instr_out), .valid_out(valid_out),
    .rs1_addr_out(rs1_addr_out), .rs2_addr_out(rs2_addr_out),
    .rs1_data_out(rs1_data_out), .rs2_data_out(rs2_data_out),
    .rs1_used_out(rs1_used_out), .rs2_used_out(rs2_used_out),
    .rd_addr_out(rd_addr_out), .imm_out(imm_out), .alu_op_out(alu_op_out),
    .alu_src2_imm_out(alu_src2_imm_out),
    .reg_write_out(reg_write_out), .illegal_out(illegal_out)
  );

  // 手动走时钟：先检查沿前旁路，再检查沿后存储；输入不在沿上改变。
  task tick;
    begin
      #1; clk = 1;
      #1; clk = 0;
      #1;
    end
  endtask

  task expect32;
    input [255:0] label;
    input [31:0] actual;
    input [31:0] expected;
    begin
      checks = checks + 1;
      if(actual !== expected)begin
        $display("FAIL %0s: instr=%h expected=%h actual=%h",
          label, instr_in, expected, actual);
        $finish_and_return(1);
      end
    end
  endtask

  // 期望控制由测试指令表给出，不复用 DUT 的 decoder 结果。
  task check_instruction;
    input [31:0] instruction;
    input [4:0] expected_op;
    input [31:0] expected_imm;
    // 顺序：立即数选择、使用rs1、使用rs2、写回、非法。
    input [4:0] expected_flags;
    begin
      instr_in = instruction;
      pc_in = pc_in + 32'd4;
      #1;
      expect32("pc", pc_out, pc_in);
      expect32("instruction", instr_out, instruction);
      expect32("valid", {31'd0, valid_out}, {31'd0, (!rst) && valid_in});
      expect32("rs1 address", {27'd0, rs1_addr_out}, {27'd0, instruction[19:15]});
      expect32("rs2 address", {27'd0, rs2_addr_out}, {27'd0, instruction[24:20]});
      expect32("rd address", {27'd0, rd_addr_out}, {27'd0, instruction[11:7]});
      expect32("ALU operation", {27'd0, alu_op_out}, {27'd0, expected_op});
      expect32("immediate", imm_out, expected_imm);
      expect32("controls", {27'd0, alu_src2_imm_out, rs1_used_out,
        rs2_used_out, reg_write_out, illegal_out}, {27'd0, expected_flags});
      // 初始化全部寄存器后，两个原始读口均可与独立参考值比较。
      expect32("rs1 value", rs1_data_out, expected_regs[instruction[19:15]]);
      expect32("rs2 value", rs2_data_out, expected_regs[instruction[24:20]]);
    end
  endtask

  initial begin
    checks = 0;
    clk = 0;
    rst = 1;
    pc_in = 0;
    instr_in = 0;
    valid_in = 0;
    wb_reg_write_in = 0;
    wb_rd_addr_in = 0;
    wb_rd_data_in = 0;
    tick;
    #1;
    expect32("reset controls", {26'd0, valid_out, alu_src2_imm_out,
      rs1_used_out, rs2_used_out, reg_write_out, illegal_out}, 0);
    rst = 0;
    // 译码位置为空时，写回仍应完成；x0 的写入必须被忽略。
    expected_regs[0] = 0;
    for(i = 0; i < 32; i = i + 1)begin
      wb_reg_write_in = 1;
      wb_rd_addr_in = i;
      wb_rd_data_in = 32'h80000000 + i;
      if(i == 1) wb_rd_data_in = 10; // 指南中的 ADDI 示例使用 x1=10。
      if(i != 0) expected_regs[i] = wb_rd_data_in;
      tick;
    end
    wb_reg_write_in = 0;
    valid_in = 1;

    // R 型：全部十种运算，编号不同可以检查组合输出是否及时更新。
    check_instruction(32'h002081b3, 0, 0, 5'b01110);
    check_instruction(32'h402081b3, 1, 0, 5'b01110);
    check_instruction(32'h0020f1b3, 2, 0, 5'b01110);
    check_instruction(32'h0020e1b3, 3, 0, 5'b01110);
    check_instruction(32'h0020c1b3, 4, 0, 5'b01110);
    check_instruction(32'h0020b1b3, 5, 0, 5'b01110);
    check_instruction(32'h002091b3, 6, 0, 5'b01110);
    check_instruction(32'h0020d1b3, 7, 0, 5'b01110);
    check_instruction(32'h0020a1b3, 8, 0, 5'b01110);
    check_instruction(32'h4020d1b3, 9, 0, 5'b01110);
    // I 型：包括立即数正负边界、移位和原始 rs2 编号。
    check_instruction(32'h00508193, 0, 5, 5'b11010);
    check_instruction(32'hfff08193, 0, 32'hffffffff, 5'b11010);
    check_instruction(32'h80008193, 0, 32'hfffff800, 5'b11010);
    check_instruction(32'h7ff08193, 0, 2047, 5'b11010);
    check_instruction(32'h0050f193, 2, 5, 5'b11010);
    check_instruction(32'h0050e193, 3, 5, 5'b11010);
    check_instruction(32'h0050c193, 4, 5, 5'b11010);
    check_instruction(32'h0050b193, 5, 5, 5'b11010);
    check_instruction(32'h00509193, 6, 5, 5'b11010);
    check_instruction(32'h0050d193, 7, 5, 5'b11010);
    check_instruction(32'h0050a193, 8, 5, 5'b11010);
    // SRAI 的原始 I 型立即数含运算编码；执行级使用低 5 位移位量。
    check_instruction(32'h4050d193, 9, 32'h405, 5'b11010);
    check_instruction(32'h00000013, 0, 0, 5'b11010);
    // 非法指令保持 valid，不能误使能写回。
    check_instruction(32'h00000000, 0, 0, 5'b00001);
    check_instruction(32'h022081b3, 0, 0, 5'b00001);
    check_instruction(32'h02509193, 0, 0, 5'b00001);
    check_instruction(32'h00002003, 0, 0, 5'b00001);
    check_instruction(32'hffffffff, 0, 0, 5'b00001);
    valid_in = 0;
    check_instruction(32'h00508193, 0, 5, 5'b00000);
    check_instruction(32'h00000000, 0, 0, 5'b00000);
    rst = 1;
    valid_in = 1;
    check_instruction(32'h00508193, 0, 5, 5'b00000);
    check_instruction(32'h00000000, 0, 0, 5'b00000);
    rst = 0;

    // 两个读口独立覆盖所有寄存器编号。
    for(i = 0; i < 32; i = i + 1)begin
      check_instruction({7'd0, 5'd31 - i[4:0], i[4:0], 3'd0, 5'd3, 7'h33},
        0, 0, 5'b01110);
    end

    instr_in = 32'h001081b3; // ADD x3,x1,x1：两个读口同时命中旁路。
    wb_reg_write_in = 1;
    wb_rd_addr_in = 1;
    wb_rd_data_in = 20;
    #1;
    expect32("rs1 bypass before edge", rs1_data_out, 20);
    expect32("rs2 bypass before edge", rs2_data_out, 20);
    // 没有时钟也应响应写回数据的变化。
    wb_rd_data_in = 21;
    #1;
    expect32("changed bypass rs1", rs1_data_out, 21);
    expect32("changed bypass rs2", rs2_data_out, 21);
    wb_reg_write_in = 0;
    #1;
    expect32("cancelled write rs1", rs1_data_out, expected_regs[1]);
    wb_reg_write_in = 1;
    tick;
    expected_regs[1] = 21;
    wb_reg_write_in = 0;
    #1;
    expect32("stored WB after edge", rs1_data_out, 21);

    instr_in = 32'h002081b3;
    wb_reg_write_in = 1;
    wb_rd_addr_in = 2;
    wb_rd_data_in = 22;
    #1;
    expect32("port1 independent", rs1_data_out, 21);
    expect32("port2 bypass", rs2_data_out, 22);
    tick;
    expected_regs[2] = 22;
    // 复位禁止旁路和写入，同时保留已存值。
    rst = 1;
    wb_rd_data_in = 99;
    #1;
    expect32("reset blocks bypass", rs2_data_out, 22);
    tick;
    rst = 0;
    wb_reg_write_in = 0;
    #1;
    expect32("reset blocks storage", rs2_data_out, 22);

    instr_in = 32'h000001b3; // ADD x3,x0,x0。
    wb_reg_write_in = 1;
    wb_rd_addr_in = 0;
    wb_rd_data_in = 99;
    #1;
    expect32("x0 beats bypass port1", rs1_data_out, 0);
    expect32("x0 beats bypass port2", rs2_data_out, 0);
    tick;
    wb_reg_write_in = 0;
    #1;
    expect32("x0 write ignored", rs1_data_out, 0);

    $display("ALL PASS: %0d ID stage checks completed", checks);
    $finish;
  end

  initial begin
    #10000;
    $display("FAIL: ID stage test timed out");
    $finish_and_return(1);
  end
endmodule
