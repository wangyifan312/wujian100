# AGENTS.md

## Project Identity

This directory, `/root/Project_seu/wujian_100`, is the main graduation-project workspace for the WuJian100 PSS/UVM verification study.

Within this repository, keep the following boundary clear:

- Verification repository: `/root/Project_seu/wujian_100`
- Default DUT design tree: `/root/Project_seu/wujian_100/wujian100_open`
- Main verification workspace: `/root/Project_seu/wujian_100/wujian_soc_pss`

Do not treat `/root/Project_seu/wujian100_open` as the default DUT path for routine work unless the user explicitly asks to use that top-level copy.

## First View

When opening this repository in Codex, build context in this order:

1. Read [README.md](/root/Project_seu/wujian_100/README.md:1)
2. Read [wujian_soc_pss/README.md](/root/Project_seu/wujian_100/wujian_soc_pss/README.md:1)
3. If the task is PSS-related, read [wujian_soc_pss/pss_st/README.md](/root/Project_seu/wujian_100/wujian_soc_pss/pss_st/README.md:1)
4. If the task is UVM-related, read [wujian_soc_pss/dv/uvm_st/README.md](/root/Project_seu/wujian_100/wujian_soc_pss/dv/uvm_st/README.md:1)

This gives the minimum project picture:

- `wujian100_open/` is the DUT source tree.
- `wujian_soc_pss/dv/uvm_st/` is the SoC-level UVM passive checking environment.
- `wujian_soc_pss/pss_st/` is the PSS real-core experiment area.
- The active methodology is `PSS -> direct-C -> real-core execution -> UVM passive checking`.

## Current Flow Baseline

Default assumptions for current work:

- PSS tool: `Cadence Perspec`
- Simulator: `VCS`
- Main PSS flow: `direct_c`
- Legacy fallback flow: `legacy_python`
- Cross toolchain: `/root/Project_seu/riscv_toolchain`

Current verified understanding:

- The main flow is no longer Python-centered.
- `direct_c` is the default path in `pss_st/scripts/run_real_core_vcs.sh`.
- `legacy_python` is kept only as a fallback/debug path.
- The UVM environment is not the main active stimulus source at SoC level; the CPU executes `test.pat`, and UVM performs independent observation/checking.

Important distinction for future modeling work:

- The current verified execution baseline is still `PSS -> direct-C -> real-core execution -> UVM passive checking`.
- This execution baseline should not keep dictating long-term PSS model structure.
- New PSS modeling work should prioritize model/bridge decoupling so that the same scenario model can be reused across multiple backends and, later, multiple verification levels.

## PSS Modeling Direction

For future methodology work in this repository, treat the preferred architecture as:

- `model layer`
  - platform-independent PSS actions, constraints, resources, and scenario composition
- `bridge layer`
  - platform-specific mapping from model actions to execution mechanisms
- `execution layer`
  - concrete backends such as `real-core/direct-C` and `empty-CPU/UVM active`

Default research direction:

- Decouple the PSS `model layer` from the `bridge layer`.
- Keep scenario intent independent from `C`, `SV`, `UVM sequence`, or runtime implementation details.
- Use the same model layer to support multiple backends.
- Treat multi-level reuse across `block`, `subsystem`, and `SoC` as the long-term target, even if near-term implementation starts from SoC-level backends.

## PSS Model Organization Rules

Do not continue growing a single monolithic `pss_top.pss` that contains all resources, all scenarios, and all target realization code.

Preferred structure:

- Split the model layer into multiple `.pss` files by resource or subsystem domain.
- Use `pkg`/`import` as the main modularization mechanism.
- Keep each package focused on one coherent modeling domain, such as:
  - common types/shared constraints
  - UART
  - Timer
  - Memory
  - DMA
  - SoC scenario composition

Top-level PSS files should be lightweight and should mainly:

- import packages
- assemble SoC-level components
- declare resource pools
- declare address spaces or allocation boundaries
- assemble top-level scenarios

Important boundary:

- Use `pool` to organize resource instances, shared resources, or allocatable objects.
- Do not use `pool` as a substitute for file/package modularization.

## Scenario Source Of Truth

When PSS scenario modeling, action semantics, register behavior, resource constraints, or memory placement are uncertain, use the following source order:

1. [wujian100_open Userguide v1.0.docx](/root/Project_seu/wujian_100/wujian100_open/doc/wujian100_open%20Userguide%20v1.0.docx:1)
2. [wujian100_open/soc/](/root/Project_seu/wujian_100/wujian100_open/soc:1) RTL
3. existing bare-metal cases, `pss_runtime.c`, and checker implementations as secondary implementation references

Interpretation rule:

- If documentation and current implementation habits differ, treat observable RTL behavior as the final implementation boundary.
- Do not infer SoC behavior only from the current runtime API shape.
- When modeling DMA, address space, or peripheral behavior, prefer document/RTL evidence over historical convenience constants.

## Read This When

Use the following document map when specific problems come up.

### 1. “What is this repository and where should I work?”

Read:

- [README.md](/root/Project_seu/wujian_100/README.md:1)
- [wujian_soc_pss/README.md](/root/Project_seu/wujian_100/wujian_soc_pss/README.md:1)

### 2. “I need the current PSS flow, scripts, modes, runtime structure, or scenario entry points.”

Read:

- [wujian_soc_pss/pss_st/README.md](/root/Project_seu/wujian_100/wujian_soc_pss/pss_st/README.md:1)
- [wujian100_pss_direct_c_migration_plan.md](/root/Project_seu/wujian_100/wujian100_pss_direct_c_migration_plan.md:1)

Use these when checking:

- why `direct_c` is the default
- whether Python is still in the execution chain
- where `pss_runtime.c` fits
- how `TOP_ACTION` and `SEED` are used

### 3. “I need the UVM environment structure or SoC checker behavior.”

Read:

- [wujian_soc_pss/dv/uvm_st/README.md](/root/Project_seu/wujian_100/wujian_soc_pss/dv/uvm_st/README.md:1)

Use this when checking:

- how `test.pat` is loaded
- what `wj100_pss_soc_test` means
- what UVM is checking for `UART/Timer/GPIO`
- whether the environment is active-bus-driven or software-driven

### 4. “I need the design-side SoC architecture or DUT context.”

Read:

- [wujian100_open/README.md](/root/Project_seu/wujian_100/wujian100_open/README.md:1)
- [wujian100_open/soc_uvm_env_design.md](/root/Project_seu/wujian_100/wujian100_open/soc_uvm_env_design.md:1)
- [../notes/wujian100_open_soc_architecture_one_page.md](/root/Project_seu/notes/wujian100_open_soc_architecture_one_page.md:1)

Use these when checking:

- DUT module organization
- memory map or peripheral placement
- how the SoC-level environment relates to the design

### 5. “I need standards-based PSS modeling guidance before changing the model.”

Read:

- [../notes/pss_standard_v3_knowledge_base.md](/root/Project_seu/notes/pss_standard_v3_knowledge_base.md:1)
- [../notes/pss_literature_study.md](/root/Project_seu/notes/pss_literature_study.md:1)

Use these when checking:

- what should be an `atomic action` vs `compound action`
- when to use `resource`, `lock/share`, `address space`, `behavioral coverage`
- how `direct-C` fits within PSS standard semantics

### 5a. “I need to split the PSS model into packages, define a top-level assembly file, or decide whether something belongs in the model layer or bridge layer.”

Read:

- [../notes/pss_standard_v3_knowledge_base.md](/root/Project_seu/notes/pss_standard_v3_knowledge_base.md:1)
- this `AGENTS.md`

Use these when checking:

- whether a new concept belongs in the platform-independent model layer
- whether a realization detail belongs in the bridge layer instead
- whether a resource should become its own package
- whether `pool` is being used for resource organization instead of file modularization

### 6. “I need prior experiment context or why the current methodology looks like this.”

Read:

- [wujian100_pss_direct_c_migration_plan.md](/root/Project_seu/wujian_100/wujian100_pss_direct_c_migration_plan.md:1)
- [../notes/pss_uvm_example_reproduction.md](/root/Project_seu/notes/pss_uvm_example_reproduction.md:1)
- [../notes/openc910_real_core_c_execution.md](/root/Project_seu/notes/openc910_real_core_c_execution.md:1)

Use these when checking:

- why the project moved away from the older path
- how PSS/UVM mixed examples were previously studied
- why real-core execution is a deliberate methodology choice

### 7. “DMA behaves strangely, memory placement looks wrong, or instruction/data overlap is suspected.”

Read:

- [wujian_soc_pss/pss_st/README.md](/root/Project_seu/wujian_100/wujian_soc_pss/pss_st/README.md:1)
- [../notes/pss_standard_v3_knowledge_base.md](/root/Project_seu/notes/pss_standard_v3_knowledge_base.md:1)
- [wujian100_open Userguide v1.0.docx](/root/Project_seu/wujian_100/wujian100_open/doc/wujian100_open%20Userguide%20v1.0.docx:1)
- runtime implementation in `wujian_soc_pss/pss_st/runtime/pss_runtime.c`
- RTL under [wujian100_open/soc/](/root/Project_seu/wujian_100/wujian100_open/soc:1)

Current project note:

- `test.pat` executes from `ISRAM`
- DMA buffers for the direct-C SoC flow must stay in the `DSRAM` window
- Treat DMA source/destination placement as both an engineering constraint and a future PSS `address space` modeling topic

### 7a. “I need to know how a SoC resource should be modeled before I touch the PSS scenario.”

Read:

- [wujian100_open Userguide v1.0.docx](/root/Project_seu/wujian_100/wujian100_open/doc/wujian100_open%20Userguide%20v1.0.docx:1)
- RTL under [wujian100_open/soc/](/root/Project_seu/wujian_100/wujian100_open/soc:1)
- [../notes/pss_standard_v3_knowledge_base.md](/root/Project_seu/notes/pss_standard_v3_knowledge_base.md:1)

Use these when checking:

- register behavior and field meaning
- whether an action should be `atomic`, `compound`, or later `abstract`
- whether a resource belongs in its own package
- whether a constraint should be modeled as a resource rule, address-space rule, or bridge/runtime guard

### 8. “I need thesis-ready project framing, not just code details.”

Read:

- [../notes/pss_standard_v3_knowledge_base.md](/root/Project_seu/notes/pss_standard_v3_knowledge_base.md:1)
- [../notes/pss_literature_study.md](/root/Project_seu/notes/pss_literature_study.md:1)
- [wujian100_pss_direct_c_migration_plan.md](/root/Project_seu/wujian_100/wujian100_pss_direct_c_migration_plan.md:1)

These are the best starting points for:

- methodology chapters
- standard basis
- related work comparison
- explaining why this project combines PSS and UVM this way

## Working Notes

When modifying this repository, preserve these current project decisions unless the user explicitly changes direction:

- `wujian_100` is the verification repo.
- `wujian_100/wujian100_open` is the default DUT design tree.
- `direct_c` is the default PSS flow.
- `legacy_python` is retained only as fallback/debug compatibility.
- SoC stimulus is primarily software-driven, not UVM-sequence-driven.
- UVM remains the independent checking layer.
- New PSS model work should prioritize a platform-independent model layer.
- Realization-specific code should move toward bridge layers rather than being embedded in high-level scenario logic.
- The same scenario model should be designed for reuse across multiple backends and, long term, multiple verification levels.
- `pkg`/`import` is the preferred way to organize larger PSS models.
- `Userguide + RTL` is the default source of truth for scenario semantics and resource behavior.

## Update Rule

When the project methodology, default flow, key script entry, or document map changes, update this file together with the affected README or note so that future Codex sessions can recover project context quickly.
