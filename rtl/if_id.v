module if_id( 
  input wire clk,
  input wire rst,
  input wire flush_in,
  input wire hold_in,
  input wire valid_in,
  input wire [31:0] pc_in,
  input wire [31:0] instr_in,
  output reg [31:0] pc_out,
  output reg [31:0] instr_out,
  output reg  valid_out
);
  always@(posedge clk)begin
    if(rst)begin
      pc_out <=  0;
      instr_out <= 0;
      valid_out <= 0;
    end else if (flush_in)begin
       pc_out <=  0;
      instr_out <= 0;
      valid_out <= 0;
    end else if(hold_in)begin
      pc_out <=  pc_out;
      instr_out <= instr_out;
      valid_out <= valid_out;
    end else begin
      pc_out <=  pc_in;
      instr_out <= instr_in;
      valid_out <= valid_in;
    end
  end

endmodule