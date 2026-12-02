module if_stage(
  input wire clk,
  input wire rst,                         // 高电平同步复位

  // 与 PC 模块相连
  input wire [31:0] pc_in,                // 本次准备取指的地址
  output reg pc_step_out,                 // 请求被接收，通知 PC 加 4

  // 与 IF/ID 相连
  input wire hold_in,                     // 1：IF/ID 暂时不能接收
  output reg [31:0] instr_out,            // 准备交给 IF/ID 的指令
  output reg [31:0] pc_out,                // 这条指令对应的地址
  output reg valid_out,                   // 1：这里有指令可以交出

  // 向指令存储器提出请求
  output reg imem_req_valid_out,          // 1：正在请求一条指令
  output reg [31:0] imem_req_addr_out,     // 请求的地址，等待接收时保持稳定
  input wire imem_req_ready_in,           // 1：存储器能够接收请求

  // 接收指令存储器返回的结果
  input wire imem_rsp_valid_in,           // 1：请求的指令已返回
  input wire [31:0] imem_rsp_instr_in      // 返回的指令数据
);
  always@(posedge clk)begin
    
    
  end
endmodule
