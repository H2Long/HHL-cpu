module id_stage(
  input wire clk,                         // 时钟，供寄存器堆写入使用
  input wire rst,                         // 高电平复位

  // IF/ID 提供当前要译码的指令。
  input wire [31:0] pc_in,                 // 当前指令的原地址
  input wire [31:0] instr_in,              // 当前指令的机器码
  input wire valid_in,                     // 1：当前有一条待处理指令

  // 后端提供较老指令已经完成的写回结果。
  input wire wb_reg_write_in,              // 1：现在允许写回寄存器
  input wire [4:0] wb_rd_addr_in,           // 现在要写入的寄存器编号
  input wire [31:0] wb_rd_data_in,          // 现在要写入的数据

  output wire [31:0] pc_out,               // 当前指令的原地址
  output wire [31:0] instr_out,            // 当前指令的机器码
  output wire valid_out,                   // 1：输出包含一条有效指令
  
  
  output wire [4:0] rs1_addr_out,          // 第一个源寄存器编号
  output wire [4:0] rs2_addr_out,          // 第二个源寄存器编号
  output wire [31:0] rs1_data_out,         // 第一个源寄存器读值
  output wire [31:0] rs2_data_out,         // 第二个源寄存器读值
  output wire rs1_used_out,                // 1：当前指令使用第一个源寄存器
  output wire rs2_used_out,                // 1：当前指令使用第二个源寄存器
  output wire [4:0] rd_addr_out,           // 当前指令将来的目的寄存器编号
  output wire [31:0] imm_out,              // 扩展后的立即数
  output wire [4:0] alu_op_out,            // ALU 运算类型
  output wire alu_src2_imm_out,            // 1：选立即数；0：选第二个寄存器值
  output wire reg_write_out,               // 1：当前指令将来需要写回
  output wire illegal_out                  // 1：当前有效指令的编码不受支持
);
  wire [2:0] imm_type;
  wire dec_rs1_used;
  wire dec_rs2_used;
  wire dec_alu_src2_imm;
  wire dec_reg_write;
  wire dec_illegal;

  decoder u_decoder(
    .instr_in(instr_in),
    .rs1_addr_out(rs1_addr_out),
    .rs2_addr_out(rs2_addr_out),
    .rd_addr_out(rd_addr_out),
    .alu_op_out(alu_op_out),
    .imm_type_out(imm_type),
    .alu_src2_imm_out(dec_alu_src2_imm),
    .rs1_used_out(dec_rs1_used),
    .rs2_used_out(dec_rs2_used),
    .reg_write_out(dec_reg_write),
    .illegal_out(dec_illegal)
  );
  imm_gen u_imm_gen(
    .clk(clk),
    .rst(rst),
    .instr_in(instr_in),
    .imm_type_in(imm_type),
    .imm_out(imm_out)
  );

  regfile u_regfile(
    .clk(clk),
    .rst(rst),
    .we_in(wb_reg_write_in),
    .wdata_in(wb_rd_data_in),
    .waddr_in(wb_rd_addr_in),
    .raddr1_in(rs1_addr_out),
    .raddr2_in(rs2_addr_out),
    .rdata1_out(rs1_data_out),
    .rdata2_out(rs2_data_out)
  );
  always@(*)begin
  
    //传递原地址和指令
    pc_out = pc_in;
    instr_out = instr_in;
    valid_out =(!rst) & valid_in;
    
    rs1_used_out = valid_out && (!dec_illegal) && dec_rs1_used;//控制线经过控制
    rs2_used_out = valid_out && (!dec_illegal) && dec_rs2_used;
    alu_src2_imm_out = valid_out && (!dec_illegal) && dec_alu_src2_imm;
    reg_write_out = valid_out && (!dec_illegal) && dec_reg_write;
    illegal_out = valid_out && dec_illegal;



  end
 

endmodule
