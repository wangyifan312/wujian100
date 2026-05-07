#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PSS_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$PSS_ROOT/../.." && pwd)"
PROJECT_ROOT="${PROJECT_ROOT:-/root/Project_seu}"
WJ100_ROOT="${WJ100_ROOT:-$REPO_ROOT/wujian100_open}"
WJ100_DV_ROOT="${WJ100_DV_ROOT:-$REPO_ROOT/wujian_soc_pss/dv/uvm_st}"
MODEL_DIR="$PSS_ROOT/model"
MODEL_INIT_PSF="$MODEL_DIR/init.psf"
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

patch_runtime_header_once() {
  local generated_c="$1"
  local tmp_file="${generated_c}.tmp"
  local need_include=0
  local need_top_action=0
  local need_seed=0

  grep -q '#include "pss_runtime.h"' "$generated_c" || need_include=1
  grep -q 'PSS_TOP_ACTION_NAME' "$generated_c" || need_top_action=1
  grep -q 'PSS_SEED_VALUE' "$generated_c" || need_seed=1

  if [[ "$need_include" -eq 0 && "$need_top_action" -eq 0 && "$need_seed" -eq 0 ]]; then
    return 0
  fi

  {
    if [[ "$need_top_action" -eq 1 ]]; then
      printf '#define PSS_TOP_ACTION_NAME "%s"\n' "$TOP_ACTION"
    fi

    if [[ "$need_seed" -eq 1 ]]; then
      printf '#define PSS_SEED_VALUE "%s"\n' "$SEED"
    fi

    if [[ "$need_include" -eq 1 ]]; then
      printf '#include "pss_runtime.h"\n'
    fi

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

  {
    echo '#include "pss_runtime.h"'

    if [[ -f "$generated_dir/$generated_h" ]]; then
      echo "#include \"$generated_h\""
    else
      echo "extern void ${PERSPEC_MAIN_FUNCTION}(void);"
    fi

    echo ''
    echo 'int main(void)'
    echo '{'
    echo "  ${PERSPEC_MAIN_FUNCTION}();"
    echo '  return 0;'
    echo '}'
  } > "$wrapper_c"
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
    cd "$MODEL_DIR"
    perspec generate \
      -f "$MODEL_INIT_PSF" \
      -top_action "$TOP_ACTION" \
      -seed "$SEED" \
      -target_dir "$PERSPEC_TARGET_DIR" \
      -main_function "$PERSPEC_MAIN_FUNCTION" \
      -messages FALSE \
      > "$PERSPEC_LOG" 2>&1
  )

  PERSPEC_C="$(find_generated_c "$PERSPEC_TARGET_DIR")"
  if [[ -z "$PERSPEC_C" || ! -f "$PERSPEC_C" ]]; then
    echo "[error] Cannot locate Perspec generated C testcase under $PERSPEC_TARGET_DIR" >&2
    echo "[error] Check $PERSPEC_LOG" >&2
    exit 1
  fi

  rm -rf "$CASE_SRC_DIR"
  mkdir -p "$CASE_SRC_DIR"

  cp "$PERSPEC_C" "$GENERATED_C"

  find "$(dirname "$PERSPEC_C")" -maxdepth 1 -type f -name '*.h' -exec cp {} "$CASE_SRC_DIR/" \;

  PERSPEC_H="${PERSPEC_C%.c}.h"
  if [[ -f "$PERSPEC_H" ]]; then
    cp "$PERSPEC_H" "$CASE_SRC_DIR/"
  fi

  cp "$RUNTIME_DIR/pss_runtime.h" "$CASE_SRC_DIR/pss_runtime.h"
  cp "$RUNTIME_DIR/pss_runtime.c" "$CASE_SRC_DIR/pss_runtime.c"
  cp "$RUNTIME_DIR/slnp_macros.h" "$CASE_SRC_DIR/slnp_macros.h"
  cp "$RUNTIME_DIR/perspec_direct_support.c" "$CASE_SRC_DIR/perspec_direct_support.c"

  patch_runtime_header_once "$GENERATED_C"
  ensure_wrapper_main "$CASE_SRC_DIR" "$GENERATED_C"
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
