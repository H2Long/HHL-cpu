`timescale 1ns/1ps

module tb_decoder;
  reg [31:0] instr;
  reg [31:0] rs1_data;
  reg [31:0] rs2_data;
  wire [4:0] rs1_addr, rs2_addr, rd_addr, alu_op;
  wire [2:0] imm_type;
  wire src2_imm, rs1_used, rs2_used, reg_write, illegal;
  wire [31:0] imm, alu_data2, result;
  integer checks;
  integer errors;

  decoder dut (
    .instr_in(instr),
    .rs1_addr_out(rs1_addr), .rs2_addr_out(rs2_addr),
    .rd_addr_out(rd_addr), .alu_op_out(alu_op),
    .imm_type_out(imm_type), .alu_src2_imm_out(src2_imm),
    .rs1_used_out(rs1_used), .rs2_used_out(rs2_used),
    .reg_write_out(reg_write), .illegal_out(illegal)
  );

  imm_gen u_imm (
    .clk(1'b0), .rst(1'b0), .instr_in(instr),
    .imm_type_in(imm_type), .imm_out(imm)
  );

  // 选择电路属于数据通路，decoder 只输出选择控制。
  assign alu_data2 = src2_imm ? imm : rs2_data;

  alu u_alu (
    .data1_in(rs1_data), .data2_in(alu_data2),
    .alu_op_in(alu_op), .data_out(result)
  );

  task check;
    input [31:0] instruction;
    input [4:0] expected_rs1, expected_rs2, expected_rd;
    input [4:0] expected_op;
    input [2:0] expected_type;
    // 顺序：立即数选择、使用rs1、使用rs2、写回、非法。
    input [4:0] expected_flags;
    input [31:0] a, b, expected_result;
    begin
      instr = instruction;
      rs1_data = a;
      rs2_data = b;
      #1;
      checks = checks + 1;
      if ({rs1_addr, rs2_addr, rd_addr, alu_op, imm_type,
           src2_imm, rs1_used, rs2_used, reg_write, illegal} !==
          {expected_rs1, expected_rs2, expected_rd, expected_op,
           expected_type, expected_flags}) begin
        $display("FAIL instr=%h addresses=%d/%d/%d op=%d type=%d flags=%b",
          instr, rs1_addr, rs2_addr, rd_addr, alu_op, imm_type,
          {src2_imm, rs1_used, rs2_used, reg_write, illegal});
        $display("Expected addresses=%d/%d/%d op=%d type=%d flags=%b",
          expected_rs1, expected_rs2, expected_rd, expected_op,
          expected_type, expected_flags);
        errors = errors + 1;
      end
      // 非法指令只检查控制；不把默认 ALU 结果视为有效结果。
      if (!expected_flags[0] && result !== expected_result) begin
        $display("FAIL instr=%h expected result=%h actual=%h",
          instr, expected_result, result);
        errors = errors + 1;
      end
    end
  endtask

  initial begin
    checks = 0;
    errors = 0;
    // ADD、SUB 与 ADDI 使用不同的第二操作数来源。
    check(32'h002081b3, 1, 2, 3, 0, 0, 5'b01110, 20, 5, 25);
    check(32'h402081b3, 1, 2, 3, 1, 0, 5'b01110, 20, 5, 15);
    check(32'h00508193, 1, 5, 3, 0, 1, 5'b11010, 20, 99, 25);

    // 负立即数、边界和加法回绕；rs2_data 故意与立即数不同。
    check(32'hfff08193, 1, 31, 3, 0, 1, 5'b11010, 20, 99, 19);
    check(32'h80008193, 1, 0, 3, 0, 1, 5'b11010, 2048, 99, 0);
    check(32'h7ff08193, 1, 31, 3, 0, 1, 5'b11010, 1, 99, 2048);
    check(32'h00108193, 1, 1, 3, 0, 1, 5'b11010,
          32'hffffffff, 99, 0);

    // NOP、寄存器编号边界，以及从立即数路径切回寄存器路径。
    check(32'h00000013, 0, 0, 0, 0, 1, 5'b11010, 0, 99, 0);
    check(32'h000f8f93, 31, 0, 31, 0, 1, 5'b11010, 7, 99, 7);
    check(32'h002081b3, 1, 2, 3, 0, 0, 5'b01110, 20, 5, 25);

    // 支持的指令切换到未支持编码，必须关闭写回与源使用控制。
    check(32'h022081b3, 1, 2, 3, 0, 0, 5'b00001, 20, 5, 0);
    check(32'h402091b3, 1, 2, 3, 0, 0, 5'b00001, 20, 5, 0);
    check(32'h02509193, 1, 5, 3, 0, 0, 5'b00001, 20, 5, 0);
    check(32'h00002003, 0, 0, 0, 0, 0, 5'b00001, 0, 0, 0);
    check(32'h00000000, 0, 0, 0, 0, 0, 5'b00001, 0, 0, 0);
    check(32'hffffffff, 31, 31, 31, 0, 0, 5'b00001, 0, 0, 0);
    check(32'h402081b3, 1, 2, 3, 1, 0, 5'b01110, 5, 20,
          32'hfffffff1);

    // 新增的八条 R 型指令：同时检查运算选择、公共控制和 ALU 结果。
    check(32'h0020f1b3, 1, 2, 3, 2, 0, 5'b01110,
          32'ha5, 32'h3c, 32'h24); // AND
    check(32'h0020e1b3, 1, 2, 3, 3, 0, 5'b01110,
          32'ha5, 32'h3c, 32'hbd); // OR
    check(32'h0020c1b3, 1, 2, 3, 4, 0, 5'b01110,
          32'ha5, 32'h3c, 32'h99); // XOR
    check(32'h0020b1b3, 1, 2, 3, 5, 0, 5'b01110,
          32'hffffffff, 1, 0); // SLTU：按无符号数比较
    check(32'h002091b3, 1, 2, 3, 6, 0, 5'b01110,
          1, 31, 32'h80000000); // SLL
    check(32'h0020d1b3, 1, 2, 3, 7, 0, 5'b01110,
          32'h80000000, 1, 32'h40000000); // SRL：不能误选 SUB
    check(32'h0020a1b3, 1, 2, 3, 8, 0, 5'b01110,
          32'hffffffff, 1, 1); // SLT：与 SLTU 的结果不同
    check(32'h4020d1b3, 1, 2, 3, 9, 0, 5'b01110,
          32'h80000000, 1, 32'hc0000000); // SRA：与 SRL 不同

    // 从合法 R 型切换到不支持的 funct7，必须关闭所有公共控制。
    check(32'h4020f1b3, 1, 2, 3, 0, 0, 5'b00001, 0, 0, 0);
    check(32'h0220c1b3, 1, 2, 3, 0, 0, 5'b00001, 0, 0, 0);
    check(32'h00508193, 1, 5, 3, 0, 1, 5'b11010, 20, 99, 25);

    // SLLI 已受支持；上面的 02509193 保留非法 funct7 检查。
    check(32'h00509193, 1, 5, 3, 6, 1, 5'b11010, 20, 99, 640);

    if (errors != 0) begin
      $display("FAIL: %0d errors in %0d decoder checks", errors, checks);
      $finish_and_return(1);
    end
    $display("PASS: %0d decoder checks, including imm_gen/ALU data path", checks);
    $finish;
  end

  initial begin
    #1000;
    $display("FAIL: decoder test timed out");
    $finish_and_return(1);
  end
endmodule
