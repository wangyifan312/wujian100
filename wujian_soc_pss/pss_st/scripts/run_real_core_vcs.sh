#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PSS_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT_ROOT="${PROJECT_ROOT:-/root/Project_seu}"
WJ100_ROOT="${WJ100_ROOT:-$PROJECT_ROOT/wujian100_open}"
WJ100_DV_ROOT="${WJ100_DV_ROOT:-$PROJECT_ROOT/wujian_soc_pss/dv/uvm_st}"
MODEL_DIR="$PSS_ROOT/model"
RUNTIME_DIR="$PSS_ROOT/runtime"
TOP_ACTION="${TOP_ACTION:-scenario_soc_mixed_a}"
SEED="${SEED:-random}"
OUT_DIR="${OUT_DIR:-$PSS_ROOT/build}"
RUN_ID="$(date +%Y%m%d_%H%M%S)"

PERSPEC_TARGET_DIR="$OUT_DIR/test_sv"
CASE_SRC_DIR="$OUT_DIR/generated_case_$RUN_ID"
GENERATED_C="$CASE_SRC_DIR/wj100_pss_soc_case.c"
TRACE_DIR="$OUT_DIR/trace_$RUN_ID"
VECTOR_DIR="$OUT_DIR/vector_$RUN_ID"
SIM_OUT_DIR="$OUT_DIR/uvm_run_$RUN_ID"
PERSPEC_LOG="$OUT_DIR/perspec_generate_$RUN_ID.log"

mkdir -p "$OUT_DIR"
mkdir -p "$PERSPEC_TARGET_DIR"
mkdir -p "$CASE_SRC_DIR"
mkdir -p "$TRACE_DIR"
mkdir -p "$VECTOR_DIR"
mkdir -p "$SIM_OUT_DIR"

echo "[run] Solving WJ100 PSS SoC scenario with Perspec"
(
  cd "$OUT_DIR"
  perspec generate \
    -pss "$MODEL_DIR/pss_top.pss" \
    -top_action "$TOP_ACTION" \
    -seed "$SEED" \
    -target_dir "$PERSPEC_TARGET_DIR" \
    -expand_messages \
    > "$PERSPEC_LOG" 2>&1
)

echo "[run] Translating Perspec solution into wujian100_open bare-metal C"
python3 "$SCRIPT_DIR/generate_wj100_real_core_c.py" \
  --perspec-c "$PERSPEC_TARGET_DIR/perspec_sv_test.c" \
  --out "$GENERATED_C" \
  --trace-dir "$TRACE_DIR" \
  --vector-dir "$VECTOR_DIR" \
  --top-action "$TOP_ACTION"

cp "$RUNTIME_DIR/pss_runtime.h" "$CASE_SRC_DIR/pss_runtime.h"
cp "$RUNTIME_DIR/pss_runtime.c" "$CASE_SRC_DIR/pss_runtime.c"

echo "[run] Building testcase and running wujian100_open UVM ST"
"$WJ100_DV_ROOT/run_vcs.sh" \
  --out-dir "$SIM_OUT_DIR" \
  --testname wj100_pss_soc_test \
  --sw-test "$GENERATED_C"

echo "[run] Done"
echo "[run] Outputs:"
echo "  Perspec log:   $PERSPEC_LOG"
echo "  Generated C:   $GENERATED_C"
echo "  Trace JSON:    $TRACE_DIR/scenario_trace.json"
echo "  UART expected: $VECTOR_DIR/uart_expected.json"
echo "  Compile log:   $SIM_OUT_DIR/compile.log"
echo "  Sim log:       $SIM_OUT_DIR/sim.log"
