module id_ex(
  input wire clk,
  input wire rst,
  input wire flush_in,
  input wire hold_in,

  // id_stage 提供当前准备好的整包信息。
  input wire [31:0] pc_in,
  input wire [31:0] instr_in,
  input wire valid_in,
  input wire [4:0] rs1_addr_in,
  input wire [4:0] rs2_addr_in,
  input wire [31:0] rs1_data_in,
  input wire [31:0] rs2_data_in,
  input wire rs1_used_in,
  input wire rs2_used_in,
  input wire [4:0] rd_addr_in,
  input wire [31:0] imm_in,
  input wire [4:0] alu_op_in,
  input wire alu_src2_imm_in,
  input wire reg_write_in,
  input wire illegal_in,

  // 保存后交给执行级；输出本身就是保存位置。
  output reg [31:0] pc_out,
  output reg [31:0] instr_out,
  output reg valid_out,
  output reg [4:0] rs1_addr_out,
  output reg [4:0] rs2_addr_out,
  output reg [31:0] rs1_data_out,
  output reg [31:0] rs2_data_out,
  output reg rs1_used_out,
  output reg rs2_used_out,
  output reg [4:0] rd_addr_out,
  output reg [31:0] imm_out,
  output reg [4:0] alu_op_out,
  output reg alu_src2_imm_out,
  output reg reg_write_out,
  output reg illegal_out
);

  // 与 IF/ID 一致：复位 > 清除 > 保持 > 装入整包输入。
  always@(posedge clk)begin
    if(rst)begin
      pc_out <=  0;
      instr_out <= 0;
      valid_out <= 0;
      rs1_addr_out <= 0;
      rs2_addr_out <= 0;
      rs1_data_out <= 0;
      rs2_data_out <= 0;
      rs1_used_out <= 0;
      rs2_used_out <= 0;
      rd_addr_out <= 0;
      imm_out <= 0;
      alu_op_out <= 0;
      alu_src2_imm_out <= 0;
      reg_write_out<= 0;
      illegal_out <= 0;
    end else if (flush_in)begin
      pc_out <=  0;
      instr_out <= 0;
      valid_out <= 0;
      rs1_addr_out <= 0;
      rs2_addr_out <= 0;
      rs1_data_out <= 0;
      rs2_data_out <= 0;
      rs1_used_out <= 0;
      rs2_used_out <= 0;
      rd_addr_out <= 0;
      imm_out <= 0;
      alu_op_out <= 0;
      alu_src2_imm_out <= 0;
      reg_write_out<= 0;
      illegal_out <= 0;
    end else if(hold_in)begin
      // 数据与控制一起保持，避免混入下一条指令的信息。
      pc_out <=  pc_out;
      instr_out <= instr_out;
      valid_out <= valid_out;
      rs1_addr_out <= rs1_addr_out;
      rs2_addr_out <= rs2_addr_out;
      rs1_data_out <= rs1_data_out;
      rs2_data_out <= rs2_data_out;
      rs1_used_out <= rs1_used_out;
      rs2_used_out <= rs2_used_out;
      rd_addr_out <= rd_addr_out;
      imm_out <= imm_out;
      alu_op_out <= alu_op_out;
      alu_src2_imm_out <= alu_src2_imm_out;
      reg_write_out <= reg_write_out;
      illegal_out <= illegal_out;
    end else begin
      // valid_in=0 也正常装入，清掉上一条指令的有效标志。
      pc_out <=  pc_in;
      instr_out <= instr_in;
      valid_out <= valid_in;
      rs1_addr_out <= rs1_addr_in;
      rs2_addr_out <= rs2_addr_in;
      rs1_data_out <= rs1_data_in;
      rs2_data_out <= rs2_data_in;
      rs1_used_out <= rs1_used_in;
      rs2_used_out <= rs2_used_in;
      rd_addr_out <= rd_addr_in;
      imm_out <= imm_in;
      alu_op_out <= alu_op_in;
      alu_src2_imm_out <= alu_src2_imm_in;
      reg_write_out <= reg_write_in;
      illegal_out <= illegal_in;
    end
  end


endmodule
