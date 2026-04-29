#!/usr/bin/env python3
import argparse
import json
import re
from pathlib import Path


CALL_RE = re.compile(
    r"pss_soc_(uart_tx|uart_rx_check|timer_poll|mem_write|mem_check|dma_memcpy)\("
    r"\s*(0x[0-9a-fA-F]+|\d+)"
    r"(?:\s*,\s*(0x[0-9a-fA-F]+|\d+))?"
    r"\s*\);"
)


def parse_generated_c(path):
    text = Path(path).read_text(encoding="utf-8", errors="replace")
    seed_match = re.search(r"Generation seed:\s*(-?\d+)", text)
    seed = seed_match.group(1) if seed_match else "unknown"

    actions = []
    for match in CALL_RE.finditer(text):
        op = match.group(1)
        p0 = int(match.group(2), 0)
        p1 = int(match.group(3), 0) if match.group(3) is not None else 0

        if op == "uart_tx":
            actions.append({"op": "UART_TX", "p0": p0 & 0xFF, "p1": 0})
        elif op == "uart_rx_check":
            actions.append({"op": "UART_RX_CHECK", "p0": p0 & 0xFF, "p1": 0})
        elif op == "timer_poll":
            actions.append({"op": "TIMER_POLL", "p0": p0 & 0xFFFF, "p1": 0})
        elif op == "mem_write":
            actions.append({"op": "MEM_WRITE", "p0": p0 & 0xFF, "p1": p1 & 0xFFFF})
        elif op == "mem_check":
            actions.append({"op": "MEM_CHECK", "p0": p0 & 0xFF, "p1": p1 & 0xFFFF})
        elif op == "dma_memcpy":
            actions.append({"op": "DMA_MEMCPY", "p0": p0 & 0xFF, "p1": p1 & 0xFF})

    return seed, actions


def emit_trace(seed, actions, trace_dir, top_action):
    path = Path(trace_dir)
    path.mkdir(parents=True, exist_ok=True)
    trace = {
        "seed": seed,
        "top_action": top_action,
        "action_count": len(actions),
        "counts": {
            "uart_tx": sum(1 for a in actions if a["op"] == "UART_TX"),
            "uart_rx_check": sum(1 for a in actions if a["op"] == "UART_RX_CHECK"),
            "timer_poll": sum(1 for a in actions if a["op"] == "TIMER_POLL"),
            "mem_write": sum(1 for a in actions if a["op"] == "MEM_WRITE"),
            "mem_check": sum(1 for a in actions if a["op"] == "MEM_CHECK"),
            "dma_memcpy": sum(1 for a in actions if a["op"] == "DMA_MEMCPY"),
        },
        "actions": actions,
    }
    (path / "scenario_trace.json").write_text(json.dumps(trace, indent=2), encoding="ascii")


def emit_uart_expected(actions, out_dir):
    path = Path(out_dir)
    path.mkdir(parents=True, exist_ok=True)
    tx_payloads = [a["p0"] for a in actions if a["op"] == "UART_TX"]
    rx_payloads = [a["p0"] for a in actions if a["op"] == "UART_RX_CHECK"]
    expected = {
        "tx_count": len(tx_payloads),
        "rx_check_count": len(rx_payloads),
        "tx_payloads": tx_payloads,
        "rx_expected_payloads": rx_payloads,
    }
    (path / "uart_expected.json").write_text(json.dumps(expected, indent=2), encoding="ascii")


def emit_c(seed, actions, top_action, out_path):
    out = Path(out_path)
    count_uart_tx = sum(1 for a in actions if a["op"] == "UART_TX")
    count_uart_rx_check = sum(1 for a in actions if a["op"] == "UART_RX_CHECK")
    count_timer = sum(1 for a in actions if a["op"] == "TIMER_POLL")
    count_mem_write = sum(1 for a in actions if a["op"] == "MEM_WRITE")
    count_mem_check = sum(1 for a in actions if a["op"] == "MEM_CHECK")
    count_dma_memcpy = sum(1 for a in actions if a["op"] == "DMA_MEMCPY")

    enum_name = {
        "UART_TX": "PSS_SOC_UART_TX",
        "UART_RX_CHECK": "PSS_SOC_UART_RX_CHECK",
        "TIMER_POLL": "PSS_SOC_TIMER_POLL",
        "MEM_WRITE": "PSS_SOC_MEM_WRITE",
        "MEM_CHECK": "PSS_SOC_MEM_CHECK",
        "DMA_MEMCPY": "PSS_SOC_DMA_MEMCPY",
    }

    action_rows = "\n".join(
        f"    {{{enum_name[a['op']]}, 0x{a['p0']:x}, 0x{a['p1']:x}}},"
        for a in actions
    )
    if not action_rows:
        action_rows = "    {PSS_SOC_TIMER_POLL, 0x40, 0x0},"

    source = f"""#include "pss_runtime.h"

static const pss_soc_action_t pss_actions[] = {{
{action_rows}
}};

int main(void)
{{
    unsigned int i;
    const unsigned int action_count = sizeof(pss_actions) / sizeof(pss_actions[0]);
    pss_soc_stats_t stats = {{0U, 0U, 0U, 0U, 0U, 0U}};
    const pss_soc_expected_t expected = {{
        {count_uart_tx}U,
        {count_uart_rx_check}U,
        {count_timer}U,
        {count_mem_write}U,
        {count_mem_check}U,
        {count_dma_memcpy}U
    }};

    pss_soc_boot("{top_action}", "{seed}");
    pss_soc_uart_config();
    pss_soc_timer_prepare();

    for (i = 0U; i < action_count; ++i) {{
        pss_soc_execute_action(&pss_actions[i], &stats);
    }}

    pss_soc_finalize(&stats, &expected);

    return 0;
}}
"""
    out.write_text(source, encoding="ascii")


def main():
    parser = argparse.ArgumentParser(description="Generate a wujian100_open bare-metal C case from Perspec output.")
    parser.add_argument("--perspec-c", required=True, help="Perspec-generated perspec_sv_test.c")
    parser.add_argument("--out", required=True, help="Generated C testcase path")
    parser.add_argument("--trace-dir", required=True, help="Directory for scenario trace JSON")
    parser.add_argument("--vector-dir", required=True, help="Directory for expected UART JSON")
    parser.add_argument("--top-action", default="scenario_soc_mixed_a", help="Top action name for trace metadata")
    args = parser.parse_args()

    seed, actions = parse_generated_c(args.perspec_c)
    if not actions:
        raise SystemExit("No PSS SoC actions found in Perspec-generated C")

    emit_trace(seed, actions, args.trace_dir, args.top_action)
    emit_uart_expected(actions, args.vector_dir)
    emit_c(seed, actions, args.top_action, args.out)


if __name__ == "__main__":
    main()
