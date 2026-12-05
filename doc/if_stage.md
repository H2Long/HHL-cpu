# if_stage：从一句要求开始，逐步写成代码

**这个模块按 PC 给出的地址取回一条指令，再交给 IF/ID。**

本文对应当前的 `rtl/if_stage.v`，按实际编写顺序讲解。每一步都说明：要做什么、需要哪几行、放在哪里、怎样判断结果。输入输出已经列在代码中，不需要重新抄一遍。

可以把文档和代码并排看。代码片段是给现有文件对应位置看的，不要把每段都追加到文件末尾。完整代码已经实现，这份教程也可以用来理解和重新练习编写。

## 1. 第一步：把要做的事分成四步

先用一句具体要求确定流程：

> 一次只取一条。先记下地址，等存储器接下请求，再等指令回来，最后等 IF/ID 接收。

给这四步起名字，在端口列表结束的 `);` 后面写：

```verilog
localparam [1:0] IDLE = 2'd0; // 准备开始
localparam [1:0] SEND = 2'd1; // 等存储器接收请求
localparam [1:0] WAIT = 2'd2; // 等指令返回
localparam [1:0] HAVE = 2'd3; // 等 IF/ID 接收指令

reg [1:0] state;
```

`state` 保存当前步骤。例如它保存 SEND 的编号，就表示现在正在等存储器接收请求。

四个名字只是编号的别名，不是四个会依次自动执行的函数。**只有给 state 保存了新编号，当前步骤才会改变。**

先记住这个顺序：

```text
IDLE → SEND → WAIT → HAVE → IDLE
```

这不是每拍自动走一步；要等各步的条件满足才走。用一个变量记录做到哪一步，这种写法叫“状态机”。

## 2. 第二步：确定要保存哪两份数据

接着提出两个要求：

> PC 后面会加 4，但返回的指令仍然要配上原地址。
>
> IF/ID 暂时不能接时，已经返回的指令不能丢。

所以在 state 声明后面再写：

```verilog
reg [31:0] pc_temp;
reg [31:0] instr_temp;
```

| 变量 | 具体用途 |
|---|---|
| pc_temp | 先记住这次取指地址，例如 0 |
| instr_temp | 指令回来后先存住，例如指令 A |

想一个例子：请求地址 0 被接收后，PC 已经变成 4，几拍后 A 才返回。最后要交出的是 `pc_temp=0` 和 A，不能拿此时的 PC=4 配给 A。

此时内部一共需要记住三样：**步骤、地址、指令。**

## 3. 第三步：先写好第一个 always 的外框和复位

要求是：

> 上升沿更新保存的内容；复位时先清空，回到 IDLE。

在变量声明后面写下面这个外框。这里的注释表示稍后要填入的位置，不是完整功能：

```verilog
always@(posedge clk)begin
  if(rst)begin
    state <= IDLE;
    pc_temp <= 0;
    instr_temp <= 0;
  end else begin
    case(state)
      // 在这里放 IDLE、SEND、WAIT、HAVE 四个分支。
      default:begin
        state <= IDLE;
        pc_temp <= 0;
        instr_temp <= 0;
      end
    endcase
  end
end
```

`posedge clk` 表示只在上升沿做保存动作。这里使用 `<=`，和你写过的 IF/ID 一样。

rst=1 时只执行复位部分，不会继续进入下面的 case。这样就不用在四个步骤里各抄一遍复位，也不会复位后又被其他赋值覆盖。

default 是没有匹配到步骤编号时的备用处理。当前四个编号已经覆盖 2 位能表示的正常值，保留它让代码结构完整。

**检查这一小步：在上升沿遇到 rst=1，state 应为 IDLE，两份数据应为 0。**

## 4. 第四步：先填 IDLE，只做“记下地址”

要求是：

> 没有保持要求，就存下 PC 地址，准备提出请求；否则先不开始。

把下面这个分支放在第一个 `case(state)` 里面、default 前面：

```verilog
IDLE:begin
  if(!hold_in)begin
    pc_temp <= pc_in;
    state <= SEND;
  end else begin
    state <= IDLE;
  end
end
```

对应关系是一句一句的：

| 要求 | 对应代码 |
|---|---|
| 后面没有要求保持 | if(!hold_in) |
| 记住本次地址 | pc_temp <= pc_in |
| 下一步提出请求 | state <= SEND |
| 暂时不能开始 | state <= IDLE |

假设上升沿前 `state=IDLE`、`pc_in=0`、`hold_in=0`，沿后 pc_temp 变成 0，state 变成 SEND。

**这时只记好地址，还没有等到存储器接收。** 到 SEND 时如何把请求输出出去，第 8 节再写。

## 5. 第五步：填 SEND，只判断“请求接下了吗”

要求是：

> 请求已经提出。存储器接下它，就去等结果；没接下，就继续请求。

接在 IDLE 分支后面写：

```verilog
SEND:begin
  if(imem_req_ready_in)begin
    state <= WAIT;
  end else begin
    state <= SEND;
  end
end
```

`imem_req_ready_in` 是存储器给我们的信号，1 表示它可以接收请求。

这里没有再存 pc_in，因为这次请求必须一直使用 IDLE 时存下的 pc_temp，不能等着等着换成另一个地址。

这里也不判断 hold_in。已经提出的请求要继续完成，后面暂时忙，不代表可以随意撤回给存储器的请求。

**检查这一小步：ready 连续为 0，state 一直是 SEND；在 ready=1 的上升沿，进入 WAIT。**

为什么这里只检查 ready 就够了？因为第二个 always 会保证 SEND 期间请求信号为 1。两者在同一个上升沿都为 1，才算真正接收请求。

## 6. 第六步：填 WAIT，把返回的指令存下来

要求是：

> 指令到了就存住；还没到就继续等。

接在 SEND 分支后面写：

```verilog
WAIT:begin
  if(imem_rsp_valid_in)begin
    instr_temp <= imem_rsp_instr_in;
    state <= HAVE;
  end else begin
    state <= WAIT;
  end
end
```

逐句对照：

| 想判断或完成什么 | 写哪句 |
|---|---|
| 指令返回了吗？ | if(imem_rsp_valid_in) |
| 到了，把指令存下来 | instr_temp <= imem_rsp_instr_in |
| 已经拿到，下一步等交出 | state <= HAVE |
| 没到，继续等 | state <= WAIT |

注意两个输入的区别：valid 告诉我们“现在的数据算数”，instr 是返回的数据本身。valid=0 时，不把数据线上的值当成新指令。

这里同样不判断 hold_in。存储器可能只给一拍返回通知，即使 IF/ID 忙着，也必须先接住。

**检查这一小步：WAIT 中返回 valid=1、返回数据是 A，在这个上升沿保存 A，并进入 HAVE。原地址 pc_temp 不变。**

## 7. 第七步：填 HAVE，决定什么时候交出去

要求是：

> IF/ID 能接收就交出；不能接收就继续存着。

接在 WAIT 分支后面写：

```verilog
HAVE:begin
  if(!hold_in)begin
    state <= IDLE;
  end else begin
    state <= HAVE;
  end
end
```

你可能会问：“这里没写给 IF/ID 赋值，怎么就交出去了？”

因为本模块只能提供输出，IF/ID 自己在上升沿保存它的输入。下面的第二个 always 会在 HAVE 时把地址、指令和有效标记准备好。

当 hold_in=0 时，**同一个上升沿，IF/ID 保存当前输出，if_stage 回到 IDLE。** 不是先回 IDLE、再等 IF/ID 来拿。

hold_in=1 时继续留在 HAVE。这个分支没有改 pc_temp 和 instr_temp，所以它们自然保持，不必再给自己赋值。

到这里，第一个 case 就齐了：四个步骤分支，加上已有的 default。不要遗漏 endcase 和外层的 end。

## 8. 第八步：写第二个 always，让外面看见我们正在做什么

第一个 always 已经能记录“做到哪一步”，但还需要告诉外面：现在有没有请求，有没有指令可以交出。

**在第一个 always 完整结束之后，另写下面这个块。两个 always 都在 module 里面，互不嵌套。**

```verilog
always@(*)begin
  imem_req_addr_out = pc_temp;
  instr_out = instr_temp;
  pc_out = pc_temp;

  imem_req_valid_out = 1'b0;
  pc_step_out = 1'b0;
  valid_out = 1'b0;

  if(!rst)begin
    case(state)
      SEND:begin
        imem_req_valid_out = 1'b1;
        pc_step_out = imem_req_ready_in;
      end
      HAVE:begin
        valid_out = 1'b1;
      end
      default:begin
        // 其他步骤使用前面的默认值。
      end
    endcase
  end
end
```

这段分三小部分看。

### 先把保存的地址和指令接到输出

```verilog
imem_req_addr_out = pc_temp;
instr_out = instr_temp;
pc_out = pc_temp;
```

请求地址用保存的地址，给 IF/ID 的地址也用同一份；交出的指令用保存的 instr_temp。

数据线有值，不代表接收方现在就要使用。下面几个有效信号决定这些数据什么时候算数。

### 默认先不请求、不前进、不交出

```verilog
imem_req_valid_out = 1'b0;
pc_step_out = 1'b0;
valid_out = 1'b0;
```

这些默认值写在 case 前面，保证任何步骤都有确定输出。后面的分支再打开需要的信号，没提到的就用默认值。

这几句不会把 instr_temp 或 pc_temp 清零，也不是“先输出一拍 0，再输出一拍 1”。同一次组合计算最终得到的值才是这里规定的输出。

### SEND 打开请求，HAVE 打开“有指令”

在 SEND：

```verilog
imem_req_valid_out = 1'b1;
pc_step_out = imem_req_ready_in;
```

第一句告诉存储器“我在请求”。第二句表示：存储器 ready=1，就让 PC 的 step_in 也为 1。

因此在接收请求的同一个上升沿，存储器接下请求、PC 加 4、第一个 always 把步骤改为 WAIT。进入 WAIT 后，请求信号回到默认的 0，不会重复发送。

在 HAVE：

```verilog
valid_out = 1'b1;
```

它告诉 IF/ID“我这里有指令”。即使 hold_in=1，它仍然为 1，因为指令确实在这里，只是后面暂时不接。

IDLE、WAIT 使用默认值；复位时不进入 case，三个控制信号也都是 0。

## 9. 两个 always 到底怎样配合

| 代码位置 | 回答的问题 | 赋值写法 |
|---|---|---|
| always@(posedge clk) | 这个上升沿要存下什么、下一步去哪？ | <= |
| always@(*) | 现在这个步骤，需要向外给什么信号？ | = |

它们一直同时工作，不是代码从上到下执行完第一个，再执行第二个。

例如第一个块在上升沿把 state 改成 SEND，第二个块看到当前步骤是 SEND，就给出请求。之后继续等下一个满足条件的上升沿。

第二个块不需要等时钟才给输出，和你写过的 ALU 类似：条件变了，经过电路传播，输出就跟着变化。

不要在两个块里都给 state、pc_temp 或某个输出赋值。当前代码中，第一个块只负责三个内部保存值，第二个块负责输出。

输出声明为 reg，是为了允许在 always 中赋值，不表示这些输出必须写在时钟块里。

## 10. 用地址 0 的指令，检查一遍刚写的代码

假设地址 0 存着 A，下表记录每个上升沿完成之后的情况。假设 IF/ID 与本模块使用相同的 hold 和复位信号。

| 上升沿前的情况 | 这个上升沿做什么 | 沿后到下一沿之前 |
|---|---|---|
| rst=1 | 回 IDLE，清空保存值 | 不请求、不交出 |
| IDLE，hold=0，PC=0 | 保存地址 0，进入 SEND | 请求有效，地址为 0 |
| SEND，ready=0 | 留在 SEND | 继续请求地址 0，PC 不变 |
| SEND，ready=1 | 请求被接收，PC 加 4，进入 WAIT | 不再请求，继续记着原地址 0 |
| WAIT，返回 valid=0 | 留在 WAIT | 没有指令可交出 |
| WAIT，返回 valid=1、数据=A | 保存 A，进入 HAVE | 提供地址 0、A、valid_out=1 |
| HAVE，hold=1 | 留在 HAVE | 三样内容继续保留 |
| HAVE，hold=0 | IF/ID 保存地址 0 和 A，本模块回 IDLE | valid_out 变为 0 |
| IDLE，hold=0，PC=4 | 保存地址 4，进入 SEND | 开始请求下一条 |

一个上升沿只按沿前的 state 执行一个 case 分支。IDLE 里写了 state <= SEND，不会让同一个上升沿又执行一遍 SEND 分支。

## 11. hold_in 不是“整个模块停住”

这是之前讨论中容易卡住的地方。它的意思是“IF/ID 暂时不能接收”，所以代码只在 IDLE 和 HAVE 里判断它。

| 所在步骤 | hold_in=1 时的处理 |
|---|---|
| IDLE | 暂时不开始新的取指 |
| SEND | 仍然完成已经提出的请求 |
| WAIT | 指令返回时仍然存住 |
| HAVE | 留住已经取回的指令，暂时不交出 |

不能在整个 case 外面加一个“hold 时什么都不做”的判断，否则 WAIT 中可能错过只持续一拍的返回通知。

这几个常见修改也要分清：

- 时钟块中没有给 pc_temp 赋值，表示继续保存原地址。
- 第二个组合块需要把输出情况写全，前面的默认值就是为此准备的，不能随意删除。
- 请求和返回是两件事：ready=1 只表示请求可接收，不表示指令已返回。
- HAVE 的 valid_out=1 表示有指令；是否交出还要看 hold 和上升沿。

## 12. 输入输出查阅表

路径相对于项目根目录。模块是 `rtl/if_stage.v`，测试是 `tb/tb_if_stage.v`。

| 信号 | 方向/位数 | 由谁提供、做什么 |
|---|---|---|
| clk | 输入，1 | 公共时钟 |
| rst | 输入，1 | 公共复位，上升沿清空本模块 |
| pc_in | 输入，32 | PC 模块提供这次要取的地址 |
| pc_step_out | 输出，1 | 接 PC 的 step_in，通知顺序前进 |
| hold_in | 输入，1 | 与 IF/ID 使用同一个保持要求 |
| imem_req_valid_out | 输出，1 | 告诉存储器正在提出请求 |
| imem_req_addr_out | 输出，32 | 告诉存储器要取哪个地址 |
| imem_req_ready_in | 输入，1 | 存储器表示能接收请求 |
| imem_rsp_valid_in | 输入，1 | 存储器表示指令已返回 |
| imem_rsp_instr_in | 输入，32 | 存储器返回的指令 |
| instr_out | 输出，32 | 接 IF/ID 的 instr_in |
| pc_out | 输出，32 | 接 IF/ID 的 pc_in，使用原请求地址 |
| valid_out | 输出，1 | 接 IF/ID 的 valid_in，表示有指令可交出 |

imem 是指令存储器，req 是请求，rsp 是返回。名字不用死记，写到哪里就查哪个信号的作用。

## 13. 当前版本的约定与检查结果

当前代码一次只处理一条取指，请求接收后，最早在后续上升沿收到返回，不处理“同一个上升沿既接收请求又收到它的返回”的存储器。

存储器每接收一次请求，只返回一条对应指令。复位时，取指部分和测试里的存储器一起复位，取消旧请求，不在复位解除后返回旧数据。

跳转时丢弃旧指令、处理取指错误的逻辑尚未接入。这些后续增加，本文先解释已经实现的基本取指。

2026-12-05：当前取指代码与 PC、IF/ID 连接后，1848 次检查通过，共交出 29 条指令，覆盖等待接收、等待返回、后面保持以及中途复位。其中有一段连续完成了 26 次取指。检查次数包含每拍重复核对，不表示有 1848 种功能。

PC 独立测试的 49 次检查通过，IF/ID 原有的 45 次检查也复测通过。以上是已有运行记录，不等于完整 CPU 已经接通。

需要复测时，在项目根目录执行：

```bash
iverilog -g2005 -s tb_if_stage -o /tmp/tb_if_stage.vvp rtl/pc_unit.v rtl/if_stage.v rtl/if_id.v tb/tb_if_stage.v
(cd /tmp && vvp /tmp/tb_if_stage.vvp)
```

测试由助手负责，不要求你先学测试写法。波形文件在 `/tmp/tb_if_stage.vcd`。

重新练习时，先只写第 1～4 节，检查变量、复位和 IDLE 是否能说清楚，再逐个加 SEND、WAIT、HAVE。最后写第二个 always，把每一步需要向外给出的信号补齐。
