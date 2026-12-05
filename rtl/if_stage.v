module if_stage(
  input wire clk,
  input wire rst,                         // 高电平同步复位

  // 与 PC 模块相连
  input wire [31:0] pc_in,                // 本次准备取指的地址
  output reg pc_step_out,                 // 请求被接收，通知 PC 加 4

  // 与 IF/ID 相连
  input wire hold_in,                     // 1：IF/ID 暂时不能接收
  output reg [31:0] instr_out,            // 准备交给 IF/ID 的指令
  output reg [31:0] pc_out,                // 这条指令对应的地址
  output reg valid_out,                   // 1：这里有指令可以交出

  // 向指令存储器提出请求
  output reg imem_req_valid_out,          // 1：正在请求一条指令
  output reg [31:0] imem_req_addr_out,     // 请求的地址，等待接收时保持稳定
  input wire imem_req_ready_in,           // 1：存储器能够接收请求

  // 接收指令存储器返回的结果
  input wire imem_rsp_valid_in,           // 1：请求的指令已返回
  input wire [31:0] imem_rsp_instr_in      // 返回的指令数据
);
  localparam [1:0] IDLE = 2'd0; // 准备开始
  localparam [1:0] SEND = 2'd1; // 等存储器接收请求
  localparam [1:0] WAIT = 2'd2; // 等指令返回
  localparam [1:0] HAVE = 2'd3; // 等 IF/ID 接收指令

  reg [1:0] state;
  reg [31:0] pc_temp;    // 这次取指的地址
  reg [31:0] instr_temp; // 取回来的指令

  // 和 IF/ID 一样，在上升沿保存数据，用 <= 赋值。
  always@(posedge clk)begin
    if(rst)begin
      state <= IDLE;
      pc_temp <= 0;
      instr_temp <= 0;
    end else begin
      case(state)
        IDLE:begin
          // 后面没有要求保持，就记下地址，开始取指。
          if(!hold_in)begin
            pc_temp <= pc_in;
            state <= SEND;
          end else begin
            state <= IDLE;
          end
        end

        SEND:begin
          // 存储器接下了请求，下一步等结果；否则继续请求。
          if(imem_req_ready_in)begin
            state <= WAIT;
          end else begin
            state <= SEND;
          end
        end

        WAIT:begin
          // 指令到了就存下来，没到就继续等。
          // 这里不看 hold_in，后面忙也要先接住返回的指令。
          if(imem_rsp_valid_in)begin
            instr_temp <= imem_rsp_instr_in;
            state <= HAVE;
          end else begin
            state <= WAIT;
          end
        end

        HAVE:begin
          // 后面能接，就交出去；不能接，就继续留着。
          if(!hold_in)begin
            state <= IDLE;
          end else begin
            state <= HAVE;
          end
        end

        default:begin
          state <= IDLE;
          pc_temp <= 0;
          instr_temp <= 0;
        end
      endcase
    end
  end

  // 和 ALU 一样，根据当前条件给出输出，用 = 赋值。
  // 地址和指令直接使用前面存好的值。
  always@(*)begin
    imem_req_addr_out = pc_temp;
    instr_out = instr_temp;
    pc_out = pc_temp;

    // 默认先关闭，只有对应步骤才打开。
    imem_req_valid_out = 1'b0;
    pc_step_out = 1'b0;
    valid_out = 1'b0;

    if(!rst)begin
      case(state)
        SEND:begin
          imem_req_valid_out = 1'b1;        // 正在向存储器要指令
          pc_step_out = imem_req_ready_in; // 能接收时，PC 在同一沿加 4
        end
        HAVE:begin
          valid_out = 1'b1;                // 已有指令，hold 时也继续标为有效
        end
        default:begin
          // 其他步骤使用前面的默认值。
        end
      endcase
    end
  end
endmodule
