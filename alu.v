module alu(
  //input wire clk
  //input wire rst,
  
  input wire [31:0] data1_in,
  input wire [31:0] data2_in,
  
  input wire [4:0] alu_op_in,//支持四操作
  
  output reg [31:0] data_out
);

  localparam ADD = 5'd0;
  localparam SUB = 5'd1;
  localparam BITWISE_AND = 5'd2;
  localparam BITWISE_OR = 5'd3;
  localparam BITWISE_XOR = 5'd4;
  localparam COMPARE = 5'd5;
  localparam LEFT_SHIFT = 5'd6;
  localparam RIGHT_SHIFT = 5'd7;
  always@(*)begin 
    case(alu_op_in)
      ADD:begin
        data_out = data1_in + data2_in;
      end
      SUB:begin
        data_out = data1_in - data2_in;
      end
      BITWISE_AND:begin
        data_out = data1_in & data2_in;
      end
      BITWISE_OR:begin
        data_out = data1_in | data2_in;
      end
      BITWISE_XOR:begin
        data_out = data1_in ^ data2_in;
      end
      COMPARE:begin
        if(data1_in<data2_in)begin
          data_out = 32'd1;
        end else begin
          data_out = 32'd0;
        end
      end
      LEFT_SHIFT:begin
        data_out = data1_in << data2_in[4:0];
      end
      RIGHT_SHIFT:begin
        data_out = data1_in >> data2_in[4:0];
      end
      default:begin
      data_out = 32'd0;
      end
    endcase
  end

endmodule