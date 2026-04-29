# `wujian_100`

这个目录是 `wujian100_open` SoC 相关源码、验证环境和 `PSS` 实验的统一工作区。

后续默认从这里开展工作，而不是继续直接在 `/root/Project_seu/wujian100_open` 或 `/root/Project_seu/wujian_soc_pss` 下分散维护。

## 目录结构

- `wujian100_open/`
  - DUT RTL、`sdk`、`case`、`lib`、`tools`
- `wujian_soc_pss/`
  - `DV/UVM` 环境
  - `PSS real-core` 实验

## 常用入口

### UVM

```bash
cd /root/Project_seu/wujian_100/wujian_soc_pss
./dv/uvm_st/run_vcs.sh --sw-test /root/Project_seu/wujian_100/wujian100_open/case/timer/timer_test.c
```

### PSS

```bash
cd /root/Project_seu/wujian_100/wujian_soc_pss/pss_st
TOP_ACTION=scenario_soc_smoke_a SEED=123 bash ./scripts/run_real_core_vcs.sh
```

## 说明

- `riscv_toolchain` 默认仍假设位于 `/root/Project_seu/riscv_toolchain`
- 本工作区不包含工具链二进制
- `build/out/wave/log` 等生成物默认不纳入版本管理
