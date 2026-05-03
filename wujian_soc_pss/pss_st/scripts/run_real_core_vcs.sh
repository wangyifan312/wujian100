#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PSS_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$PSS_ROOT/../.." && pwd)"
PROJECT_ROOT="${PROJECT_ROOT:-/root/Project_seu}"
WJ100_ROOT="${WJ100_ROOT:-$REPO_ROOT/wujian100_open}"
WJ100_DV_ROOT="${WJ100_DV_ROOT:-$REPO_ROOT/wujian_soc_pss/dv/uvm_st}"
MODEL_DIR="$PSS_ROOT/model"
RUNTIME_DIR="$PSS_ROOT/runtime"
TOP_ACTION="${TOP_ACTION:-scenario_soc_mixed_a}"
SEED="${SEED:-random}"
OUT_DIR="${OUT_DIR:-$PSS_ROOT/build}"
PSS_FLOW_MODE="${PSS_FLOW_MODE:-direct_c}"
RUN_ID="$(date +%Y%m%d_%H%M%S)"
PERSPEC_MAIN_FUNCTION="${PERSPEC_MAIN_FUNCTION:-sln_main}"

PERSPEC_TARGET_DIR="$OUT_DIR/test_sv_$RUN_ID"
CASE_SRC_DIR="$OUT_DIR/generated_case_$RUN_ID"
GENERATED_C="$CASE_SRC_DIR/wj100_pss_soc_case.c"
TRACE_DIR="$OUT_DIR/trace_$RUN_ID"
VECTOR_DIR="$OUT_DIR/vector_$RUN_ID"
SIM_OUT_DIR="$OUT_DIR/uvm_run_$RUN_ID"
PERSPEC_LOG="$OUT_DIR/perspec_generate_$RUN_ID.log"

mkdir -p "$OUT_DIR" "$PERSPEC_TARGET_DIR" "$CASE_SRC_DIR" "$TRACE_DIR" "$VECTOR_DIR" "$SIM_OUT_DIR"

find_generated_c() {
  local dir="$1"
  local cfile

  cfile="$(grep -Rsl 'pss_soc_direct_action' "$dir" --include='*.c' | head -n 1 || true)"
  if [[ -n "$cfile" ]]; then
    printf '%s\n' "$cfile"
    return 0
  fi

  cfile="$(grep -Rsl '^int[[:space:]]\+main[[:space:]]*(' "$dir" --include='*.c' | head -n 1 || true)"
  if [[ -n "$cfile" ]]; then
    printf '%s\n' "$cfile"
    return 0
  fi

  find "$dir" -type f -name '*.c' | head -n 1
}

inject_runtime_header() {
  local generated_c="$1"
  local tmp_file

  tmp_file="${generated_c}.tmp"
  {
    printf '#define PSS_TOP_ACTION_NAME "%s"\n' "$TOP_ACTION"
    printf '#define PSS_SEED_VALUE "%s"\n' "$SEED"
    printf '#include "pss_runtime.h"\n'
    cat "$generated_c"
  } > "$tmp_file"
  mv "$tmp_file" "$generated_c"
}

ensure_wrapper_main() {
  local generated_dir="$1"
  local generated_c="$2"
  local wrapper_c="$generated_dir/pss_direct_wrapper.c"
  local generated_h

  generated_h="$(basename "${generated_c%.c}.h")"

  if grep -Rqs '^int[[:space:]]\+main[[:space:]]*(' "$generated_dir" --include='*.c'; then
    return 0
  fi

  cat > "$wrapper_c" <<EOF
#include "pss_runtime.h"
#include "${generated_h}"

int main(void)
{
    ${PERSPEC_MAIN_FUNCTION}();
    return 0;
}
EOF
}

case "$PSS_FLOW_MODE" in
  direct_c|legacy_python)
    ;;
  *)
    echo "[error] Unknown PSS_FLOW_MODE=$PSS_FLOW_MODE" >&2
    echo "[error] Supported: direct_c, legacy_python" >&2
    exit 1
    ;;
esac

if [[ "$PSS_FLOW_MODE" == "direct_c" ]]; then
  echo "[run] Using PSS direct-C realization flow"
  (
    cd "$OUT_DIR"
    perspec generate \
      -pss "$MODEL_DIR/pss_top.pss" \
      -top_action "$TOP_ACTION" \
      -seed "$SEED" \
      -target_dir "$PERSPEC_TARGET_DIR" \
      -main_function "$PERSPEC_MAIN_FUNCTION" \
      -messages FALSE \
      > "$PERSPEC_LOG" 2>&1
  )

  GENERATED_C="$(find_generated_c "$PERSPEC_TARGET_DIR")"
  if [[ -z "$GENERATED_C" ]]; then
    echo "[error] Cannot locate Perspec generated C testcase under $PERSPEC_TARGET_DIR" >&2
    echo "[error] Check $PERSPEC_LOG" >&2
    exit 1
  fi

  GENERATED_DIR="$(cd "$(dirname "$GENERATED_C")" && pwd)"

  cp "$RUNTIME_DIR/pss_runtime.h" "$GENERATED_DIR/pss_runtime.h"
  cp "$RUNTIME_DIR/pss_runtime.c" "$GENERATED_DIR/pss_runtime.c"
  cp "$RUNTIME_DIR/slnp_macros.h" "$GENERATED_DIR/slnp_macros.h"
  cp "$RUNTIME_DIR/perspec_direct_support.c" "$GENERATED_DIR/perspec_direct_support.c"

  if ! grep -q '#include "pss_runtime.h"' "$GENERATED_C"; then
    inject_runtime_header "$GENERATED_C"
  fi

  if ! grep -q 'PSS_TOP_ACTION_NAME' "$GENERATED_C"; then
    inject_runtime_header "$GENERATED_C"
  fi

  ensure_wrapper_main "$GENERATED_DIR" "$GENERATED_C"
else
  echo "[run] Using legacy Python C generator flow"
  (
    cd "$OUT_DIR"
    perspec generate \
      -pss "$MODEL_DIR/pss_top_legacy.pss" \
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
fi

echo "[run] Building testcase and running wujian100_open UVM ST"
"$WJ100_DV_ROOT/run_vcs.sh" \
  --out-dir "$SIM_OUT_DIR" \
  --testname wj100_pss_soc_test \
  --sw-test "$GENERATED_C"

echo "[run] Done"
echo "[run] Outputs:"
echo "  Flow mode:     $PSS_FLOW_MODE"
echo "  Perspec log:   $PERSPEC_LOG"
echo "  Generated C:   $GENERATED_C"
if [[ "$PSS_FLOW_MODE" == "legacy_python" ]]; then
  echo "  Trace JSON:    $TRACE_DIR/scenario_trace.json"
  echo "  UART expected: $VECTOR_DIR/uart_expected.json"
fi
echo "  Compile log:   $SIM_OUT_DIR/compile.log"
echo "  Sim log:       $SIM_OUT_DIR/sim.log"
