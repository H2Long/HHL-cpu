module ex_stage(
  // 全部来自 id_ex 保存后的输出。
  input wire [31:0] pc_in,
  input wire [31:0] instr_in,
  input wire valid_in,
  input wire [31:0] rs1_data_in,
  input wire [31:0] rs2_data_in,
  input wire [31:0] imm_in,
  input wire [4:0] alu_op_in,
  input wire alu_src2_imm_in,
  input wire [4:0] rd_addr_in,
  input wire reg_write_in,
  input wire illegal_in,

  // 后续由 EX/MEM 保存。
  output reg [31:0] pc_out,
  output reg [31:0] instr_out,
  output reg valid_out,
  output reg [31:0] alu_result_out,
  output reg [4:0] rd_addr_out,
  output reg reg_write_out,
  output reg illegal_out
);
  reg [31:0] dec_data2;
  wire [31:0] dec_data_out;

  alu u_alu(
    .data1_in(rs1_data_in),
    .data2_in(dec_data2),
    .alu_op_in(alu_op_in),
    .data_out(dec_data_out)
  );

  always@(*)begin
    pc_out = pc_in;
    instr_out = instr_in;
    valid_out = valid_in;
    rd_addr_out = rd_addr_in;

    if(alu_src2_imm_in)begin
      dec_data2 = imm_in;
    end else begin
      dec_data2 = rs2_data_in;
    end
    alu_result_out = dec_data_out;

    // 有效非法指令继续携带错误标志，但不能请求写回。
    reg_write_out = valid_in && (!illegal_in) && reg_write_in;
    illegal_out = valid_in && illegal_in;
  end

endmodule
