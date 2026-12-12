# ex_stage：选好两个操作数，让 ALU 计算

**ex_stage（EX，执行级）使用 id_ex 保存的操作数和控制信号，选择 ALU 输入，计算结果，再把结果与本条指令的信息交给后续 EX/MEM。**

这一版先处理当前 decoder 支持的 R 型和 I 型整数运算。已有 ALU 不需要重写，本模块主要编写选择逻辑、实例化和输出连接。[ex_stage.v](../rtl/ex_stage.v) 第一版已接线。现有 RTL 沿用你的写法，把操作数选择（if/else）和输出赋值放在同一个组合块。下文为讲解方便，将两部分拆开演示；对照实际代码时，直接看这一个组合块即可。后续 EX/MEM 尚未实现。

```text
id_ex ── 操作数与控制 ──> ex_stage ── 结果与本条指令信息 ──> ex_mem
 上升沿保存                 组合计算                        后续上升沿保存
```

可同时参照 [id_ex.v](../rtl/id_ex.v)、[alu.v](../rtl/alu.v) 和 [ID/EX 指南](id_ex.md)。先按第 2～6 节落笔，时序和接口查询放在后面。

## 1. 从同一条 ADDI 指令继续往下走

指令 A 位于地址 0：

```assembly
addi x3, x1, 5
```

机器码为 `32'h00508193`，假设 x1 的值为 10。id_ex 已经保存：

```text
pc_out           = 0
instr_out        = 32'h00508193
valid_out        = 1
rs1_data_out     = 10
imm_out          = 5
alu_op_out       = 0       // 本项目的加法编号
alu_src2_imm_out = 1       // 第二个操作数选立即数
rd_addr_out      = 3
reg_write_out    = 1
illegal_out      = 0
```

ex_stage 要完成的事情很具体：

1. 把第一个寄存器值 10 送给 ALU 的第一个输入。
2. 看见 `alu_src2_imm_in=1`，把立即数 5 送给第二个输入。
3. 把运算编号 0 送给 ALU，得到结果 15。
4. 输出结果 15，同时继续携带地址 0、原机器码、目的寄存器编号 3、valid 和写回要求。

这时只准备好了“将来写入 x3 的值是 15”，还没有真正写入 x3。实际写回由后端完成。

## 2. 第一步：先写需要的输入输出

新建 `rtl/ex_stage.v`，先写下面的端口外框。待补注释表示后续填写位置，此时还不是完整功能：

```verilog
module ex_stage(
  // 全部来自 id_ex 保存后的输出。
  input wire [31:0] pc_in,
  input wire [31:0] instr_in,
  input wire valid_in,
  input wire [31:0] rs1_data_in,
  input wire [31:0] rs2_data_in,
  input wire [31:0] imm_in,
  input wire [4:0] alu_op_in,
  input wire alu_src2_imm_in,
  input wire [4:0] rd_addr_in,
  input wire reg_write_in,
  input wire illegal_in,

  // 后续由 EX/MEM 保存。
  output reg [31:0] pc_out,
  output reg [31:0] instr_out,
  output reg valid_out,
  output reg [31:0] alu_result_out,
  output reg [4:0] rd_addr_out,
  output reg reg_write_out,
  output reg illegal_out
);

  // 待补：第 3 节的内部信号。
  // 待补：第 4 节的操作数选择块。
  // 待补：第 5 节的 ALU 实例。
  // 待补：第 6 节的输出块。

endmodule
```

输入的名字与 id_ex 对应，例如 id_ex 的 `rs1_data_out` 接到这里的 `rs1_data_in`。不要回到 id_stage 取数据，因为它可能已经在译码下一条 B；这里需要的是 id_ex 保存的 A。

按工程约定，输出全部声明为 `reg`，稍后用组合 `always@(*)` 赋值。**本模块没有新增保存位置，因此第一版没有 clk、rst、hold_in 或 flush_in。** 前后流水线寄存器负责保存、保持和清除，第 8 节具体说明。

第一版暂不接收源寄存器编号和 used 标志：当前只使用已经保存的读值，不做前递或依赖检测。id_ex 仍保留这些字段，后续接前递时，再将所需编号和 used 引入执行数据通路。

**检查：本例输入应包含寄存器值 10 和目的编号 3，而不是只给出 x1 编号后让本模块重新读寄存器。regfile 已在 id_stage 内，这里不再实例化一份。**

## 3. 第二步：声明一份选择结果和一根 ALU 结果线

要求是：ALU 的第二个输入可能来自立即数，也可能来自第二个寄存器，所以需要一个变量表达选择结果；ALU 的输出也需要一根内部线接住。

在端口列表结束的 `);` 后，替换“第 3 节”的待补注释：

```verilog
reg [31:0] alu_data2;
wire [31:0] alu_result;
```

- `alu_data2` 是 32 位的第二个操作数，稍后在组合块里赋值，因此声明为 reg。它不保存上一拍的数。
- `alu_result` 由子模块 ALU 驱动，所以用内部 wire。随后在另一个组合块中，把它赋给外层的 `alu_result_out`。

第一个操作数当前始终使用 `rs1_data_in`，可以直接接 ALU 输入，不需要额外建一份变量。LUI、AUIPC 等需要选择零或 PC 的指令，留到对应译码扩展时再增加。

**检查：内部只有两个新增名字，没有 state、没有时钟块，也没有给每个端口重复建立一份寄存器。**

## 4. 第三步：先写第二个操作数的选择

要求：`alu_src2_imm_in=1` 时使用立即数，否则使用第二个寄存器值。

将下面组合块放在内部声明之后，替换“第 4 节”的待补注释：

```verilog
always@(*)begin
  alu_data2 = rs2_data_in;
  case(alu_src2_imm_in)
    1'b1:begin
      alu_data2 = imm_in;
    end
    default:begin
      // 正常控制为 0 时，使用前面的寄存器值。
    end
  endcase
end
```

逐句对应：先给出默认寄存器值；控制为 1 才改选立即数。组合计算使用阻塞赋值 `=`，并且所有情况都有确定的赋值路径，不能在 default 里写“保持上一拍”。

前面的默认赋值不是先输出一拍寄存器值、下一拍再选立即数；组合逻辑稳定后的最终值才是本次选择结果。

控制为 X/Z 时这里也会走 default，但这不代表未知控制合法。正式测试中，有效合法指令的控制必须已知，不能用默认分支掩盖上游错误。

**检查 A：rs2_data_in 故意给 99，imm_in=5，选择控制为 1，alu_data2 必须是 5。随后将选择控制改为 0，不等时钟，alu_data2 应变为 99。**

这条检查能分清“选择逻辑正确”与“两份输入恰好相等”。实际 A 的第二个原始读值也可能是 X，但只要控制明确为 1，就选择立即数 5。

## 5. 第四步：实例化已有 ALU

要求：把两个数和运算编号交给已有 ALU，让它计算。

在操作数选择块的 `end` 之后、`endmodule` 之前，替换“第 5 节”的待补注释：

```verilog
alu u_alu(
  .data1_in(rs1_data_in),
  .data2_in(alu_data2),
  .alu_op_in(alu_op_in),
  .data_out(alu_result)
);
```

`alu` 是已有模块名，`u_alu` 是这个实例的名字。左边端口必须与 [alu.v](../rtl/alu.v) 完全一致；右边写当前模块中的信号。

例如 `.data2_in(alu_data2)` 表示将刚选出的第二个操作数送入 ALU；`.data_out(alu_result)` 表示把计算结果接到内部 wire。

实例本身放在 always 外。当前 ALU 没有启用时钟、复位端口，不要因为文件里有注释掉的 clk/rst，就在实例里添加这两个端口。

**检查 A：第一个数 10，第二个数 5，运算编号 0，经过组合传播后 `alu_result=15`。** 若将运算编号改为 1，同样的输入应得到 5，说明运算控制也确实接进了 ALU。

不必在 ex_stage 再写 ADD、SUB、AND 等运算的 case；这些实现已经在 ALU 内部。

## 6. 第五步：输出结果，并让本条指令的信息继续往后走

要求：把结果与对应的原 PC、机器码、目的寄存器和控制一起交给 EX/MEM；无效或非法指令不能请求写回。

在 ALU 实例结束的 `);` 后，替换“第 6 节”的待补注释：

```verilog
always@(*)begin
  pc_out = pc_in;
  instr_out = instr_in;
  valid_out = valid_in;
  alu_result_out = alu_result;
  rd_addr_out = rd_addr_in;

  reg_write_out = valid_in && (!illegal_in) && reg_write_in;
  illegal_out = valid_in && illegal_in;
end
```

所有输出在每一种输入条件下都会赋值，没有保存旧值的分支。

| 要传递的信息 | 具体做法 |
|---|---|
| 指令原地址和机器码 | 直接传递 pc_in、instr_in，PC 不加 4 |
| 是否有指令 | valid_out 跟随 valid_in，不用“编码合法”代替有效位 |
| ALU 计算结果 | 从内部 alu_result 送到 alu_result_out |
| 将来写入哪里 | 传递 rd_addr_in；此时不实际写 regfile |
| 是否允许请求写回 | 必须同时满足有效、合法、上游要求写回 |
| 是否携带错误 | 只有有效指令才输出 illegal=1 |

**检查 A：输出地址 0、机器码 00508193、结果 15、目的编号 3、valid=1、reg_write=1、illegal=0。** 输入改为 valid=0 后，valid 和写回要求都为 0；结果线上仍可以有计算值，它不再是一条有效指令的结果。

有效非法指令应保留 `valid=1` 和 `illegal=1`，以便后续根据原 PC 报告错误，写回要求必须为 0。这里不需要强制把 ALU 原始结果清零；后级必须使用有效位和错误状态决定副作用。

当前非法标志来自上游 decoder，经 id_ex 保存后传入。本模块不会仅凭机器码再次判断合法性，也不会检查 ALU 运算编号是否在 0～9 内：有效合法指令的编号应由 decoder 保证。现有 ALU 对其他编号默认输出零，不能把这个零当作“指令合法”的证据。

补齐后，文件顺序应为：端口、两个内部信号、第一个组合块、ALU 实例、第二个组合块、`endmodule`。第一个块只驱动 alu_data2，ALU 只驱动 alu_result，第二个块只驱动模块输出，不存在同一信号被两处赋值。

## 7. 两个 always 和 ALU 怎样配合

这三部分是同时工作的电路，不是按文件顺序调用的三个步骤：

```text
rs1_data_in ────────────────────> ALU.data1_in

rs2_data_in ──┐
             ├─ 选择逻辑 ──────> ALU.data2_in
imm_in ──────┘      ↑
             alu_src2_imm_in

alu_op_in ─────────────────────> ALU.alu_op_in
                                      ↓
                                  alu_result
                                      ↓
                               alu_result_out
```

输入变化后，选择逻辑和 ALU 的结果需要经过组合传播才能稳定。仿真也需要让相关组合块完成更新；不要刚给输入赋值，就在同一条顺序语句后立即比较输出而不留传播时间。测试由助手处理这些细节。

`reg` 在这里允许 always 赋值，是否保存取决于行为：本模块使用完整组合块，因此没有新增上升沿保存。ALU 输出在波形中可能因传播暂时变化，下游在允许的采样沿接收稳定结果。

## 8. 和 id_ex、未来 EX/MEM 的时钟关系

继续使用 A，再令地址 4 的 B 为 `ADDI x4,x1,6`，假设两条都读取已经保存的 x1=10：

| 时刻 | id_ex 保存什么 | ex_stage 给出什么 | 后续 EX/MEM 做什么 |
|---|---|---|---|
| 上升沿 T 装入 A | 沿后保存 A 的整包信息 | 沿后组合传播，结果为 15，目的 x3，原地址 0 | T 沿采样的是沿前执行信息，不能在同沿采到刚装入的 A |
| T 与下一沿之间 | 继续保存 A | 持续提供 A 的结果及控制 | 尚未因为输出有值而自动保存 |
| 下一沿 U，两级允许推进 | id_ex 可同时装入 B | U 沿前仍提供 A 的信息 | U 沿保存 A 的结果 15 及对应信息 |
| U 沿之后 | 保存 B | 结果随 B 变为 16，目的 x4，原地址 4 | 继续保存刚接收的 A |

未来 EX/MEM 的正常装入条件是上升沿到来，且没有复位、清除、保持；该寄存器实现时要明确这些条件。当前尚不能声称完整流水线已经完成这次交接。

### 为什么这里没有 flush 和 hold

id_ex 已经负责在上升沿保持或清除输入给执行级的信息，未来 EX/MEM 则负责是否保存执行结果。ex_stage 本身只组合计算，不需要再存一份，也不新增一套保持分支。

- id_ex 保持 A 时，它提供的操作数和控制不变，ex_stage 继续给出 A 的计算结果。
- 后端无法接收时，后续控制器必须协调 id_ex 和 EX/MEM 的推进许可，不能只保持 A，却让下游每拍重复接收 A。
- id_ex 清除后，valid、写回等控制变为 0，ex_stage 随之输出无效位置。
- 同步复位也是在 id_ex 的复位上升沿后，才通过其输出影响这里。第一版 ex_stage 没有独立 rst 输入，不保证复位上升沿前立即清空输出。

即使保持期间 ALU 仍在给出结果，也不等于同一条指令被重复提交；真正的接收和副作用由寄存器有效位与后端控制决定。不能为了暂停而在本模块额外写一个 `always@(posedge clk)`，否则会改变预定流水线级数。

## 9. 端口和运算编号查阅

| ex_stage 信号 | 方向 / 位数 | 对接关系与含义 |
|---|---|---|
| pc_in、instr_in | 输入，各 32 | id_ex 对应输出，当前指令的原地址与机器码 |
| valid_in | 输入，1 | id_ex.valid_out，内容是否算一条指令 |
| rs1_data_in、rs2_data_in | 输入，各 32 | id_ex 对应读值输出 |
| imm_in | 输入，32 | id_ex.imm_out，已扩展的立即数 |
| alu_op_in | 输入，5 | id_ex.alu_op_out，沿用 ALU 内部编号 |
| alu_src2_imm_in | 输入，1 | id_ex 对应选择控制，1 选立即数，0 选 rs2 值 |
| rd_addr_in | 输入，5 | id_ex.rd_addr_out，本条指令的目的编号 |
| reg_write_in、illegal_in | 输入，各 1 | id_ex 对应的写回意图和非法标志 |
| pc_out、instr_out | 输出，各 32 | 后续 EX/MEM 保存原指令信息 |
| valid_out | 输出，1 | 后续 EX/MEM 保存有效标志 |
| alu_result_out | 输出，32 | 后续 EX/MEM 保存计算结果 |
| rd_addr_out | 输出，5 | 后续 EX/MEM 保存结果对应的目的编号 |
| reg_write_out、illegal_out | 输出，各 1 | 后续 EX/MEM 保存处理后的控制和错误标志 |

| alu_op_in | 运算 |
|---|---|
| 0 | ADD，加法 |
| 1 | SUB，减法 |
| 2 / 3 / 4 | AND / OR / XOR，按位与、或、异或 |
| 5 | SLTU，无符号小于比较 |
| 6 / 7 | SLL / SRL，逻辑左移、逻辑右移 |
| 8 | SLT，有符号小于比较 |
| 9 | SRA，算术右移 |

移位使用现有 ALU 的 `data2_in[4:0]`，不必在本模块再截断整个立即数。例如 SRAI 的 I 型立即数原值可能是 `32'h405`，低 5 位表示移 5 位，ALU 根据编号 9 进行算术右移。不要把所有指令的立即数都截成 5 位，否则普通 ADDI 的负数和较大立即数会出错。

## 10. 容易写错的位置和当前范围

| 错误写法 | 会发生什么 | 应怎样处理 |
|---|---|---|
| ALU 第二输入始终接 rs2_data_in | ADDI 使用错误的寄存器读值 | 先按 alu_src2_imm_in 选择 |
| ALU 运算固定为 0 | SUB、移位等全变成加法 | 连接保存后的 alu_op_in |
| ALU 输出直接接外层 output reg | 不符合本项目使用的 Verilog 写法 | 先接内部 wire，再由组合块赋给输出 |
| 选择块只写选立即数的分支 | 另一条件下可能保留旧选择值，形成锁存 | 默认值和分支保证完整赋值 |
| 结果属于 A，却从 id_stage 取 rd | 译码已换成 B，结果可能写到错误寄存器 | 输入全部取自同一份 id_ex 输出 |
| 非法指令直接把 valid 清零 | 错误和原 PC 被当作空位置丢掉 | 保留 valid 和 illegal，禁止写回 |
| 在组合块中用 <= | 增加不必要的仿真调度复杂性 | 本模块组合计算统一用 = |

第一版只接通已支持的整数 ALU 路径，不包含前递、分支比较与跳转、访存请求、真正寄存器写回或完整有序错误处理。后续 load/store 还需地址计算和 store 数据通路；跳转需要目标地址与返回地址选择；它们不能只靠现有的第二操作数选择自动获得。

后续接入前递时，要根据源编号及 used 选择更新的寄存器值，再供 ALU 使用；立即数路径仍要按当前控制选择。现在使用的值来自 id_ex，尚未写回的依赖仍需按阶段用足够 NOP 隔开，不能认为 ALU 算对了就已经解决流水线依赖。

## 11. 编写和检查顺序

建议先完成端口和内部声明，再写操作数选择、ALU 实例，最后写输出块。每段只插入一次；全部补齐后再做完整接口编译，不要把中途没有驱动输出的外框当作完成。

在项目根目录用下面命令检查语法与实例端口：

```bash
cd /home/hhlong/zynq7020/risc-v-cpu
iverilog -g2005 -Wall -s ex_stage -o /tmp/ex_stage_compile.vvp rtl/ex_stage.v rtl/alu.v
```

正式测试由助手编写和运行，至少检查：

- 本例 A 得到 15，改变未选中的 rs2 值不应影响结果；切到寄存器路径后立即数不应影响结果。
- 全部 10 种 ALU 运算与现有编号一致，包括加减回绕、有符号和无符号比较差异。
- 正负立即数、移位 0/31、算术与逻辑右移；明确选中的输入出现 X 时不能误判通过。
- 一拍中途改变操作数或选择控制，结果随组合传播更新，没有额外时钟延迟。
- 空位置不请求写回或报告非法；有效非法指令保留 PC、valid、illegal 并关闭写回意图。
- 结果、目的寄存器和原 PC 一起切换，无前后两条指令混配。
- 与 id_ex 连接后检查上升沿前后、保持与清除；未来 EX/MEM 实现后再验证真正的接收。

2026-12-09：本次交付为指南及 README 入口。已核对输入与现有 id_ex、ALU 的接口，将第 2～6 节片段重组为临时代码，与现有 ALU 完成编译检查，并核对本地链接。仅确认指南可拼接编译，未创建正式 `rtl/ex_stage.v` 或测试文件，不宣称独立行为、流水线连接或完整 CPU 验证通过。

2026-12-12：实际 RTL 编译通过。临时独立仿真通过 5 次检查，覆盖立即数路径、寄存器路径、关闭写回、有效非法指令和无效位置。与 ID/EX、EX/MEM 的连接尚未仿真。

下一步是 `ex_mem.v`：在允许的上升沿把计算结果、原 PC、目的寄存器和控制信号一起保存，沿用已熟悉的复位、清除、保持和正常装入思路。
