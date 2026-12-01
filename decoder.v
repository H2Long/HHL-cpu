module decoder(
  input wire [31:0] instr_in,
  output reg [4:0] rs1_addr_out,
  output reg [4:0] rs2_addr_out,
  output reg [4:0] rd_addr_out,
  output reg [4:0] alu_op_out,
  output reg [2:0] imm_type_out,
  output reg alu_src2_imm_out,//是否使用imm立即数
  output reg rs1_used_out,
  output reg rs2_used_out,
  output reg reg_write_out, //目的寄存器写回
  output reg illegal_out
);

  // opcode 是指令中的操作码；ALU 编号是本项目内部的控制约定。
  localparam OPCODE_OP_REG = 7'b0110011;
  localparam OPCODE_OP_IMM = 7'b0010011;

  localparam [9:0] FUNC_ADD = {7'b0000000, 3'b000};
  localparam [9:0] FUNC_SUB = {7'b0100000, 3'b000};
  localparam [2:0] FUNC_ADDI = 3'b000;

  localparam [4:0] ALU_ADD = 5'd0;
  localparam [4:0] ALU_SUB = 5'd1;
  localparam [2:0] IMM_NONE = 3'd0;
  localparam [2:0] IMM_I = 3'd1;

  wire [6:0] opcode;
  wire [2:0] funct3;
  wire [6:0] funct7;

  assign opcode = instr_in[6:0];
  assign funct3 = instr_in[14:12];
  assign funct7 = instr_in[31:25];

  always @(*) begin
    // 地址字段始终取出，是否真正使用由 used/write 信号决定。
    rs1_addr_out = instr_in[19:15];
    rs2_addr_out = instr_in[24:20];
    rd_addr_out = instr_in[11:7];

    // 未支持的编码默认禁止写回，避免保留上一条指令的控制信号。
    alu_op_out = ALU_ADD;
    imm_type_out = IMM_NONE;
    alu_src2_imm_out = 1'b0;
    rs1_used_out = 1'b0;
    rs2_used_out = 1'b0;
    reg_write_out = 1'b0;
    illegal_out = 1'b1;

    case (opcode)
      OPCODE_OP_REG: begin
        case ({funct7, funct3})
          FUNC_ADD: begin
            alu_op_out = ALU_ADD;
            rs1_used_out = 1'b1;
            rs2_used_out = 1'b1;
            reg_write_out = 1'b1;
            illegal_out = 1'b0;
          end
          
          FUNC_SUB: begin
            alu_op_out = ALU_SUB;
            rs1_used_out = 1'b1;
            rs2_used_out = 1'b1;
            reg_write_out = 1'b1;
            illegal_out = 1'b0;
          end

          default: begin
            // 其他 R 型运算尚未支持。
          end
        endcase
      end

      OPCODE_OP_IMM: begin
        case (funct3)
          FUNC_ADDI: begin
            // ADDI 的高 12 位是立即数，不检查 funct7。
            alu_op_out = ALU_ADD;
            imm_type_out = IMM_I;
            alu_src2_imm_out = 1'b1;
            rs1_used_out = 1'b1;
            rs2_used_out = 1'b0;
            reg_write_out = 1'b1;
            illegal_out = 1'b0;
          end

          default: begin
            // 其他立即数运算尚未支持。
          end
        endcase
      end

      default: begin
        // 访存、跳转等指令待后续逐类增加。
      end
    endcase
  end
endmodule
