#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PROJECT_ROOT=$(cd "${SCRIPT_DIR}/../../.." && pwd)
WJ100_ROOT="${WJ100_ROOT:-${PROJECT_ROOT}/wujian100_open}"
SOC_DIR="${WJ100_ROOT}/soc"

OUT_DIR="${SCRIPT_DIR}/out"
TESTNAME="wj100_smoke_test"
TEST_PAT="${SCRIPT_DIR}/tests/minimal_pass/test.pat"
SW_TEST=""
TB_EXTRA=""
COMPILE_ONLY=0
DUMP_VCD=0
DUMPFILE=""
VCS_EXTRA_ARGS=""
SIM_EXTRA_ARGS=""

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Options:
  --compile-only           Compile only, do not run simv
  --out-dir DIR            Output directory
  --testname NAME          UVM_TESTNAME, default: ${TESTNAME}
  --test-pat PATH          test.pat path, default: ${TEST_PAT}
  --sw-test PATH           Build testcase from C/.s using README toolchain flow
  --tb-extra PATH          Extra testbench RTL file to compile
  --dump-vcd               Enable VCD dump explicitly
  --dumpfile PATH          VCD output path, used with --dump-vcd
  --vcs-args "ARGS"        Extra args appended to vcs compile
  --sim-args "ARGS"        Extra args appended to simv run
  -h, --help               Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --compile-only)
      COMPILE_ONLY=1
      shift
      ;;
    --out-dir)
      OUT_DIR="$2"
      shift 2
      ;;
    --testname)
      TESTNAME="$2"
      shift 2
      ;;
    --test-pat)
      TEST_PAT="$2"
      shift 2
      ;;
    --sw-test)
      SW_TEST="$2"
      shift 2
      ;;
    --tb-extra)
      TB_EXTRA="$2"
      shift 2
      ;;
    --dump-vcd)
      DUMP_VCD=1
      shift
      ;;
    --dumpfile)
      DUMPFILE="$2"
      shift 2
      ;;
    --vcs-args)
      VCS_EXTRA_ARGS="$2"
      shift 2
      ;;
    --sim-args)
      SIM_EXTRA_ARGS="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

mkdir -p "${OUT_DIR}"

if [[ ! -d "${SOC_DIR}" ]]; then
  echo "wujian100_open soc directory not found: ${SOC_DIR}" >&2
  exit 2
fi

if [[ -n "${SW_TEST}" ]]; then
  TEST_PAT=$("${SCRIPT_DIR}/build_sw.sh" --sw-test "${SW_TEST}" --out-dir "${OUT_DIR}")

  if [[ -z "${TB_EXTRA}" ]]; then
    companion_v="${SW_TEST%.*}.v"
    if [[ -f "${companion_v}" ]]; then
      TB_EXTRA="${companion_v}"
    fi
  fi
fi

cd "${SOC_DIR}"

vcs_cmd=(
  vcs -full64 -sverilog -ntb_opts uvm-1.2 +vcs+lic+wait
  -timescale=1ns/100ps
  -debug_access+all
  -Mdir="${OUT_DIR}/csrc"
  -o "${OUT_DIR}/simv"
  -l "${OUT_DIR}/compile.log"
  -f "${SOC_DIR}/wujian100_open_lib.filelist"
  -f "${SOC_DIR}/wujian100_open_syn.filelist"
  -f "${SCRIPT_DIR}/filelist/dv.f"
  "+define+TB_MODULE=wj100_uvm_top"
  "+define+TOP_MODULE=wj100_uvm_top.x_wujian100_open_top"
)

if [[ -n "${TB_EXTRA}" ]]; then
  vcs_cmd+=( "${TB_EXTRA}" )
fi

if [[ -n "${VCS_EXTRA_ARGS}" ]]; then
  # shellcheck disable=SC2206
  extra_vcs_args=( ${VCS_EXTRA_ARGS} )
  vcs_cmd+=( "${extra_vcs_args[@]}" )
fi

"${vcs_cmd[@]}"

if [[ "${COMPILE_ONLY}" -eq 0 ]]; then
  sim_cmd=(
    "${OUT_DIR}/simv"
    "+UVM_TESTNAME=${TESTNAME}"
    "+TEST_PAT=${TEST_PAT}"
    -l "${OUT_DIR}/sim.log"
  )

  if [[ "${DUMP_VCD}" -eq 1 ]]; then
    sim_cmd+=("+DUMP_VCD")
    if [[ -n "${DUMPFILE}" ]]; then
      sim_cmd+=("+DUMPFILE=${DUMPFILE}")
    fi
  fi

  if [[ -n "${SIM_EXTRA_ARGS}" ]]; then
    # shellcheck disable=SC2206
    extra_sim_args=( ${SIM_EXTRA_ARGS} )
    sim_cmd+=( "${extra_sim_args[@]}" )
  fi

  "${sim_cmd[@]}"
fi
