module imm_gen(
  input wire clk,
  input wire rst,
  
  input wire [31:0] instr_in,
  input wire [2:0] imm_type_in,
  output reg [31:0] imm_out
);
  localparam R = 3'd0;
  localparam I = 3'd1;
  localparam S = 3'd2;
  localparam B = 3'd3;
  localparam U = 3'd4;
  localparam J = 3'd5;
  always@(*)begin
    case (imm_type_in)
      R:begin
        imm_out = 32'd0;
      end
      I:begin
        imm_out = { { 20{instr_in[31]}} , instr_in[31:20] };
      end
      S:begin
        imm_out = { { 20{instr_in[31]}} , instr_in[31:25] , instr_in[11:7] };
      end
      B:begin
        imm_out = { { 19{instr_in[31]} } ,instr_in[31] ,instr_in[7] ,instr_in[30:25] , instr_in[11:8] ,1'b0};
      end
      U:begin
        imm_out = { instr_in[31:12] ,12'd0};
      end
      J:begin
        imm_out = { { 11{instr_in[31]}} , instr_in[31],instr_in[19:12] , instr_in[20] ,instr_in[30:21] ,1'b0};
      end
      default:begin
        imm_out = 32'd0;
      end
    endcase
  end
endmodule 