`timescale 1ns/1ps

module tb_id_ex_chain;
  reg clk, rst;
  reg front_hold, front_flush, ex_hold, ex_flush;
  reg [31:0] fetch_pc, fetch_instr;
  reg fetch_valid;
  reg wb_write;
  reg [4:0] wb_addr;
  reg [31:0] wb_data;
  wire [31:0] id_pc, id_instr;
  wire id_valid;
  wire [185:0] actual;
  reg [185:0] packet_a, packet_b;
  integer checks;
  wire [31:0] dec_pc;
  wire [31:0] dec_instr;
  wire dec_valid;
  wire [4:0] dec_rs1_addr;
  wire [4:0] dec_rs2_addr;
  wire [31:0] dec_rs1_data;
  wire [31:0] dec_rs2_data;
  wire dec_rs1_used;
  wire dec_rs2_used;
  wire [4:0] dec_rd_addr;
  wire [31:0] dec_imm;
  wire [4:0] dec_alu_op;
  wire dec_alu_src2_imm;
  wire dec_reg_write;
  wire dec_illegal;
  wire [31:0] ex_pc;
  wire [31:0] ex_instr;
  wire ex_valid;
  wire [4:0] ex_rs1_addr;
  wire [4:0] ex_rs2_addr;
  wire [31:0] ex_rs1_data;
  wire [31:0] ex_rs2_data;
  wire ex_rs1_used;
  wire ex_rs2_used;
  wire [4:0] ex_rd_addr;
  wire [31:0] ex_imm;
  wire [4:0] ex_alu_op;
  wire ex_alu_src2_imm;
  wire ex_reg_write;
  wire ex_illegal;

  if_id u_if_id(
    .clk(clk), .rst(rst), .flush_in(front_flush), .hold_in(front_hold),
    .pc_in(fetch_pc), .instr_in(fetch_instr), .valid_in(fetch_valid),
    .pc_out(id_pc), .instr_out(id_instr), .valid_out(id_valid)
  );

  id_stage u_id_stage(
    .clk(clk), .rst(rst), .pc_in(id_pc), .instr_in(id_instr), .valid_in(id_valid),
    .wb_reg_write_in(wb_write), .wb_rd_addr_in(wb_addr), .wb_rd_data_in(wb_data),
    .pc_out(dec_pc),
    .instr_out(dec_instr),
    .valid_out(dec_valid),
    .rs1_addr_out(dec_rs1_addr),
    .rs2_addr_out(dec_rs2_addr),
    .rs1_data_out(dec_rs1_data),
    .rs2_data_out(dec_rs2_data),
    .rs1_used_out(dec_rs1_used),
    .rs2_used_out(dec_rs2_used),
    .rd_addr_out(dec_rd_addr),
    .imm_out(dec_imm),
    .alu_op_out(dec_alu_op),
    .alu_src2_imm_out(dec_alu_src2_imm),
    .reg_write_out(dec_reg_write),
    .illegal_out(dec_illegal)
  );

  id_ex u_id_ex(
    .clk(clk), .rst(rst), .flush_in(ex_flush), .hold_in(ex_hold),
    .pc_in(dec_pc), .pc_out(ex_pc),
    .instr_in(dec_instr), .instr_out(ex_instr),
    .valid_in(dec_valid), .valid_out(ex_valid),
    .rs1_addr_in(dec_rs1_addr), .rs1_addr_out(ex_rs1_addr),
    .rs2_addr_in(dec_rs2_addr), .rs2_addr_out(ex_rs2_addr),
    .rs1_data_in(dec_rs1_data), .rs1_data_out(ex_rs1_data),
    .rs2_data_in(dec_rs2_data), .rs2_data_out(ex_rs2_data),
    .rs1_used_in(dec_rs1_used), .rs1_used_out(ex_rs1_used),
    .rs2_used_in(dec_rs2_used), .rs2_used_out(ex_rs2_used),
    .rd_addr_in(dec_rd_addr), .rd_addr_out(ex_rd_addr),
    .imm_in(dec_imm), .imm_out(ex_imm),
    .alu_op_in(dec_alu_op), .alu_op_out(ex_alu_op),
    .alu_src2_imm_in(dec_alu_src2_imm), .alu_src2_imm_out(ex_alu_src2_imm),
    .reg_write_in(dec_reg_write), .reg_write_out(ex_reg_write),
    .illegal_in(dec_illegal), .illegal_out(ex_illegal)
  );
  assign actual = {ex_pc, ex_instr, ex_valid, ex_rs1_addr, ex_rs2_addr, ex_rs1_data, ex_rs2_data, ex_rs1_used, ex_rs2_used, ex_rd_addr, ex_imm, ex_alu_op, ex_alu_src2_imm, ex_reg_write, ex_illegal};

  task tick;
    begin
      #1; clk = 1;
      #1; clk = 0;
      #1;
    end
  endtask

  task check;
    input [185:0] expected;
    input [255:0] label;
    begin
      checks = checks + 1;
      if(actual !== expected)begin
        $display("FAIL chain %0s expected=%h actual=%h", label, expected, actual);
        $finish_and_return(1);
      end
    end
  endtask

  initial begin
    clk = 0; rst = 1;
    front_hold = 0; front_flush = 0; ex_hold = 0; ex_flush = 0;
    fetch_pc = 0; fetch_instr = 0; fetch_valid = 0;
    wb_write = 0; wb_addr = 0; wb_data = 0;
    checks = 0;
    tick;
    check(0, "reset");
    rst = 0;
    // 为 ADDI 的两个原始读口建立确定值。
    wb_write = 1; wb_addr = 1; wb_data = 10; tick;
    wb_addr = 5; wb_data = 50; tick;
    wb_addr = 6; wb_data = 60; tick;
    wb_write = 0;
    packet_a = {32'd0, 32'h00508193, 1'b1, 5'd1, 5'd5,
      32'd10, 32'd50, 1'b1, 1'b0, 5'd3, 32'd5, 5'd0, 1'b1, 1'b1, 1'b0};
    packet_b = {32'd4, 32'h00608213, 1'b1, 5'd1, 5'd6,
      32'd10, 32'd60, 1'b1, 1'b0, 5'd4, 32'd6, 5'd0, 1'b1, 1'b1, 1'b0};
    // 本沿 IF/ID 接收 A，id_ex 只能采样沿前的空位置。
    fetch_pc = 0; fetch_instr = 32'h00508193; fetch_valid = 1;
    tick;
    check(0, "A just entered IF/ID");
    fetch_pc = 4; fetch_instr = 32'h00608213;
    tick;
    check(packet_a, "A captured while IF/ID loads B");
    // 后端等待：两个保存位置都保持；读值因写回变化，已存 A 不变。
    front_hold = 1; ex_hold = 1;
    wb_write = 1; wb_addr = 1; wb_data = 99;
    #1;
    check(packet_a, "WB changes input but not stored A");
    tick;
    check(packet_a, "hold during WB");
    wb_write = 0;
    tick;
    check(packet_a, "continued hold");
    front_hold = 0; ex_hold = 0;
    fetch_valid = 0;
    // 解除保持后，B 采样更新后的 x1=99。
    packet_b = {32'd4, 32'h00608213, 1'b1, 5'd1, 5'd6,
      32'd99, 32'd60, 1'b1, 1'b0, 5'd4, 32'd6, 5'd0, 1'b1, 1'b1, 1'b0};
    tick;
    check(packet_b, "release captures B");
    tick;
    check({32'd4, 32'h00608213, 1'b0, 5'd1, 5'd6,
      32'd99, 32'd60, 1'b0, 1'b0, 5'd4, 32'd6, 5'd0, 1'b0, 1'b0, 1'b0},
      "invalid slot replaces B");
    front_flush = 1; ex_flush = 1; front_hold = 1; ex_hold = 1;
    tick;
    check(0, "flush overrides hold");
    front_flush = 0; ex_flush = 0; front_hold = 0; ex_hold = 0;
    fetch_pc = 8; fetch_instr = 0; fetch_valid = 1;
    tick; tick;
    check({32'd8, 32'd0, 1'b1, 5'd0, 5'd0,
      32'd0, 32'd0, 1'b0, 1'b0, 5'd0, 32'd0, 5'd0, 1'b0, 1'b0, 1'b1},
      "illegal instruction retains PC and valid");
    // A 到达译码后，较老指令同时写回 x1=123，id_ex 采样旁路值。
    fetch_pc = 0; fetch_instr = 32'h00508193;
    tick;
    wb_write = 1; wb_addr = 1; wb_data = 123;
    fetch_pc = 4; fetch_instr = 32'h00608213;
    tick;
    check({32'd0, 32'h00508193, 1'b1, 5'd1, 5'd5,
      32'd123, 32'd50, 1'b1, 1'b0, 5'd3, 32'd5, 5'd0, 1'b1, 1'b1, 1'b0},
      "capture same-edge WB bypass");
    wb_write = 0;
    $display("ALL PASS: %0d IF/ID + ID + ID/EX connection checks completed", checks);
    $finish;
  end

  initial begin
    #10000;
    $display("FAIL: ID/EX chain test timed out");
    $finish_and_return(1);
  end
endmodule
