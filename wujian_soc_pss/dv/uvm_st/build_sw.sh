#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PROJECT_ROOT=$(cd "${SCRIPT_DIR}/../../.." && pwd)
WORKSPACE_ROOT=$(cd "${SCRIPT_DIR}/../../../.." && pwd)
WJ100_ROOT="${WJ100_ROOT:-${PROJECT_ROOT}/wujian100_open}"

OUT_DIR="${SCRIPT_DIR}/out"
SW_TEST=""
TOOL_PATH_DEFAULT="${WORKSPACE_ROOT}/riscv_toolchain"
TOOL_PATH_VALUE="${TOOL_PATH:-${TOOL_PATH_DEFAULT}}"
CPU_MODEL="e902m"

usage() {
  cat <<EOF
Usage: $(basename "$0") --sw-test <case.c|case.s|case.S> [options]

Options:
  --sw-test PATH           Software testcase source file
  --out-dir DIR            Build output directory, default: ${OUT_DIR}
  --tool-path DIR          Toolchain root, default: ${TOOL_PATH_DEFAULT}
  --cpu MODEL              CPU model, default: ${CPU_MODEL}
  -h, --help               Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sw-test)
      SW_TEST="$2"
      shift 2
      ;;
    --out-dir)
      OUT_DIR="$2"
      shift 2
      ;;
    --tool-path)
      TOOL_PATH_VALUE="$2"
      shift 2
      ;;
    --cpu)
      CPU_MODEL="$2"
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

if [[ -z "${SW_TEST}" ]]; then
  echo "--sw-test is required" >&2
  usage >&2
  exit 1
fi

if [[ ! -f "${SW_TEST}" ]]; then
  echo "Software testcase not found: ${SW_TEST}" >&2
  exit 1
fi

if [[ ! -x "${TOOL_PATH_VALUE}/bin/riscv64-unknown-elf-gcc" ]]; then
  echo "RISC-V toolchain not found under: ${TOOL_PATH_VALUE}" >&2
  echo "Expected compiler: ${TOOL_PATH_VALUE}/bin/riscv64-unknown-elf-gcc" >&2
  exit 2
fi

if [[ ! -d "${WJ100_ROOT}/lib" || ! -d "${WJ100_ROOT}/tools" ]]; then
  echo "wujian100_open repository root not found: ${WJ100_ROOT}" >&2
  exit 3
fi

BUILD_DIR="${OUT_DIR}/sw_build"
TOOLS_STAGING_DIR="${OUT_DIR}/tools"
CASE_DIR=$(cd "$(dirname "${SW_TEST}")" && pwd)
CASE_FILE=$(basename "${SW_TEST}")
CASE_BASE="${CASE_FILE%.*}"

rm -rf "${BUILD_DIR}"
mkdir -p "${BUILD_DIR}"
mkdir -p "${TOOLS_STAGING_DIR}"

cp "${WJ100_ROOT}/lib/Makefile" "${BUILD_DIR}/Makefile"
cp "${WJ100_ROOT}/lib/crt0.s" "${BUILD_DIR}/crt0.s"
cp "${WJ100_ROOT}/lib/linker.lcf" "${BUILD_DIR}/linker.lcf"
cp "${WJ100_ROOT}/tools/Srec2vmem.py" "${TOOLS_STAGING_DIR}/Srec2vmem.py"
cp "${WJ100_ROOT}/lib/clib/"*.h "${BUILD_DIR}/"
cp "${WJ100_ROOT}/lib/clib/"*.c "${BUILD_DIR}/"
cp "${WJ100_ROOT}/lib/newlib_wrap/"*.c "${BUILD_DIR}/"
cp "${SCRIPT_DIR}/sw_runtime/"*.h "${BUILD_DIR}/"

case "${SW_TEST}" in
  *.c)
    cp "${CASE_DIR}/"* "${BUILD_DIR}/"
    ;;
  *.s|*.S)
    cp "${SW_TEST}" "${BUILD_DIR}/"
    ;;
  *)
    echo "Unsupported software source: ${SW_TEST}" >&2
    exit 1
    ;;
esac

(
  cd "${BUILD_DIR}"
  TOOL_PATH="${TOOL_PATH_VALUE}" make clean >&2
  TOOL_PATH="${TOOL_PATH_VALUE}" make all CPU="${CPU_MODEL}" ENDIAN_MODE=little-endian FILE="${CASE_BASE}" >&2
)

cp "${BUILD_DIR}/test.pat" "${BUILD_DIR}/${CASE_BASE}.pat"
echo "${BUILD_DIR}/${CASE_BASE}.pat"
