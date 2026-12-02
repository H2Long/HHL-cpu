`timescale 1ns/1ps

// 在项目根目录运行：
// iverilog -g2005 -s tb_if_id -o /tmp/tb_if_id.vvp rtl/if_id.v tb/tb_if_id.v
// (cd /tmp && vvp /tmp/tb_if_id.vvp)
module tb_if_id;
  reg clk;
  reg rst, flush_in, hold_in, valid_in;
  reg [31:0] pc_in, instr_in;
  wire [31:0] pc_out, instr_out;
  wire valid_out;
  integer checks;
  reg [64:0] saved;

  if_id dut (
    .clk(clk), .rst(rst), .flush_in(flush_in), .hold_in(hold_in),
    .valid_in(valid_in), .pc_in(pc_in), .instr_in(instr_in),
    .pc_out(pc_out), .instr_out(instr_out), .valid_out(valid_out)
  );

  initial clk = 1'b0;
  always #5 clk = ~clk;

  task check;
    input [64:0] expected;
    input [8*80-1:0] description;
    begin
      checks = checks + 1;
      if ({valid_out, pc_out, instr_out} !== expected) begin
        $display("FAIL: %0s at %0t", description, $time);
        $display("  expected valid=%b pc=%h instr=%h",
          expected[64], expected[63:32], expected[31:0]);
        $display("  actual   valid=%b pc=%h instr=%h",
          valid_out, pc_out, instr_out);
        $fatal(1, "IF/ID test failed");
      end
      $display("PASS: %0s", description);
    end
  endtask

  // 在下降沿切换输入，先确认输出不随输入变化，再检查上升沿结果。
  // 期望结果由每个用例明确指定，不依赖 DUT 的判断分支。
  task cycle;
    input r, f, h, v;
    input [31:0] pc, instruction;
    input [64:0] expected;
    input [8*80-1:0] description;
    begin
      @(negedge clk);
      saved = {valid_out, pc_out, instr_out};
      rst = r;
      flush_in = f;
      hold_in = h;
      valid_in = v;
      pc_in = pc;
      instr_in = instruction;
      #1;
      check(saved, "outputs stay stable between rising edges");
      @(posedge clk);
      #1;
      check(expected, description);
    end
  endtask

  initial begin
    $dumpfile("tb_if_id.vcd");
    $dumpvars(0, tb_if_id);
    checks = 0;
    rst = 1;
    flush_in = 0;
    hold_in = 0;
    valid_in = 1;
    pc_in = 32'h100;
    instr_in = 32'h00500093;
    @(posedge clk);
    #1;
    check(65'd0, "reset clears even with a valid input");

    cycle(0,0,1,1,32'h104,32'h00800113,65'd0,"hold preserves an empty slot");
    cycle(0,0,0,1,32'h100,32'h00500093,{1'b1,32'h100,32'h00500093},"accept A");
    cycle(0,0,0,1,32'h104,32'h00800113,{1'b1,32'h104,32'h00800113},"accept B next cycle");
    cycle(0,0,1,0,32'h108,32'hffffffff,{1'b1,32'h104,32'h00800113},"hold B with invalid input");
    cycle(0,0,1,1,32'h10c,32'h00100193,{1'b1,32'h104,32'h00800113},"hold B for another cycle");
    cycle(0,0,0,1,32'h10c,32'h00100193,{1'b1,32'h10c,32'h00100193},"accept current input after hold");
    cycle(0,0,0,0,32'h110,32'hdeadbeef,{1'b0,32'h110,32'hdeadbeef},"invalid input replaces old valid flag");
    cycle(0,0,1,1,32'h114,32'h00000013,{1'b0,32'h110,32'hdeadbeef},"hold preserves invalid flag and data");
    cycle(0,0,0,1,32'h114,32'h00000013,{1'b1,32'h114,32'h00000013},"accept valid NOP after empty slot");
    cycle(0,1,0,1,32'h118,32'hffffffff,65'd0,"flush clears a valid slot");
    cycle(0,1,0,1,32'h11c,32'hffffffff,65'd0,"continued flush rejects new input");
    cycle(0,0,0,1,32'h120,32'h00000000,{1'b1,32'h120,32'h00000000},"valid does not depend on instruction encoding");
    cycle(0,1,1,1,32'h124,32'hffffffff,65'd0,"flush overrides hold");

    // 覆盖 rst=1 时 flush/hold 的四种组合，每次先保存非零内容。
    cycle(0,0,0,1,32'h200,32'h00500093,{1'b1,32'h200,32'h00500093},"refill before reset");
    cycle(1,0,0,1,32'h204,32'hffffffff,65'd0,"synchronous reset clears saved data");
    cycle(0,0,0,1,32'h200,32'h00500093,{1'b1,32'h200,32'h00500093},"resume after reset");
    cycle(1,0,1,1,32'h204,32'hffffffff,65'd0,"reset overrides hold");
    cycle(0,0,0,1,32'h200,32'h00500093,{1'b1,32'h200,32'h00500093},"refill before reset and flush");
    cycle(1,1,0,1,32'h204,32'hffffffff,65'd0,"reset and flush clear saved data");
    cycle(0,0,0,1,32'h200,32'h00500093,{1'b1,32'h200,32'h00500093},"refill before all controls");
    cycle(1,1,1,1,32'h204,32'hffffffff,65'd0,"reset clears with all controls active");
    cycle(0,0,0,1,32'h208,32'h00800113,{1'b1,32'h208,32'h00800113},"resume after all controls released");

    $display("ALL PASS: %0d IF/ID checks completed", checks);
    $finish;
  end

  initial begin
    #1000;
    $fatal(1, "IF/ID test timed out");
  end
endmodule
