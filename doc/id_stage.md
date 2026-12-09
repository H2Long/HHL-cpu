# id_stage：把一条指令变成执行前需要的信息

**id_stage（ID，译码级）接收 IF/ID 保存的指令，连接 decoder、regfile 和 imm_gen，把操作数与控制信号交给下一步的 ID/EX。**

这份指南对应当前的 `rtl/id_stage.v`，也可以用来重新练习编写。第 2～8 节按落笔顺序给出片段：先写端口，再声明连线，接上三个已有模块，最后处理有效标志。三个模块的原有代码不需要复制进来。

第一版 `rtl/id_stage.v` 已实现并完成独立行为检查，后续 `rtl/id_ex.v` 尚未建立。检查范围见第 13 节。

## 1. 先用一条指令说明要准备什么

贯穿本文的例子是地址 0 的指令 A：

```assembly
addi x3, x1, 5
```

它的机器码为 `32'h00508193`。假设 x1 已经通过写回保存为 10，那么 A 的意思就是：把 10 加 5 的结果写入 x3。

现在 IF/ID 已经保存：

```text
pc_out    = 0
instr_out = 32'h00508193
valid_out = 1
```

id_stage 要根据这些输入，准备下面的信息：

| 需要准备什么 | 由谁提供 | 本例结果 |
|---|---|---|
| 读哪个源寄存器、以后写哪个目的寄存器 | decoder | rs1=1，rd=3 |
| 源寄存器当前的值 | regfile | x1 的值为 10 |
| 立即数 | imm_gen | 5 |
| 做什么运算 | decoder | 加法，ALU 编号 0 |
| 第二个操作数选什么 | decoder | 选立即数 |
| 将来是否需要写回 | decoder | 需要 |
| 这条指令的原地址和有效标志 | IF/ID | 地址 0，有效 |

本模块先把这些信息准备好。实际加法留给执行级，x3 此时还没有被写入。

连接关系是：

```text
IF/ID.instr_out ──> decoder ── 寄存器编号 ──> regfile ──> 两个寄存器值
        │              │
        │              ├── 立即数类型 ──> imm_gen ──> 立即数
        └──────────────────────────────> imm_gen 的指令输入
                       └── 运算、操作数选择、写回等控制

IF/ID 的 PC、指令、valid + 上述结果 ──> ID/EX（下一模块）
```

这些电路同时工作。指令变化后，经过组合逻辑传播，译码、读寄存器和立即数的输出就会变化，不需要每个模块各等一个时钟。

## 2. 第一步：先写端口，把两条信息来路分开

重新练习时，新建 `rtl/id_stage.v`，先写下面的外框；阅读已有文件时直接对照端口即可。注释“待补”表示后面还要填，只有端口并不代表功能完成。

```verilog
module id_stage(
  input wire clk,
  input wire rst,

  // IF/ID 提供当前要译码的指令。
  input wire [31:0] pc_in,
  input wire [31:0] instr_in,
  input wire valid_in,

  // 后续 WB（写回级）提供已经算好的结果。
  input wire wb_reg_write_in,
  input wire [4:0] wb_rd_addr_in,
  input wire [31:0] wb_rd_data_in,

  // 交给后续 ID/EX，属于当前正在译码的指令。
  output reg [31:0] pc_out,
  output reg [31:0] instr_out,
  output reg valid_out,
  output reg [4:0] rs1_addr_out,
  output reg [4:0] rs2_addr_out,
  output reg [31:0] rs1_data_out,
  output reg [31:0] rs2_data_out,
  output reg rs1_used_out,
  output reg rs2_used_out,
  output reg [4:0] rd_addr_out,
  output reg [31:0] imm_out,
  output reg [4:0] alu_op_out,
  output reg alu_src2_imm_out,
  output reg reg_write_out,
  output reg illegal_out
);

  // 待补：第 3 节的内部连线。
  // 待补：第 4～6 节的三个模块实例。
  // 待补：第 7 节的组合块，里面再填入第 8 节的控制赋值。

endmodule
```

两条来路要分清：

- `instr_in` 等输入来自 IF/ID，是较新的、正在译码的指令 A。
- `wb_` 开头的输入来自后续写回级，是较老指令已经完成的结果。当前还没有写回级，独立检查时由助手的测试提供这组信号。

`wb_reg_write_in=1` 表示后端已经确认这次写入有效；它应当包含后端的有效位和写入许可判断，不是未经处理的 decoder 输出。没有写回时将它设为 0，不能让输入悬空。

`reg_write_out=1` 只表示“当前指令将来需要写回”，绝不能直接接回本模块的 `wb_reg_write_in`。A 的运算尚未发生，此时没有可写入 x3 的结果。

按本工程约定，所有输出统一使用 `output reg`，在 `always` 中赋值。子模块输出先接内部 `wire`，再由第 7～8 节的 `always@(*)` 统一赋给外层输出。`reg` 不等于必须等待上升沿；这里的输出仍是组合逻辑。

**检查：能说清 `wb_rd_addr_in` 属于后端正在写回的指令，而 `rd_addr_out` 属于当前正在译码的指令。它们可以同时是不同编号。**

## 3. 第二步：给子模块之间需要的连线起名字

要求是：先接住 decoder 的原始控制，再决定当前这条指令是否允许使用这些控制。

把外框中“第 3 节”的待补注释替换为：

```verilog
wire [2:0] imm_type;
wire [4:0] dec_rs1_addr;
wire [4:0] dec_rs2_addr;
wire [4:0] dec_rd_addr;
wire [4:0] dec_alu_op;
wire dec_rs1_used;
wire dec_rs2_used;
wire dec_alu_src2_imm;
wire dec_reg_write;
wire dec_illegal;
wire [31:0] reg_rs1_data;
wire [31:0] reg_rs2_data;
wire [31:0] imm_data;
```

`imm_type` 有 3 位，因为现有 imm_gen 用 0～5 表示不同立即数类型。寄存器编号和 ALU 运算编号用 5 位；两个读值和立即数用 32 位；used、操作数选择、写回和非法标志只表示是或否，用 1 位。

`dec_` 表示直接来自 decoder。decoder 没有 valid 输入；即使 IF/ID 当前为空，它也会解释 `instr_in` 上的位。我们需要在第 8 节结合 valid 决定哪些控制真正交给后面使用。

这些 `wire` **不保存上一拍的值**，不需要复位或保持分支。模块输出是什么，连线上就是什么。

这些连线负责接住子模块结果。例如 `dec_rs1_addr` 同时送到 regfile 的第一个读地址，以及本模块的组合输出块。不要把子模块输出直接连接到外层的 `output reg`，也不要用 `assign` 驱动外层输出。

## 4. 第三步：实例化 decoder，先把指令解释出来

把下面片段放在内部连线声明之后、`endmodule` 之前，替换对应待补位置：

```verilog
decoder u_decoder(
  .instr_in(instr_in),
  .rs1_addr_out(dec_rs1_addr),
  .rs2_addr_out(dec_rs2_addr),
  .rd_addr_out(dec_rd_addr),
  .alu_op_out(dec_alu_op),
  .imm_type_out(imm_type),
  .alu_src2_imm_out(dec_alu_src2_imm),
  .rs1_used_out(dec_rs1_used),
  .rs2_used_out(dec_rs2_used),
  .reg_write_out(dec_reg_write),
  .illegal_out(dec_illegal)
);
```

这是你接下来会经常使用的“模块实例化”：`decoder` 是已有模块的名字，`u_decoder` 是这一个实例的名字。可以把它理解为在 id_stage 内放入一个 decoder，并把端口接好。

以 `.imm_type_out(imm_type)` 为例：

```text
.左边名字(右边名字)
  decoder 自己的端口    id_stage 中的连线
```

左边必须与 [decoder.v](../rtl/decoder.v) 的端口拼写完全相同。右边是当前模块里已经声明的输入、输出或内部线。不能把实例放进 `always`；它本身是一块一直工作的电路。

这里 `.rs1_addr_out(dec_rs1_addr)` 表示 decoder 驱动内部连线 `dec_rs1_addr`。后面 regfile 读取这根线，第 7 节再把它赋给外层输出 `rs1_addr_out`。

**检查本例：输入 `32'h00508193` 后，应有 `dec_rs1_addr=1`、`dec_rd_addr=3`、`dec_alu_op=0`、`imm_type=1`、`dec_rs1_used=1`、`dec_rs2_used=0`、`dec_alu_src2_imm=1`、`dec_reg_write=1`、`dec_illegal=0`。**

此时 `dec_rs2_addr=5`，接好组合块后 `rs2_addr_out=5`，这是机器码 `[24:20]` 的原始位。在这条 ADDI 中，它属于立即数，不表示需要读取 x5；是否真的使用第二个寄存器，要看 `rs2_used_out`。

本步骤没有新的 `if`：所有指令都送入 decoder。当前编码不受支持时，由 decoder 给出 `dec_illegal=1`，第 8 节再处理有效性。

## 5. 第四步：实例化 imm_gen，接上指令和立即数类型

要求是：让 imm_gen 根据同一条指令和刚译出的类型，给出 32 位立即数。

在 decoder 实例之后追加：

```verilog
imm_gen u_imm_gen(
  .clk(clk),
  .rst(rst),
  .instr_in(instr_in),
  .imm_type_in(imm_type),
  .imm_out(imm_data)
);
```

这里保留 [imm_gen.v](../rtl/imm_gen.v) 现有端口。它虽然有 clk、rst 输入，但当前实现是在 `always@(*)` 中计算，未使用时钟或复位保存立即数。连上这两个端口不会让立即数多等一拍。

**检查本例：`imm_type=1`，按 I 型取出并符号扩展，`imm_data=32'd5`，接好组合块后 `imm_out=32'd5`。** 换成寄存器加法 `ADD` 时，decoder 给出类型 0，现有 imm_gen 输出 0；执行级此时会选第二个寄存器值，不使用这个立即数。

本步骤只接线，没有新增保存位置。不能从当前 PC 计算立即数，也不能把整个 `instr_in` 直接当成立即数。

## 6. 第五步：实例化 regfile，把读口和写回口分别接好

要求是：按 decoder 给出的编号读寄存器；同时允许较老指令把结果写回。

在 imm_gen 实例之后追加：

```verilog
regfile u_regfile(
  .clk(clk),
  .rst(rst),
  .we_in(wb_reg_write_in),
  .wdata_in(wb_rd_data_in),
  .waddr_in(wb_rd_addr_in),
  .raddr1_in(dec_rs1_addr),
  .raddr2_in(dec_rs2_addr),
  .rdata1_out(reg_rs1_data),
  .rdata2_out(reg_rs2_data)
);
```

三个写端口全部来自 `wb_` 输入；两个读地址来自 decoder。regfile 放在本模块里面，后续连接顶层时不需要再为同一套通用寄存器另建一个 regfile。

本模块因此含有 regfile 内部的寄存器存储，但**没有新增一级流水线寄存器**。当前指令的译码结果没有在这里打一拍。

[regfile.v](../rtl/regfile.v) 已经处理了以下情况：

| 当前条件 | 实际行为 |
|---|---|
| rst=0、写使能为 1、写地址非 x0 | 在上升沿保存写回数据 |
| 写使能为 0，或 rst=1，或写地址是 x0 | 不写入 |
| 读取 x0 | 输出恒为 0 |
| 有允许的写回，且非零读地址与写地址相同 | 组合读口直接给出写回数据 |
| 其他读地址 | 读出已经保存的值；未初始化寄存器可能是 X |

最后第二种情况是已有的 WB→ID 旁路：写回值可以先出现在读口，上升沿才真正写入寄存器。

**检查本例：先用写回口在上升沿把 x1 写为 10，再关闭写使能；regfile 给出 `reg_rs1_data=10`，接好组合块后 A 应读到 `rs1_data_out=10`。** 第二个读口可能读到未初始化的 x5，出现 X；A 的 `rs2_used_out=0` 且选立即数，所以不能把这个无用读口的值当成 A 的第二个操作数。

不要因为 `valid_in=0` 就关闭写回口。当前译码位置为空时，较老指令仍可能正好要写回。相同地，暂停当前译码也不等于禁止较老指令写回。

## 7. 第六步：把原地址、原指令和有效标志送到输出

要求是：后面拿到的运算信息，必须仍能对应回原来的那条指令。

在三个实例之后、`endmodule` 之前写这个完整的组合块。第 8 节再替换块内的待补注释；不要把两个组合块重复追加：

```verilog
always@(*)begin
  pc_out = pc_in;
  instr_out = instr_in;
  valid_out = (!rst) && valid_in;
  rs1_addr_out = dec_rs1_addr;
  rs2_addr_out = dec_rs2_addr;
  rd_addr_out = dec_rd_addr;
  alu_op_out = dec_alu_op;
  rs1_data_out = reg_rs1_data;
  rs2_data_out = reg_rs2_data;
  imm_out = imm_data;

  // 待补：第 8 节的有效控制。
end
```

`always@(*)` 根据当前输入和内部连线计算输出，使用阻塞赋值 `=`。右侧变化后，左侧经过组合传播随之变化，不等上升沿。每个输出都要在块内完整赋值；本块直接连接的数据也一样，不需要为了“保持”而省略赋值。

- `pc_in` 必须接 IF/ID 的 `pc_out`，本例为 0。不能接正在准备下一次取指的 pc_unit 输出，也不能在这里加 4。
- `instr_out` 保留原机器码，便于后续跟踪、报告故障；它仍然属于本例的地址 0。
- `valid_out` 表示这里有没有一条需要继续处理的指令。rst=1 时组合输出立即压为 0；rst=0 时跟随 `valid_in`。

这里对有效输出的组合屏蔽，与 IF/ID 的同步复位要区分：IF/ID 在上升沿清空保存内容，本模块只是根据当前 rst 决定是否对外标为有效。

**检查：rst=0、valid_in=1 时，输出有效；把 valid_in 改为 0，不必等时钟，valid_out 就变为 0。PC 和机器码仍可留有数据，但它们不算一条有效指令。**

不要把 `!dec_illegal` 加到 `valid_out` 的条件中。有效的非法指令也需要继续携带 PC 和错误标志，留给后续有序错误处理，不能悄悄变成空位置。

## 8. 第七步：阻止空位置和非法指令产生写回意图

要求分成两句：

> 空位置不使用源寄存器、不请求写回，也不报告非法。
>
> 真正的非法指令保留有效标志和错误标志，但不允许写回。

把第 7 节组合块里的“待补：第 8 节的有效控制”注释替换为下面五句，放在该块的 `end` 之前；它们使用前面已经计算好的 `valid_out`：

```verilog
rs1_used_out = valid_out && (!dec_illegal) && dec_rs1_used;
rs2_used_out = valid_out && (!dec_illegal) && dec_rs2_used;
alu_src2_imm_out = valid_out && (!dec_illegal) && dec_alu_src2_imm;
reg_write_out = valid_out && (!dec_illegal) && dec_reg_write;
illegal_out = valid_out && dec_illegal;
```

`&&` 的含义是几个条件都成立才输出 1。以 `reg_write_out` 为例：本条确实有效、编码受支持、decoder 要求写回，三项都满足才为 1；任何一项不满足就为 0。

原始数据、寄存器编号、`imm_out` 和 `alu_op_out` 没有全部清零，后级要结合有效标志和控制使用它们。这样不需要为每根数据线增加额外处理，也不会让空位置造成写回。

| rst | valid_in | dec_illegal | valid_out | illegal_out | reg_write_out |
|---|---|---|---|---|---|
| 1 | 任意 | 任意 | 0 | 0 | 0 |
| 0 | 0 | 任意 | 0 | 0 | 0 |
| 0 | 1 | 0 | 1 | 0 | 跟随 dec_reg_write |
| 0 | 1 | 1 | 1 | 1 | 0 |

**检查：`instr_in=32'h00000000` 且 valid_in=0 时，不报非法；同样的编码在 valid_in=1、rst=0 时，输出 valid=1、illegal=1、reg_write=0。** 当前项目把全零机器码判为非法，NOP 的机器码则是 `32'h00000013`，两者不能混用。

还要区分写 x0：合法的 `ADDI x0,x0,0` 仍可有 `reg_write_out=1`，这是 decoder 的写回意图；实际写回时，regfile 会拒绝写 x0。后续前递和依赖检测也需要忽略 x0。

到这里，把第 2 节外框中的待补注释全部替换完成，文件顺序应为：端口、内部 wire、decoder 实例、imm_gen 实例、regfile 实例、一个完整的组合 always、`endmodule`。第 8 节五句放在第 7 节块内，每个输出只有这个块驱动；三个子模块只驱动内部 wire。

## 9. 输出什么时候算被后面接收

目前 id_stage 负责译码信息的组合输出，下一模块 ID/EX 才负责在上升沿保存整包信息。先约定后续 ID/EX 沿用 IF/ID 的优先级：复位、清除、保持、正常装入。

本例假设 x1 已经保存为 10，写回口暂时关闭：

| 时刻或条件 | IF/ID 保存什么 | id_stage 输出什么 | 后续 ID/EX 做什么 |
|---|---|---|---|
| 上升沿 T：IF/ID 接收 A | 沿后保存地址 0、A、valid=1 | 沿后经过组合传播，给出 10、立即数 5、加法等控制 | T 沿采样的是 T 沿之前的译码输出，不能同沿拿到刚进入 IF/ID 的 A |
| T 和下一个沿之间 | 继续保存 A | A 的整包信息已出现在输出端 | 还未因这次输出而更新 |
| 下一个沿 U，无复位、无清除、无保持 | 可同时装入下一条 B | U 沿之前仍是 A 的信息 | 在 U 沿保存 A 的信息 |
| U 沿之后 | 若换成 B，就开始提供 B | 随 B 重新译码 | 继续保存刚接收的 A |

两个流水线寄存器在同一个上升沿各自采样沿前输入，所以 A 不会被刚进入 IF/ID 的 B 顶掉。相应地，valid_out=1 只表示输出有指令，不表示 ID/EX 已经接收。

### 为什么这一版没有 hold_in 和 flush_in

id_stage 没有保存当前指令的寄存器；保存动作分别在 IF/ID 和未来的 ID/EX。第一版把保持、清除留给这些流水线寄存器及后续控制器处理。

- 下游需要暂停时，后续控制器应协调保持 IF/ID、ID/EX，并把相应保持要求传给 if_stage，避免上游覆盖尚未接收的指令。当前还没有这个完整控制器。
- 保持期间，IF/ID 的指令和 PC 不变，id_stage 继续提供它们的译码结果；寄存器读值仍可能因较老指令写回而变化，不能声称所有输出都冻结。ID/EX 在保持沿不重新采样。
- 保持解除时，由控制器保证只接收该接收的指令；不能只停 IF/ID、却让 ID/EX 每拍重复装入同一条有效指令。
- 清除时由流水线寄存器清 valid，复位或清除与保持同时出现时按约定优先级执行。跳转取消和迟到取指响应的处理，还需要后续联动设计。

不要为了让输出“停住”而在这里额外套一个时钟 always；那会无意增加一级保存位置，改变原定流水线时序。

## 10. 写代码时查的接口表

| 信号 | 方向 / 位数 | 谁提供、谁使用 |
|---|---|---|
| clk、rst | 输入，各 1 | 公共时钟与复位，传给子模块；rst 还屏蔽有效控制 |
| pc_in、instr_in | 输入，各 32 | IF/ID 提供当前指令的原地址和机器码 |
| valid_in | 输入，1 | IF/ID 表示这份内容是否算一条指令 |
| wb_reg_write_in | 输入，1 | 后续写回级提供已经确认允许的写入；检查时由测试提供 |
| wb_rd_addr_in | 输入，5 | 后续写回级给出写哪个寄存器 |
| wb_rd_data_in | 输入，32 | 后续写回级给出写入的数据 |
| pc_out、instr_out | 输出，各 32 | 给后续 ID/EX 保存并继续跟踪当前指令 |
| valid_out | 输出，1 | 给 ID/EX 的有效位；不表示编码一定合法 |
| rs1_addr_out、rs2_addr_out | 输出，各 5 | 当前指令的原始源编号；后续结合 used 判断是否使用 |
| rs1_data_out、rs2_data_out | 输出，各 32 | 寄存器读值，交给 ID/EX；使用与否看控制 |
| rs1_used_out、rs2_used_out | 输出，各 1 | 当前有效合法指令是否读取对应源；后续依赖检测需要 |
| rd_addr_out | 输出，5 | 当前指令将来的目的寄存器编号，交给 ID/EX |
| imm_out | 输出，32 | 当前指令的扩展后立即数，交给 ID/EX |
| alu_op_out | 输出，5 | 与现有 ALU 编号一致的运算类型，交给 ID/EX |
| alu_src2_imm_out | 输出，1 | 1 选立即数，0 选第二个寄存器值，后续执行级使用 |
| reg_write_out | 输出，1 | 当前指令将来需要写回，随指令传递给后端 |
| illegal_out | 输出，1 | 当前有效指令编码不受支持，随 PC 传给后续错误处理 |

ID/EX 对整包信息的正常采样条件为：上升沿到来、没有复位、没有清除、没有保持。即使 valid_out=0，允许更新时也应装入无效标志，避免保留上一条有效指令。

## 11. 用已有旁路再走一遍 A

仍然是地址 0 的 `ADDI x3,x1,5`，这次较老指令正在写回 x1=20：

```text
rst                 = 0
valid_in            = 1
instr_in            = 32'h00508193
wb_reg_write_in     = 1
wb_rd_addr_in       = 1
wb_rd_data_in       = 20
```

在上升沿之前，regfile 的旁路已让 `rs1_data_out=20`，所以 A 的输入准备为 20 和立即数 5。到了允许接收的上升沿，regfile 将 20 真正写进 x1，同时 ID/EX 保存 A 的这些信息。之后执行级才计算出 25，再经后端决定何时写入 x3。

若同样写回 x0，读 x0 仍是 0；若 rst=1，regfile 不写，id_stage 也输出 valid=0、reg_write=0、illegal=0。

这个旁路只解决“结果已到写回级，当前译码恰好要读”的情况。较老指令仍在执行级或访存级时，还需要后续前递或暂停。第一版联合程序仍要用足够的 NOP 隔开这种数据依赖。

## 12. 当前范围和容易接错的位置

本指南沿用现有 decoder：支持 R 型整数运算和 I 型整数运算，具体包括 ADD/SUB、逻辑、比较和移位及对应立即数运算。不会因为 imm_gen 已有 S/B/U/J 型拼接，就自动获得 load/store、分支、LUI/AUIPC 或跳转支持；这些指令当前仍被 decoder 判为不支持。

`illegal_out` 这里只是携带错误标志，还没有实现故障停机、排空流水线或阻止年轻指令副作用的完整控制。接通后端时必须实现对应处理，不能把“本条禁止写回”当作整个错误处理已经完成。

| 容易写错的地方 | 会发生什么 | 应怎样写 |
|---|---|---|
| 把 reg_write_out 接到 regfile.we_in | 当前指令还没算完，就可能用错误数据写寄存器 | regfile 写口使用后端 wb_ 输入 |
| wb 写使能再与 valid_in 相与 | 当前译码为空时，较老指令的写回被丢弃 | 两者独立；wb 输入由后端确认有效 |
| 直接把 dec_illegal 输出 | 复位清空后的全零位也可能被报告为非法指令 | illegal_out 要结合 valid_out |
| 遇到非法指令把 valid_out 清零 | 故障指令和 PC 被当成空位置丢掉 | 保留 valid=1 和 illegal=1，关闭写回 |
| 用实时 PC 作为 pc_out | 地址可能变成下一条的地址 | 直接传递 IF/ID 保存的 pc_in |
| 将 rs2_addr_out 当成所有指令都要用的源 | ADDI 的立即数字段被误当成寄存器依赖 | 结合 rs2_used_out；操作数选择看 alu_src2_imm_out |
| 所有连线都写进 posedge always | 额外增加时钟延迟，破坏本模块组合传递约定 | 子模块实例放在 always 外，输出传递放在组合 always 内 |
| 每个输出既接子模块又自己赋值 | 同一根线被多个来源驱动 | 每个输出只保留一个驱动来源 |

## 13. 怎样检查，以及目前完成到哪里

编写时建议先完成第 2～6 节，核对实例的左右端口；再补第 7～8 节，检查有效、无效和非法三个情况。模块代码完成后，助手负责提供正式测试，不要求你先学会写 testbench。

只检查接口时，可以运行下面的命令。它检查语法和端口连接，不代替行为仿真：

```bash
cd /home/hhlong/zynq7020/risc-v-cpu
iverilog -g2005 -Wall -s id_stage -o /tmp/id_stage_compile.vvp rtl/id_stage.v rtl/decoder.v rtl/regfile.v rtl/imm_gen.v
```

正式行为检查至少要覆盖以下内容：

| 输入场景 | 预期 |
|---|---|
| 先写 x1=10，再译码本例 A | 读值 10、立即数 5、rd=3、加法、选立即数、允许将来写回 |
| ADD x3,x1,x2，两个源都已初始化 | 两个读口给出各自值，rs1/rs2_used 都为 1，不选立即数 |
| 负立即数、移位立即数 | 与现有 decoder、imm_gen、ALU 的编号和取位约定一致 |
| WB 同时写当前源寄存器 | 沿前读口给旁路值，沿上保存写回值；覆盖两个读口 |
| 无效位置中放一条合法指令或全零编码 | valid=0，used、写回意图和非法标志都为 0 |
| 有效的全零编码 | valid=1、illegal=1、reg_write=0 |
| 译码位置无效，但后端写回有效 | 写回仍在上升沿发生 |
| 读写 x0、复位期间尝试写入 | x0 恒为 0；复位禁写，输出有效控制被屏蔽 |
| 一拍中途更换指令或 WB 数据 | 相应组合输出随输入变化，不额外等时钟 |
| 接入未来 ID/EX 后连续输入 A、B，并加入保持与清除 | 每条信息对应同一 PC，无重复接收、覆盖或错配 |

检查使用已经初始化的源寄存器；有意义的输出出现 X 必须判失败，未使用的原始读口可能出现 X，需要按 used 和控制判断。

正式独立行为测试位于 [tb_id_stage.v](../tb/tb_id_stage.v)，在项目根目录执行：

```bash
iverilog -g2005 -s tb_id_stage -o /tmp/tb_id_stage.vvp rtl/id_stage.v rtl/decoder.v rtl/regfile.v rtl/imm_gen.v tb/tb_id_stage.v
(cd /tmp && vvp /tmp/tb_id_stage.vvp)
```

2026-12-05：所有输出已统一为 `output reg`，子模块结果通过内部 wire 连接到组合块。当前实现的 718 次独立检查通过，覆盖全部已支持 R/I 型运算的译码连接、立即数边界、全部寄存器地址、空位置和非法编码、复位禁写、无效位置期间写回、两个读口的写回旁路与 x0。检查次数包含逐信号核对，不代表 718 种指令。

已从第 2～8 节重组代码，与现有子模块编译并运行同一份独立测试，核对指南和实现的一致性。ID/EX 尚未实现，因此第 9 节的接收时序是后续连接约定，与 ID/EX 的连接测试仍待执行。

下一模块是 `id_ex.v`：在上升沿将这里准备好的整包信息一起保存，并实现复位、清除、保持和正常装入。
