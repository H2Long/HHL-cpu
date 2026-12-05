`timescale 1ns/1ps

module tb_pc_unit;
  reg clk, rst, step_in, jump_in;
  reg [31:0] jump_addr;
  wire [31:0] pc_out;
  integer checks;
  reg [31:0] saved;
  pc_unit dut (.clk(clk), .rst(rst), .step_in(step_in),
    .jump_in(jump_in), .jump_addr(jump_addr), .pc_out(pc_out));
  initial clk = 0;
  always #5 clk = ~clk;

  task check;
    input [31:0] expected;
    begin
      checks = checks + 1;
      if (pc_out !== expected)
        $fatal(1, "PC expected=%h actual=%h at %0t", expected, pc_out, $time);
    end
  endtask

  task cycle;
    input r, j, s;
    input [31:0] target, expected;
    begin
      @(negedge clk);
      saved = pc_out;
      rst = r; jump_in = j; step_in = s; jump_addr = target;
      #1;
      check(saved);
      @(posedge clk);
      #1;
      check(expected);
    end
  endtask

  initial begin
    checks=0; rst=1; jump_in=0; step_in=0; jump_addr=0;
    @(posedge clk); #1; check(0);
    cycle(0,0,0,0,0);
    cycle(0,0,1,0,4);
    cycle(0,0,1,0,8);
    cycle(0,0,0,64,8);
    cycle(0,0,0,128,8);
    cycle(0,0,1,0,12);
    cycle(0,1,0,64,64);
    cycle(0,1,1,128,128);
    cycle(0,1,1,128,128);
    cycle(0,0,1,128,132);
    cycle(0,1,0,4,4);
    cycle(0,1,1,0,0);
    cycle(0,1,0,32'hfffffffc,32'hfffffffc);
    cycle(0,0,1,0,0);
    cycle(0,1,0,64,64);
    cycle(1,0,0,128,0);
    cycle(0,1,0,64,64);
    cycle(1,0,1,128,0);
    cycle(0,1,0,64,64);
    cycle(1,1,0,128,0);
    cycle(0,1,0,64,64);
    cycle(1,1,1,128,0);
    cycle(0,0,0,128,0);
    cycle(0,0,1,128,4);
    $display("ALL PASS: %0d PC checks completed", checks);
    $finish;
  end
  initial begin
    #1000;
    $fatal(1, "PC test timed out");
  end
endmodule
