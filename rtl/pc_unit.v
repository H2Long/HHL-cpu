module pc_unit(
  input wire  clk,
  input wire  rst,
  input wire  step_in,
  input wire  jump_in,
  input wire  [31:0] jump_addr,  
  output reg  [31:0] pc_out  
);
  always@(posedge clk)begin
    if(rst)begin
      pc_out <= 0;
    end else if(jump_in) begin
      pc_out <= jump_addr;
    end else if(step_in) begin
      pc_out <= pc_out + 32'd4;
    end
    
  end
endmodule
