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
  localparam [9:0] FUNC_AND  = {7'b0000000, 3'b111};
  localparam [9:0] FUNC_OR   = {7'b0000000, 3'b110};
  localparam [9:0] FUNC_XOR  = {7'b0000000, 3'b100};
  localparam [9:0] FUNC_SLTU = {7'b0000000, 3'b011};
  localparam [9:0] FUNC_SLL  = {7'b0000000, 3'b001};
  localparam [9:0] FUNC_SLT  = {7'b0000000, 3'b010};
  
  localparam [9:0] FUNC_SRL  = {7'b0000000, 3'b101};
  localparam [9:0] FUNC_SRA  = {7'b0100000, 3'b101};

  //aluop编码
  localparam [4:0] ALU_ADD = 5'd0;
  localparam [4:0] ALU_SUB = 5'd1;
  localparam [4:0] ALU_AND  = 5'd2; // 按位与
  localparam [4:0] ALU_OR   = 5'd3; // 按位或
  localparam [4:0] ALU_XOR  = 5'd4; // 按位异或
  localparam [4:0] ALU_SLTU = 5'd5; // 无符号小于比较
  localparam [4:0] ALU_SLL  = 5'd6; // 逻辑左移
  localparam [4:0] ALU_SRL  = 5'd7; // 逻辑右移，左侧补零
  localparam [4:0] ALU_SLT  = 5'd8; // 有符号小于比较
  localparam [4:0] ALU_SRA  = 5'd9; // 算术右移，左侧补符号位
  

  localparam [2:0] FUNC_ADDI = 3'b000;
  localparam [2:0] FUNC_ANDI  = 3'b111;
  localparam [2:0] FUNC_ORI   = 3'b110;
  localparam [2:0] FUNC_XORI  = 3'b100;
  localparam [2:0] FUNC_SLTIU = 3'b011;
  localparam [2:0] FUNC_SLLI  = 3'b001;
  localparam [2:0] FUNC_SLTI  = 3'b010;
  localparam [2:0] FUNC_SRI   = 3'b101; // 逻辑右移和算术右移的 funct3 编码相同
  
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
    illegal_out = 1'b1;  // 默认为不合法输出

    case (opcode)
      OPCODE_OP_REG: begin
        // 未匹配到支持的功能编码时，default 会改回非法。
        illegal_out = 1'b0;

        case ({funct7, funct3})
          FUNC_ADD:  alu_op_out = ALU_ADD;
          FUNC_SUB:  alu_op_out = ALU_SUB;
          FUNC_AND:  alu_op_out = ALU_AND;
          FUNC_OR:   alu_op_out = ALU_OR;
          FUNC_XOR:  alu_op_out = ALU_XOR;
          FUNC_SLTU: alu_op_out = ALU_SLTU;
          FUNC_SLL:  alu_op_out = ALU_SLL;
          FUNC_SRL:  alu_op_out = ALU_SRL;
          FUNC_SLT:  alu_op_out = ALU_SLT;
          FUNC_SRA:  alu_op_out = ALU_SRA;

          default: begin
            illegal_out = 1'b1;
          end
        endcase
        // 只有完整识别成功，才启用 R 型运算的公共控制。
        if (!illegal_out) begin
          rs1_used_out = 1'b1;
          rs2_used_out = 1'b1;
          reg_write_out = 1'b1;
        end
      end

      OPCODE_OP_IMM: begin
       illegal_out = 1'b0;
  
        case (funct3)
          FUNC_ADDI:  alu_op_out = ALU_ADD;
          FUNC_ANDI:  alu_op_out = ALU_AND;
          FUNC_ORI:   alu_op_out = ALU_OR;
          FUNC_XORI:  alu_op_out = ALU_XOR;
          FUNC_SLTIU: alu_op_out = ALU_SLTU;
          FUNC_SLTI:  alu_op_out = ALU_SLT;
          FUNC_SLLI: begin
           if (funct7 == 7'b0000000) begin
             alu_op_out = ALU_SLL;
           end else begin
             illegal_out = 1'b1;
           end
          end
          FUNC_SRI:  begin
            case (funct7) 
            7'b0000000 : alu_op_out = ALU_SRL; 
            7'b0100000 : alu_op_out = ALU_SRA; //算术右移
            default : illegal_out = 1'b1;
            endcase
          end
          default: begin
            illegal_out = 1'b1;
          end
        endcase
        // 只有完整识别成功，才启用 I 型整数运算的公共控制。
        if (!illegal_out) begin
          rs1_used_out = 1'b1;
          rs2_used_out = 1'b0;
          imm_type_out = IMM_I;
          alu_src2_imm_out = 1'b1;
          reg_write_out = 1'b1;
        end
      end

      default: begin
        // 访存、跳转等指令待后续逐类增加。
      end
    endcase
  end
endmodule
