module alu(
  //input wire clk
  //input wire rst,
  
  input wire [31:0] data1_in,
  input wire [31:0] data2_in,
  
  input wire [4:0] alu_op_in, // 选择 10 种基础运算
  
  output reg [31:0] data_out
);

  localparam [4:0] ALU_ADD  = 5'd0; // 加法
  localparam [4:0] ALU_SUB  = 5'd1; // 减法
  localparam [4:0] ALU_AND  = 5'd2; // 按位与
  localparam [4:0] ALU_OR   = 5'd3; // 按位或
  localparam [4:0] ALU_XOR  = 5'd4; // 按位异或
  localparam [4:0] ALU_SLTU = 5'd5; // 无符号小于比较
  localparam [4:0] ALU_SLL  = 5'd6; // 逻辑左移
  localparam [4:0] ALU_SRL  = 5'd7; // 逻辑右移，左侧补零
  localparam [4:0] ALU_SLT  = 5'd8; // 有符号小于比较
  localparam [4:0] ALU_SRA  = 5'd9; // 算术右移，左侧补符号位
  
  always@(*)begin 
    case(alu_op_in)
      ALU_ADD:begin
        data_out = data1_in + data2_in;
      end
      ALU_SUB:begin
        data_out = data1_in - data2_in;
      end
      ALU_AND:begin
        data_out = data1_in & data2_in;
      end
      ALU_OR:begin
        data_out = data1_in | data2_in;
      end
      ALU_XOR:begin
        data_out = data1_in ^ data2_in;
      end
      ALU_SLTU:begin
        if(data1_in<data2_in)begin
          data_out = 32'd1;
        end else begin
          data_out = 32'd0;
        end
      end
      ALU_SLL:begin
        data_out = data1_in << data2_in[4:0];
      end
      ALU_SRL:begin
        data_out = data1_in >> data2_in[4:0];
      end
      ALU_SLT:begin
        if($signed(data1_in)<$signed(data2_in))begin
          data_out = 32'd1;
        end else begin
          data_out = 32'd0;
        end
      end
      ALU_SRA:begin
        data_out = $signed(data1_in) >>> data2_in[4:0];
      end
      
      default:begin
      data_out = 32'd0;
      end
    endcase
  end

endmodule
