`timescale 1ns/1ps

// 项目根目录编译：
// iverilog -g2005 -s tb_if_stage -o /tmp/tb_if_stage.vvp rtl/pc_unit.v rtl/if_stage.v rtl/if_id.v tb/tb_if_stage.v
// (cd /tmp && vvp /tmp/tb_if_stage.vvp)
module tb_if_stage;
  reg clk, rst, hold_in, ready, rsp_valid;
  reg [31:0] rsp_instr;
  wire [31:0] pc, req_addr, fetched_pc, fetched_instr, id_pc, id_instr;
  wire step, req_valid, fetched_valid, id_valid;
  integer checks, requests, deliveries, total_deliveries;
  integer n;
  reg pending, stalled, buffered;
  reg [31:0] pending_addr, stalled_addr, buffered_addr;
  reg [31:0] expected_pc, next_address;
  reg [64:0] expected_id;

  pc_unit pc_dut (
    .clk(clk), .rst(rst), .step_in(step), .jump_in(1'b0),
    .jump_addr(32'd0), .pc_out(pc)
  );
  if_stage dut (
    .clk(clk), .rst(rst), .pc_in(pc), .pc_step_out(step),
    .hold_in(hold_in), .instr_out(fetched_instr), .pc_out(fetched_pc),
    .valid_out(fetched_valid), .imem_req_valid_out(req_valid),
    .imem_req_addr_out(req_addr), .imem_req_ready_in(ready),
    .imem_rsp_valid_in(rsp_valid), .imem_rsp_instr_in(rsp_instr)
  );
  if_id id_dut (
    .clk(clk), .rst(rst), .hold_in(hold_in), .flush_in(1'b0),
    .valid_in(fetched_valid), .pc_in(fetched_pc), .instr_in(fetched_instr),
    .valid_out(id_valid), .pc_out(id_pc), .instr_out(id_instr)
  );

  // 不同地址返回不同数据，便于发现地址与指令错配。
  function [31:0] instruction_at;
    input [31:0] address;
    begin
      instruction_at = 32'ha5000013 ^ (address << 8);
    end
  endfunction

  task verify;
    input condition;
    input [8*100-1:0] description;
    begin
      checks = checks + 1;
      if (condition !== 1'b1) begin
        $display("FAIL: %0s at %0t", description, $time);
        $fatal(1, "if_stage check failed");
      end
    end
  endtask

  // 按外部交接记录预期结果，不读取 DUT 内部的步骤变量。
  always @(posedge clk) begin
    if (rst) begin
      verify({req_valid, step, fetched_valid} === 3'b000,
        "reset suppresses all transfers");
      expected_pc = 0;
      expected_id = 0;
      next_address = 0;
      pending = 0;
      buffered = 0;
      stalled = 0;
      requests = 0;
      deliveries = 0;
    end else begin
      verify(({req_valid, step, fetched_valid} ^
              {req_valid, step, fetched_valid}) === 3'b000,
        "control outputs are known");
      verify(step === (req_valid && ready), "PC steps exactly on request acceptance");
      if (stalled)
        verify(req_valid && req_addr === stalled_addr,
          "unaccepted request stays valid with the same address");

      if (buffered)
        verify(fetched_valid && fetched_pc === buffered_addr &&
          fetched_instr === instruction_at(buffered_addr),
          "buffered result remains valid and stable");

      if (req_valid && ready) begin
        verify(!pending && requests == deliveries,
          "only one fetch is in progress, with no overwrite");
        verify(req_addr === next_address, "requests visit addresses 0,4,8 in order");
        pending = 1;
        pending_addr = req_addr;
        next_address = next_address + 4;
        requests = requests + 1;
        expected_pc = expected_pc + 4;
      end
      if (rsp_valid) begin
        verify(pending, "response belongs to an accepted request");
        verify(rsp_instr === instruction_at(pending_addr), "model returns matching data");
        pending = 0;
      end
      if (fetched_valid && !hold_in) begin
        verify(!pending && requests == deliveries + 1,
          "each accepted request is delivered exactly once");
        verify(fetched_pc === deliveries * 4 &&
          fetched_instr === instruction_at(deliveries * 4),
          "delivered instruction keeps its original request address");
        deliveries = deliveries + 1;
        total_deliveries = total_deliveries + 1;
      end
      if (!hold_in)
        expected_id = {fetched_valid, fetched_pc, fetched_instr};
      stalled = req_valid && !ready;
      stalled_addr = req_addr;
      buffered = fetched_valid && hold_in;
      buffered_addr = fetched_pc;
    end
    #1;
    verify(pc === expected_pc, "PC updates on the correct edge and holds otherwise");
    verify({id_valid, id_pc, id_instr} === expected_id,
      "IF/ID captures or holds the whole instruction bundle");
    if (!rst && pending)
      verify(!req_valid && !fetched_valid,
        "waiting for a response neither repeats a request nor invents a result");
  end

  // 所有激励在下降沿改变，避开 DUT 的采样沿。
  task tick;
    input r, h, accept, response;
    input [31:0] data;
    begin
      @(negedge clk);
      rst = r;
      hold_in = h;
      ready = accept;
      rsp_valid = response;
      rsp_instr = data;
      @(posedge clk);
      #2;
    end
  endtask

  task await_request;
    begin
      while (req_valid !== 1'b1)
        tick(0,0,0,0,0);
    end
  endtask

  // 可控制请求等待、返回延迟和后级保持，返回通知只维持一拍。
  task fetch_one;
    input integer accept_delay, response_delay, hold_cycles;
    reg [31:0] address;
    integer i, before_delivery;
    begin
      before_delivery = deliveries;
      await_request;
      address = req_addr;
      for (i=0; i<accept_delay; i=i+1)
        tick(0,1,0,0,0);
      tick(0,1,1,0,0); // 请求已提出，hold 不能阻止它被接收。
      for (i=0; i<response_delay; i=i+1)
        tick(0,i%2,1,0,0);
      tick(0,1,1,1,instruction_at(address)); // hold 时仍然接住返回。
      verify(fetched_valid && fetched_pc === address &&
        fetched_instr === instruction_at(address), "one-cycle response is saved");
      for (i=0; i<hold_cycles; i=i+1)
        tick(0,1,1,0,32'hdeadbeef); // 返回数据线改变也不能覆盖已保存结果。
      tick(0,0,1,0,32'hffffffff);
      verify(deliveries == before_delivery + 1, "releasing hold delivers exactly once");
      tick(0,1,0,0,0);
      verify(!fetched_valid && !req_valid,
        "idle with hold starts no new fetch and exposes no stale valid");
      tick(0,0,0,0,0);
      verify(!id_valid, "the old IF/ID instruction becomes an empty slot");
    end
  endtask

  initial begin
    clk = 0;
    rst = 1;
    hold_in = 0;
    ready = 0;
    rsp_valid = 0;
    rsp_instr = 0;
    checks = 0;
    total_deliveries = 0;
    $dumpfile("tb_if_stage.vcd");
    $dumpvars(0, tb_if_stage);
    tick(1,0,1,0,0);
    repeat (3) tick(0,1,1,0,0);
    verify(!req_valid && pc == 0, "initial hold preserves first address");

    fetch_one(0,0,0); // 最早允许的返回。
    fetch_one(4,5,4); // 两处等待以及连续保持。
    for (n=0; n<24; n=n+1)
      fetch_one(n%5,(n*3)%7,n%4);
    verify(deliveries == 26 && requests == 26, "26 sequential fetches complete without loss");

    // 分别在请求未接收、等待返回、已经存好指令时复位。
    await_request;
    tick(0,1,0,0,0);
    tick(1,1,1,0,0);
    fetch_one(1,1,1);
    await_request;
    tick(0,0,1,0,0);
    tick(1,0,1,0,0); // 模型随系统复位取消旧请求，不再返回它。
    fetch_one(0,2,2);
    await_request;
    tick(0,0,1,0,0);
    tick(0,1,0,1,instruction_at(pending_addr));
    tick(1,1,1,0,0);
    fetch_one(2,0,0);
    $display("ALL PASS: %0d checks, %0d instructions delivered, PC/IF/ID connected",
      checks, total_deliveries);
    $finish;
  end

  always #5 clk = ~clk;
  initial begin
    #20000;
    $fatal(1, "if_stage test timed out");
  end
endmodule
