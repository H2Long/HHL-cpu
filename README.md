# RV32I 五级流水 CPU 项目导航

## 目录约定

```text
risc-v-cpu/
├── README.md              项目导航与运行命令（本文）
├── doc/                   学习文档、设计说明、执行计划
│   ├── q&a.md             按日期整理的学习问答
│   ├── 30-day-plan.md     30 天执行计划
│   ├── regfile.md         寄存器堆
│   ├── alu.md             算术逻辑单元
│   ├── imm_gen.md         立即数生成器
│   ├── decoder.md         指令译码器
│   └── if_id.md           IF/ID 流水线寄存器编写指导
├── rtl/                   可综合的 Verilog 模块
│   ├── regfile.v
│   ├── alu.v
│   ├── imm_gen.v
│   ├── decoder.v
│   └── if_id.v
└── tb/                    测试平台、仅用于仿真的模型
    ├── tb_regfile.v
    ├── tb_decoder.v
    └── tb_if_id.v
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

## 本次目录整理的检查记录（2026-12-02）

整理前运行已有测试：regfile 的 50 项检查全部通过；decoder 的 28 项检查中有 1 项失败。失败指令为 `00509193`（SLLI），当前测试仍预期它是非法指令，而 RTL 已支持该指令，测试预期需要后续更新。

搬迁后已使用新路径重新编译并运行以上两个测试，输出与退出码均与整理前一致：regfile 50 项通过；decoder 仍为上述 1 项失败，退出码为 1。本次目录整理只移动文件、更新路径及说明，不调整 RTL 行为或测试预期。已核对全部 RTL 文件内容未变，文档中的相对链接均可找到对应文件。
