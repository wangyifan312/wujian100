# `dv` 目录约定

这个目录用于放置 `wujian100_open` 的不同验证层级环境。

这里的 `DV` 资产已经从 `wujian100_open` RTL 仓库中解耦出来，统一收敛到：

- `../wujian_soc_pss/dv`

而被验证对象 `RTL/case/lib/tools` 仍保留在：

- `../wujian100_open`

原则是：

- **不同验证层级，使用不同顶层目录**
- **每个环境自带自己的 `tb/`、`uvm/`、`tests/`、`run` 脚本**
- **生成物放在各自环境的 `out/` 下**

## 当前规划

- `uvm_st/`
  - `SoC Test` 级环境
  - 面向当前 `wujian100_open` 顶层 DUT
  - 重点是 `CPU + software + SoC resource + UVM passive checking`

- `uvm_ut/`
  - `Unit Test` / `Block Test` 级环境预留目录
  - 后续如果拆 `USI/UART`、`GPIO`、`Timer`、`DMAC` 等模块级验证，可放在这里

## 命名建议

- `uvm_st`：SoC/System Test 级 UVM 环境
- `uvm_ut`：Unit/Block Test 级 UVM 环境
- 如果后续需要更细分，也继续按层级独立目录扩展，而不是把所有内容堆在一个环境里。

## 每个环境建议结构

```text
uvm_xx/
├── README.md
├── filelist/
├── tb/
├── uvm/
├── tests/
├── run_vcs.sh
└── out/
```

## 当前状态

- 当前已建环境：`uvm_st`
- 当前预留环境：`uvm_ut`
