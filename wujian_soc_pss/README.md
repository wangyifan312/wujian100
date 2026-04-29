# `wujian_soc_pss`

这个目录是 `wujian100_open` SoC 课题的独立验证工作区，用来统一承载：

- `DV/UVM` 环境
- `PSS` 场景模型与运行脚本
- 相关实验输出

目录边界：

- `dv/`：验证环境本体，例如 `uvm_st`
- `pss_st/`：SoC 级 `PSS -> real-core` 实验

依赖关系：

- `RTL / case / lib / tools` 仍来自 `../wujian100_open`
- 默认 `RISC-V` 交叉工具链使用 `/root/Project_seu/riscv_toolchain`
- 这个目录不再放到 `wujian100_open` 或 `Portable-Stimulus` 子树里，避免环境和 DUT 源码混杂

工具链约定：

- 当前主用 bare-metal 工具链是 `/root/Project_seu/riscv_toolchain`
- `dv/uvm_st/build_sw.sh` 默认就会从这个目录查找 `riscv64-unknown-elf-*`
- 旧的 `/root/Project_seu/tools/xuantie/...` 不再作为主路径；只有在显式传 `TOOL_PATH` 时才会覆盖默认值

当前主入口：

- `DV`：`./dv/uvm_st/run_vcs.sh`
- `PSS`：`./pss_st/scripts/run_real_core_vcs.sh`
