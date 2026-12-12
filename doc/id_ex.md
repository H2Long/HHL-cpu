# id_ex：在上升沿存住译码结果

**id_ex 把 id_stage 准备好的操作数、PC 和控制信号一起保存，让执行级处理当前指令，同时让译码级准备下一条。**

ID 表示指令译码，EX 表示执行；ID/EX 就是这两个阶段之间的流水线寄存器。对应关系如下：

```text
IF/ID → id_stage → [ id_ex ] → ex_stage（后续编写）
          准备信息     保存信息      选择操作数并调用 ALU
```

本指南按现有 [id_stage.v](../rtl/id_stage.v) 的输出设计接口，沿用 [if_id.v](../rtl/if_id.v) 的同步复位和控制优先级。当前 [id_ex.v](../rtl/id_ex.v) 已按你原有的 IF/ID 写法补全。本文用于对照理解或重新练习编写；测试由助手负责。

## 1. 先用地址 0 的指令说明为什么要保存

指令 A 位于地址 0：

```assembly
addi x3, x1, 5
```

机器码为 `32'h00508193`。假设 x1 已经保存为 10，id_stage 会给出：

| id_stage 输出 | 本例的值 | 含义 |
|---|---|---|
| pc_out、instr_out、valid_out | 0、00508193、1 | 地址 0 的 A 是一条待处理指令 |
| rs1_addr_out、rs1_data_out、rs1_used_out | 1、10、1 | 使用 x1，其值是 10 |
| rs2_addr_out、rs2_used_out | 5、0 | 这几个原始位是立即数的一部分，不使用第二个源寄存器 |
| imm_out、alu_src2_imm_out | 5、1 | 第二个操作数选立即数 5 |
| alu_op_out | 0 | 按现有编号做加法 |
| rd_addr_out、reg_write_out | 3、1 | 结果将来需要写入 x3 |
| illegal_out | 0 | 编码受支持 |

第二个读口的数据仍会有一个值，未初始化时可能为 X；A 不使用它。id_ex 照样保存这个原始读值，执行级按 `alu_src2_imm_out` 选择立即数。

id_stage 的输出是组合结果。它改为译码地址 4 的指令 B 后，输出就跟着变。我们要让执行级继续看到 A，因此要在交接的上升沿把 A 的这整包信息存下来。

这里保存的是“10、5、做加法、将来写入 x3”等信息，**不会在 id_ex 中计算 15，也不会在这里写入 x3**。

## 2. 第一步：照着 id_stage 的输出写端口

新建 `rtl/id_ex.v`，先写下面的外框。若以后文件已存在，就对照补齐，不要重复追加整个 module。

```verilog
module id_ex(
  input wire clk,
  input wire rst,
  input wire flush_in,
  input wire hold_in,

  // id_stage 提供当前准备好的整包信息。
  input wire [31:0] pc_in,
  input wire [31:0] instr_in,
  input wire valid_in,
  input wire [4:0] rs1_addr_in,
  input wire [4:0] rs2_addr_in,
  input wire [31:0] rs1_data_in,
  input wire [31:0] rs2_data_in,
  input wire rs1_used_in,
  input wire rs2_used_in,
  input wire [4:0] rd_addr_in,
  input wire [31:0] imm_in,
  input wire [4:0] alu_op_in,
  input wire alu_src2_imm_in,
  input wire reg_write_in,
  input wire illegal_in,

  // 保存后交给执行级；输出本身就是保存位置。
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

  // 待补：第 3 节的时钟块。

endmodule
```

每一项信息都有 `_in` 和 `_out`，两边位宽相同。连接时，例如 id_stage 的 `rs1_data_out` 经过顶层连线接到这里的 `rs1_data_in`；这里的 `rs1_data_out` 则是保存后的另一根输出，不是同一条连线。

- PC、指令、寄存器值、立即数都是 32 位。
- 寄存器编号是 5 位，表示 0～31；ALU 编号也沿用现有的 5 位接口。
- valid、used、操作数选择、写回和非法标志都是 1 位。

按工程规范，全部输出声明为 `reg`。直接用这些输出保存内容，不需要再为每项建立内部临时寄存器，也不需要实例化 decoder、regfile 或 imm_gen。

**检查这一小步：id_stage 的 15 项输出，在这里都能找到同名的 `_in` 和 `_out`。** 后端写回用的 `wb_` 输入不属于这条向前传递的信息，不需要加入 id_ex。

## 3. 第二步：先搭好唯一的时钟块

要求：只在上升沿决定清空、保持还是装入，而且同时出现多个要求时必须有明确顺序。

将端口后面“待补：第 3 节”的注释替换成下面的外框；四个待补位置接下来逐一填入：

```verilog
always@(posedge clk)begin
  if(rst)begin
    // 待补：第 4 节的复位赋值。
  end else if(flush_in)begin
    // 待补：第 5 节的清除赋值。
  end else if(hold_in)begin
    // 待补：第 6 节的保持赋值。
  end else begin
    // 待补：第 7 节的正常装入。
  end
end
```

本模块的优先级与 IF/ID 一致：

| 上升沿采样到的条件 | 该沿做什么 |
|---|---|
| rst=1 | 清空，不再判断下面条件 |
| rst=0、flush_in=1 | 清空，不受 hold 阻止 |
| rst=0、flush_in=0、hold_in=1 | 保持全部输出 |
| rst=0、flush_in=0、hold_in=0 | 装入整包输入，包括 valid_in=0 的情况 |

这里用 `if/else` 表达优先级，不需要状态机，也不需要 IDLE、WAIT 等状态。

复位沿用同步复位，所以括号里只有 `posedge clk`。一拍中途拉高 rst，输出当时不变；到下个上升沿才清零。正常运行前必须先有一次复位上升沿，不能假设寄存器刚上电就是 0。

## 4. 第三步：先填复位，把 15 项一起清空

把下面片段放进 `if(rst)begin` 内，替换“第 4 节”的待补注释：

```verilog
pc_out <= 32'd0;
instr_out <= 32'd0;
valid_out <= 1'b0;
rs1_addr_out <= 5'd0;
rs2_addr_out <= 5'd0;
rs1_data_out <= 32'd0;
rs2_data_out <= 32'd0;
rs1_used_out <= 1'b0;
rs2_used_out <= 1'b0;
rd_addr_out <= 5'd0;
imm_out <= 32'd0;
alu_op_out <= 5'd0;
alu_src2_imm_out <= 1'b0;
reg_write_out <= 1'b0;
illegal_out <= 1'b0;
```

这里使用 `<=`，表示在该上升沿完成保存更新。片段把零的位宽明确写出；当前 RTL 沿用你写的 `<= 0`，赋给相应位宽的输出时同样会全部清零。

清除 `valid_out` 表示这里没有待执行指令；同时把写回控制、非法标志等清零，方便观察。虽然 `instr_out=0` 是不支持的编码，但 `valid_out=0`，不应被后面当作真实非法指令。

`alu_op_out=0` 对应加法编号，只是空位置的确定值，不表示允许执行并写回。

**检查：沿前 rst=1，即使输入是 A、valid_in=1，沿后 15 项输出仍全部为 0。rst=0 时不走这个分支，继续判断 flush。**

## 5. 第四步：填清除，取消这里的指令

`flush_in` 表示后续控制器要求清掉这个流水线位置中的指令，例如取消错误跳转路径上的指令。当前控制器尚未实现，独立检查时由测试提供该信号。

把下面片段放进 `else if(flush_in)begin` 内，替换“第 5 节”的待补注释。内容与复位相同，但它是另一个分支，需要在这个位置再写一份：

```verilog
pc_out <= 32'd0;
instr_out <= 32'd0;
valid_out <= 1'b0;
rs1_addr_out <= 5'd0;
rs2_addr_out <= 5'd0;
rs1_data_out <= 32'd0;
rs2_data_out <= 32'd0;
rs1_used_out <= 1'b0;
rs2_used_out <= 1'b0;
rd_addr_out <= 5'd0;
imm_out <= 32'd0;
alu_op_out <= 5'd0;
alu_src2_imm_out <= 1'b0;
reg_write_out <= 1'b0;
illegal_out <= 1'b0;
```

本例中，若 A 已保存在输出，清除上升沿后这里变为空位置；即使输入仍是 A，也不会在这个沿重新装入。

**检查：rst=0、flush_in=1、hold_in=1，沿后仍应全部清零。** flush 比 hold 先判断，所以“需要保持”不能阻止清除。flush=0 才继续判断 hold。

清除哪个流水级由后续控制器根据指令先后关系决定，不能把所有模块的 flush 永久接在一起，更不能随意清掉应该完成的较老指令。

## 6. 第五步：沿用 IF/ID，逐项写保持

把下面片段放进 `else if(hold_in)begin` 内，替换“第 6 节”的待补注释。与现有 IF/ID 一样，让每个输出保存自己的旧值：

```verilog
pc_out <= pc_out;
instr_out <= instr_out;
valid_out <= valid_out;
rs1_addr_out <= rs1_addr_out;
rs2_addr_out <= rs2_addr_out;
rs1_data_out <= rs1_data_out;
rs2_data_out <= rs2_data_out;
rs1_used_out <= rs1_used_out;
rs2_used_out <= rs2_used_out;
rd_addr_out <= rd_addr_out;
imm_out <= imm_out;
alu_op_out <= alu_op_out;
alu_src2_imm_out <= alu_src2_imm_out;
reg_write_out <= reg_write_out;
illegal_out <= illegal_out;
```

例如 `rs1_data_out <= rs1_data_out`，表示这个上升沿仍保存沿前的寄存器读值。**数据、编号和控制全部保持，不能只有 PC 留在 A，其他字段却接收 B。**

在时钟块里，也可以用不赋值表示保持；当前实现选择与你的 IF/ID 相同的显式自赋值，方便逐项对照。

本模块只有这一个时钟块驱动输出，不要再加组合块或 assign 驱动同一批输出。组合块漏赋值与这里的时钟保持是两种情况，不能混为一谈。

**检查：沿前输出保存 A，输入已经换成 B；rst=0、flush_in=0、hold_in=1，沿后仍保存 A 的全部内容。** 不仅保持 PC，也要保持操作数、rd、valid 和所有控制。

hold_in 后续由流水线控制器提供，比如后端暂时无法继续接收；当前独立检查由测试驱动。这个信号只规定 id_ex 的保存动作，不能独自保证整个 CPU 停得正确：控制器还需协调上游 IF/ID、取指，以及下游的接收许可，防止覆盖或重复执行。

保持期间，id_stage 的寄存器读值可能因较老指令写回而变化；id_ex 不重新采样，所以已保存的值仍然保持。

## 7. 第六步：最后填正常装入，把输入一一存到输出

要求：没有复位、清除、保持时，这个上升沿接收 id_stage 提供的当前信息。

把下面片段放入最后一个 `else begin`，替换“第 7 节”的待补注释：

```verilog
pc_out <= pc_in;
instr_out <= instr_in;
valid_out <= valid_in;
rs1_addr_out <= rs1_addr_in;
rs2_addr_out <= rs2_addr_in;
rs1_data_out <= rs1_data_in;
rs2_data_out <= rs2_data_in;
rs1_used_out <= rs1_used_in;
rs2_used_out <= rs2_used_in;
rd_addr_out <= rd_addr_in;
imm_out <= imm_in;
alu_op_out <= alu_op_in;
alu_src2_imm_out <= alu_src2_imm_in;
reg_write_out <= reg_write_in;
illegal_out <= illegal_in;
```

左侧是保存位置，右侧是沿前输入。这 15 句在同一个上升沿采样，不需要先存 PC、下一拍再存数据。PC 也直接保存，不加 4。

**检查本例：沿前输入为 A 的整包信息，沿后应有 pc_out=0、rs1_data_out=10、imm_out=5、rd_addr_out=3、alu_op_out=0、alu_src2_imm_out=1、valid_out=1、reg_write_out=1、illegal_out=0。** A 的其他字段也应一起保存。

这里不要再套 `if(valid_in)`：输入无效时，仍要把 `valid_out` 更新为 0，否则旧 A 会一直留作有效指令，可能重复执行。

也不要套 `if(!illegal_in)`：有效非法指令需要保留 `valid=1`、`illegal=1` 以及原 PC，供后面错误处理。现有 id_stage 已对这种指令关闭写回控制；id_ex 只保存整包输入，后级仍必须结合 valid 和错误状态决定是否允许副作用。

到这里，文件应只有一份端口和一个时钟块：端口之后放第 3 节外框，第 4、5、6、7 节分别填进复位、清除、保持、正常装入分支，最后 `endmodule`。所有“待补”都已替换，不能把赋值片段放到 always 外，也不需要增加第二个 always。

## 8. 一起走过 A、B 和暂停

令 B 为地址 4 的 `ADDI x4,x1,6`，机器码为 `32'h00608213`。假设 x1 保持为 10，A、B 没有相互依赖。

下表中的“装入 A/B”都指 PC、操作数、目的寄存器和控制等整包内容，不只是机器码。

| 沿前输入与控制 | 该沿 id_ex 的动作 | 沿后输出 |
|---|---|---|
| rst=1 | 清空 | valid=0，其他全零 |
| A 已由 id_stage 提供，rst=flush=hold=0 | 装入 A | 地址 0、读值 10、立即数 5、目的 x3、valid=1 |
| 输入换成 B，但还没有新上升沿 | 无保存动作 | 继续输出 A |
| 输入 B，hold=1，rst=flush=0 | 保持 | 继续输出 A，包含原控制 |
| 输入 B，hold=0，rst=flush=0 | 装入 B | 地址 4、读值 10、立即数 6、目的 x4、valid=1 |
| valid_in=0，rst=flush=hold=0 | 装入无效位置 | valid_out=0；数据照样采样，不要求全部为零 |
| 有效非法指令，rst=flush=hold=0 | 装入错误信息 | valid=1、illegal=1、原 PC 保留，id_stage 提供的写回控制为 0 |
| flush=1、hold=1，rst=0 | 清空 | valid=0，其他全零 |

### IF/ID 和 id_ex 同一个上升沿更新，会不会拿错指令

假设沿前 IF/ID 保存 A，id_stage 已经把 A 的信息准备好，上游准备向 IF/ID 提供 B。

在允许两者推进的同一个上升沿：

- IF/ID 采样沿前输入，保存 B。
- id_ex 采样沿前 id_stage 输出，保存 A 的信息。
- 沿后 IF/ID 的输出变成 B，id_stage 随之重新准备 B；id_ex 仍保存 A。

所以不能理解成“IF/ID 先更新成 B，然后 id_ex 在同一个沿才去读 B”。时钟块用非阻塞赋值 `<=`，表达的正是同时采样沿前信息的关系。

### 输出有效，与执行级真正接收也是两件事

id_ex 的 `valid_out=1` 表示这里保存着一条待处理指令。未来 ex_stage 可以根据这些输出组合计算，但只有相应下游寄存器在允许的上升沿采样，才完成下一次交接。

保持时 valid_out 可以一直为 1，这不授权后端每拍重复接收或写回。接收、推进和清除要由后续控制器协调，本模块不会自动产生“只执行一次”的通知。

## 9. 写代码时查的接口关系

| id_ex 输入 / 输出（同一行用相同前缀） | 位宽 | 输入来源与保存后的用途 |
|---|---|---|
| clk | 1 | 公共时钟，上升沿采样 |
| rst | 1 | 公共高电平同步复位 |
| flush_in、hold_in | 各 1 | 后续控制器提供，分别清除或保持；独立检查由测试提供 |
| pc_in / pc_out | 32 | id_stage.pc_out，保存指令原地址，便于跟踪与跳转计算 |
| instr_in / instr_out | 32 | id_stage.instr_out，保存机器码用于跟踪与错误报告 |
| valid_in / valid_out | 1 | id_stage.valid_out，标明保存内容是否是一条指令 |
| rs1_addr_in / rs1_addr_out | 5 | id_stage.rs1_addr_out，保留编号供后续前递等逻辑使用 |
| rs2_addr_in / rs2_addr_out | 5 | id_stage.rs2_addr_out，同上，结合 used 判断是否使用 |
| rs1_data_in / rs1_data_out | 32 | id_stage.rs1_data_out，第一个源寄存器值 |
| rs2_data_in / rs2_data_out | 32 | id_stage.rs2_data_out，第二个源寄存器值 |
| rs1_used_in / rs1_used_out | 1 | id_stage.rs1_used_out，是否需要第一个源 |
| rs2_used_in / rs2_used_out | 1 | id_stage.rs2_used_out，是否需要第二个源 |
| rd_addr_in / rd_addr_out | 5 | id_stage.rd_addr_out，结果将来写入哪里 |
| imm_in / imm_out | 32 | id_stage.imm_out，扩展后的立即数 |
| alu_op_in / alu_op_out | 5 | id_stage.alu_op_out，保持现有运算编号 |
| alu_src2_imm_in / alu_src2_imm_out | 1 | id_stage.alu_src2_imm_out，执行级第二个操作数的选择 |
| reg_write_in / reg_write_out | 1 | id_stage.reg_write_out，随本条指令传递的写回意图 |
| illegal_in / illegal_out | 1 | id_stage.illegal_out，随原 PC 传递的非法标志 |

used、寄存器编号、原机器码等信息当前即使尚未全用到，也与本条指令一起保存，避免后续从已经换成 B 的译码级重新取 A 的字段。

本模块不需要 imm_type：立即数生成器已经在 id_stage 按类型生成了完整的 `imm_out`。本模块也不接存储器请求或后端 WB 写口。

## 10. 最容易写错的几处

| 错误写法或遗漏 | 实际问题 | 正确处理 |
|---|---|---|
| 用组合块直接把输入给输出 | 输入换 B，执行级立刻看见 B，没有保存 A | 使用 posedge 时钟块和 <= |
| 只保存数值，不保存 rd 和控制 | 数据来自 A，写入目标或操作却可能来自 B | 15 项一起更新 |
| 用 if(valid_in) 包住正常装入 | 没新指令时旧 valid 仍为 1 | 正常沿也装入 valid=0 |
| hold 分支把 valid 清零 | 等待中的指令丢失 | hold 保持全部字段 |
| 先判断 hold，再判断 flush | 要取消的指令可能被继续留下 | rst > flush > hold > 装入 |
| 在 rst 判断外再写一组正常赋值 | 同一沿复位赋值可能被后续赋值覆盖 | 使用互斥的 if/else 链 |
| 在时钟块里误用 = | 同沿采样关系更难保证，容易引入仿真竞争 | 保存统一用 <= |
| 在这里计算加法或再次译码 | 混入执行级或译码级职责 | id_ex 只负责整包保存 |

## 11. 编写后的检查与当前状态

你先按第 2～7 节写好模块。助手负责创建和运行正式测试，不要求你编写 testbench；你需要能对照 A/B 例子解释预期。

在项目根目录可用下面命令单独检查语法：

```bash
cd /home/hhlong/zynq7020/risc-v-cpu
iverilog -g2005 -Wall -s id_ex -o /tmp/id_ex_compile.vvp rtl/id_ex.v
```

编译通过只说明语法和结构可接受，不能证明优先级、保持或整包对应关系正确。正式检查应包含：

- 同步复位前后、一拍中途更改输入和复位，确认只有上升沿更新。
- 连续接收 A、B，逐项检查两条指令的 PC、操作数、rd、控制没有错配。
- 保持有效位置和无效位置，期间改变全部输入，输出仍保持。
- 正常装入 valid=0，旧有效标志必须消失；无效输入数据仍照样采样。
- flush 与 hold 同时出现、rst 与其他控制同时出现，确认优先级。
- 有效非法指令保留 PC、valid、illegal；合法 NOP 的 valid 仍可为 1。
- 与 id_stage 连接后检查沿前、沿后以及写回旁路，区分独立测试与连接测试结果。

检查要逐项识别 X/Z；已初始化、应该确定的字段出现未知值必须失败。未使用的寄存器读口可能本来就是 X，不能误说 id_ex 将它保存后就“计算错了”。正式测试需要设置超时。

2026-12-08：本次交付为教学指南和 README 入口。已核对接口与现有 id_stage 输出对应，并将第 2～7 节片段重组为临时代码，完成 Verilog 编译检查；该检查不代表正式 RTL 独立行为通过或与 CPU 连接通过。当时未创建 `rtl/id_ex.v` 或正式测试文件；下面记录后续实现的实际检查结果。

2026-12-09：在你已写好的复位、清除和分支结构上，补齐了 15 项的显式保持及正常装入，去掉文件末尾误留的 Markdown 标记。没有改变端口或增加其他功能。独立测试 645 次检查通过；IF/ID + id_stage + id_ex 的连接测试 11 次检查通过，覆盖 A/B 同沿交接、保持期间寄存器写回、解除保持、无效位置、有效非法指令、清除优先于保持及同沿写回旁路采样。检查次数包含整包重复比较，不代表同样数量的功能种类。尚未接入执行级或完整 CPU。

测试文件是 [tb_id_ex.v](../tb/tb_id_ex.v) 和 [tb_id_ex_chain.v](../tb/tb_id_ex_chain.v)。在项目根目录运行：

```bash
iverilog -g2005 -s tb_id_ex -o /tmp/tb_id_ex.vvp rtl/id_ex.v tb/tb_id_ex.v
(cd /tmp && vvp /tmp/tb_id_ex.vvp)
iverilog -g2005 -s tb_id_ex_chain -o /tmp/tb_id_ex_chain.vvp rtl/if_id.v rtl/id_stage.v rtl/decoder.v rtl/regfile.v rtl/imm_gen.v rtl/id_ex.v tb/tb_id_ex_chain.v
(cd /tmp && vvp /tmp/tb_id_ex_chain.vvp)
```

完成本模块后，下一步是 `ex_stage.v`：根据保存的控制选择第二个操作数，调用已有 ALU 计算，并继续携带 PC、目的寄存器和写回控制。
