# RV32I 五级流水 CPU 项目导航

[模块指南与协作规范](AGENTS.md) 记录学习基础、讲解方式和文档编写要求，后续模块指导按此执行。

## 目录约定

```text
risc-v-cpu/
├── AGENTS.md              模块指南与协作规范
├── README.md              项目导航与运行命令（本文）
├── doc/                   学习文档、设计说明、执行计划
│   ├── q&a.md             按日期整理的学习问答
│   ├── 30-day-plan.md     30 天执行计划
│   ├── regfile.md         寄存器堆
│   ├── alu.md             算术逻辑单元
│   ├── imm_gen.md         立即数生成器
│   ├── decoder.md         指令译码器
│   ├── if_id.md           IF/ID 流水线寄存器编写指导
│   ├── pc_unit.md         PC 取指地址模块编写指导
│   ├── if_stage.md        取指模块功能与编写指导
│   ├── id_stage.md        译码级连接与编写指导
│   ├── id_ex.md           译码到执行的流水线寄存器指南
│   └── ex_stage.md        执行级操作数选择与 ALU 连接指南
├── rtl/                   可综合的 Verilog 模块
│   ├── regfile.v
│   ├── alu.v
│   ├── imm_gen.v
│   ├── decoder.v
│   ├── if_id.v
│   ├── pc_unit.v
│   ├── if_stage.v
│   ├── id_stage.v
│   ├── id_ex.v
│   └── ex_stage.v
└── tb/                    测试平台、仅用于仿真的模型
    ├── tb_regfile.v
    ├── tb_decoder.v
    ├── tb_if_id.v
    ├── tb_pc_unit.v
    ├── tb_if_stage.v
    ├── tb_id_stage.v
    ├── tb_id_ex.v
    └── tb_id_ex_chain.v
```

新增模块的代码放到 `rtl/`，说明文档放到 `doc/`，测试文件放到 `tb/` 并使用 `tb_` 前缀。例如已完成的 `rtl/if_id.v` 对应 `doc/if_id.md` 和 `tb/tb_if_id.v`。

文档中单独提到 `alu.v` 等文件名时，RTL 默认位于 `rtl/`，`tb_*.v` 默认位于 `tb/`。命令中的路径都相对于项目根目录执行。

## 学习文档

- [学习问答 Q&A](doc/q&a.md)
- [30 天执行计划](doc/30-day-plan.md)
- [寄存器堆](doc/regfile.md)
- [ALU](doc/alu.md)
- [立即数生成器](doc/imm_gen.md)
- [指令译码器](doc/decoder.md)
- [IF/ID 流水线寄存器](doc/if_id.md)
- [PC：记住下一次去哪里取指令](doc/pc_unit.md)
- [取指模块：把地址换成真正的指令](doc/if_stage.md)
- [译码级：连接译码器、寄存器堆和立即数生成器](doc/id_stage.md)
- [ID/EX：在上升沿存住译码结果](doc/id_ex.md)
- [执行级：选好两个操作数，让 ALU 计算](doc/ex_stage.md)

## 运行已有测试

先进入项目根目录：

```bash
cd /home/hhlong/zynq7020/risc-v-cpu
```

需要 Icarus Verilog（`iverilog`、`vvp`）。编译文件和波形统一放在 `/tmp/`，避免混入源文件目录；这些是临时文件，系统清理后可重新运行生成。

寄存器堆测试：

```bash
iverilog -g2005 -s tb_regfile -o /tmp/tb_regfile.vvp rtl/regfile.v tb/tb_regfile.v
(cd /tmp && vvp /tmp/tb_regfile.vvp)
```

需要查看波形时：

```bash
gtkwave /tmp/tb_regfile.vcd
```

译码与立即数、ALU 联合测试：

```bash
iverilog -g2005 -s tb_decoder -o /tmp/tb_decoder.vvp rtl/decoder.v rtl/imm_gen.v rtl/alu.v tb/tb_decoder.v
(cd /tmp && vvp /tmp/tb_decoder.vvp)
```

PC 独立测试：

```bash
iverilog -g2005 -s tb_pc_unit -o /tmp/tb_pc_unit.vvp rtl/pc_unit.v tb/tb_pc_unit.v
(cd /tmp && vvp /tmp/tb_pc_unit.vvp)
```

译码级独立行为测试：

```bash
iverilog -g2005 -s tb_id_stage -o /tmp/tb_id_stage.vvp rtl/id_stage.v rtl/decoder.v rtl/regfile.v rtl/imm_gen.v tb/tb_id_stage.v
(cd /tmp && vvp /tmp/tb_id_stage.vvp)
```

ID/EX 独立测试及 IF/ID、译码级连接测试：

```bash
iverilog -g2005 -s tb_id_ex -o /tmp/tb_id_ex.vvp rtl/id_ex.v tb/tb_id_ex.v
(cd /tmp && vvp /tmp/tb_id_ex.vvp)
iverilog -g2005 -s tb_id_ex_chain -o /tmp/tb_id_ex_chain.vvp rtl/if_id.v rtl/id_stage.v rtl/decoder.v rtl/regfile.v rtl/imm_gen.v rtl/id_ex.v tb/tb_id_ex_chain.v
(cd /tmp && vvp /tmp/tb_id_ex_chain.vvp)
```

取指与 PC、IF/ID 连接测试：

```bash
iverilog -g2005 -s tb_if_stage -o /tmp/tb_if_stage.vvp rtl/pc_unit.v rtl/if_stage.v rtl/if_id.v tb/tb_if_stage.v
(cd /tmp && vvp /tmp/tb_if_stage.vvp)
```

2026-12-05：PC 的 49 次检查通过；取指的 1848 次检查通过，共交出 29 条指令；已有 IF/ID 的 45 次检查复测通过。当前取指版本一次处理一条，尚未接入跳转取消、取指错误报告或完整 CPU。

2026-12-05 输出风格统一：当前所有 RTL 模块的输出均使用 `output reg`。id_stage 的子模块输出先接内部 wire，再由完整的组合 always 驱动外层输出，未增加流水级。译码级 718 次独立检查通过；regfile 50 次、decoder 联合检查 29 次、IF/ID 45 次、PC 49 次、取指连接检查 1848 次均通过。修正了 decoder 测试将合法 SLLI 判为非法的旧预期，同时保留非法移位编码的检查。ID/EX 和完整 CPU 尚未接入。

2026-12-09：id_ex 按 IF/ID 相同的 `rst > flush > hold > 装入` 思路补全，15 项数据与控制全部采用非阻塞赋值，保持分支逐项自赋值。645 次独立检查及 11 次 IF/ID + id_stage + id_ex 连接检查通过；执行级和完整 CPU 尚未接入。此前记录的“ID/EX 尚未接入”仅描述当时进度。

## 本次目录整理的检查记录（2026-12-02）

整理前运行已有测试：regfile 的 50 项检查全部通过；decoder 的 28 项检查中有 1 项失败。失败指令为 `00509193`（SLLI），当时测试仍预期它是非法指令，而 RTL 已支持该指令。此旧测试预期已于 2026-12-05 更新，结果见上方记录。

搬迁后已使用新路径重新编译并运行以上两个测试，输出与退出码均与整理前一致：regfile 50 项通过；decoder 仍为上述 1 项失败，退出码为 1。本次目录整理只移动文件、更新路径及说明，不调整 RTL 行为或测试预期。已核对全部 RTL 文件内容未变，文档中的相对链接均可找到对应文件。
