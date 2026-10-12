#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
v4 SAIF 回注 —— 前置条件预检（跑 Vivado 之前先自查，避免跑到一半才发现缺东西）

用法：
    C:\\Users\\123\\AppData\\Local\\Programs\\Python\\Python312\\python.exe sim_v4\\saif\\precheck_saif_v4.py

只用标准库，任何 Python 3 都能跑。
"""
import os
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent          # .../LDPC_digital/sim_v4/saif
DIGITAL = HERE.parent.parent                     # .../LDPC_digital
VIVADO_BIN = Path(r"E:\Vivado_2018.3\Vivado\2018.3\bin")
GLBL = Path(r"E:\Vivado_2018.3\Vivado\2018.3\data\verilog\src\glbl.v")

TIERS = {
    "ce4":   ("vivado_xc7a35t_v4_ce4",    "ldpc_a35t_v4_ce4"),
    "ce2":   ("vivado_xc7a35t_v4_ce2",    "ldpc_a35t_v4_ce2"),
    "ce1":   ("vivado_xc7a35t_v4_ce1",    "ldpc_a35t_v4_ce1"),
    "clk36": ("vivado_xc7a35t_v4_clk36.0", "ldpc_a35t_v4_clk36.0"),
}

ok = True


def check(label, cond, detail=""):
    global ok
    mark = "OK  " if cond else "缺失"
    if not cond:
        ok = False
    print(f"  [{mark}] {label}" + (f"   {detail}" if detail else ""))
    return cond


print("=" * 74)
print(" v4 SAIF 回注 · 前置条件预检")
print("=" * 74)

print("\n[1] Vivado 命令行工具")
for tool in ("vivado.bat", "xvlog.bat", "xelab.bat", "xsim.bat"):
    check(tool, (VIVADO_BIN / tool).exists(), str(VIVADO_BIN / tool))
check("glbl.v", GLBL.exists(), str(GLBL))

print("\n[2] SAIF 流程脚本自身")
for f in ("export_funcsim_v4.tcl", "tb_saif_board_v4.v",
          "run_saif_v4.tcl", "report_power_saif_v4.tcl", "run_saif_v4_all.bat"):
    check(f, (HERE / f).exists(), str(HERE / f))

print("\n[3] 各档实现后检查点（routed.dcp，至少要有 ce4）")
for tier, (proj, run) in TIERS.items():
    dcp = DIGITAL / proj / f"{run}.runs" / "impl_1" / "ldpc_board_top_routed.dcp"
    exists = dcp.exists()
    size = f"{dcp.stat().st_size/1e6:.1f} MB" if exists else ""
    # ce4 是必做档，缺了就报错；其它档只提示
    if tier == "ce4":
        check(f"{tier}: {dcp.name}", exists, size or str(dcp))
    else:
        print(f"  [{'OK  ' if exists else '可选'}] {tier}: {dcp.name}   {size}")

print("\n[4] 顶层 RTL（确认 v4 端口与 TB 一致）")
bt = DIGITAL / "rtl_version4" / "ldpc_board_top.v"
if check("rtl_version4/ldpc_board_top.v", bt.exists()):
    txt = bt.read_text(encoding="utf-8", errors="ignore")
    for port in ("clk_50m", "rst_n", "key1_n", "uart_rxd", "uart_txd", "led_n"):
        check(f"  端口 .{port}", port in txt)
    check("  por_cnt 存在（v4 新增 POR，TB 已按 300 拍等待）", "por_cnt" in txt)
    check("  db_cnt 位宽 23（TB force 值 23'd4000000）", "reg [22:0] db_cnt" in txt)

print("\n[5] 产物目录可写")
check("sim_v4/saif 可写", os.access(HERE, os.W_OK), str(HERE))

# ---------------------------------------------------------------------------
#  [6] 三方一致性交叉检查：TB / RTL / tcl 之间最容易错位的地方自动对一遍
# ---------------------------------------------------------------------------
print("\n[6] TB ↔ RTL ↔ tcl 交叉一致性")
tb_path = HERE / "tb_saif_board_v4.v"
run_path = HERE / "run_saif_v4.tcl"
rep_path = HERE / "report_power_saif_v4.tcl"
tb = tb_path.read_text(encoding="utf-8", errors="ignore") if tb_path.exists() else ""
run = run_path.read_text(encoding="utf-8", errors="ignore") if run_path.exists() else ""
rep = rep_path.read_text(encoding="utf-8", errors="ignore") if rep_path.exists() else ""

rtl_txt = ""
if bt.exists():
    rtl_txt = bt.read_text(encoding="utf-8", errors="ignore")

# 6.1 POR 等待拍数是否够 v4 的 por_cnt 需求
if rtl_txt:
    need_por = 255  # por_cnt 计满 8'hFF
    m = re.search(r"repeat\s*\(\s*(\d+)\s*\)\s*@\(posedge clk_50m\);\s*\n\s*\$display\(\"POR_DONE", tb)
    wait_por = int(m.group(1)) if m else -1
    check(f"TB 复位等待 {wait_por} 拍 >= RTL POR 需求 {need_por} 拍", wait_por >= need_por,
          "" if wait_por >= need_por else "← 等不够会让 rst_all_n 迟迟不拉高")

# 6.2 force 值与 RTL 里的消抖终值一致
m_rtl = re.search(r"db_cnt\s*==\s*23'd(\d+)", rtl_txt)
m_tb = re.search(r"23'd(\d+)", tb)
rtl_val = m_rtl.group(1) if m_rtl else None
tb_val = m_tb.group(1) if m_tb else None
check(f"TB force 值 {tb_val} == RTL 消抖终值 {rtl_val}", rtl_val is not None and rtl_val == tb_val,
      f"RTL: 23'd{rtl_val}  TB: 23'd{tb_val}")

# 6.3 ARM 判据用端口 led_n[2]，不引用内部 dut.start（注释里提到不算）
tb_code = "\n".join(l for l in tb.splitlines() if not l.lstrip().startswith("//"))
check("TB ARM 判据用端口 led_n[2]", "led_n[2] !== 1'b0" in tb)
check("TB 代码段未引用内部信号 dut.start（避免综合改名）", "dut.start" not in tb_code,
      "" if "dut.start" not in tb_code else "← 改用 led_n[2] 等端口判据")

# 6.4 时钟周期：TB 半周期 #10000ps -> 20ns -> 50 MHz
check("TB 时钟 #10000ps 半周期 = 50 MHz", "#10000 clk_50m" in tb)

# 6.5 模块名在三个文件里一致
mod = "tb_saif_board_v4"
check(f"TB 模块名 = {mod}", f"module {mod}" in tb)
check(f"run_saif_v4.tcl 里 get_objects 路径 = /{mod}/dut/*", f"/{mod}/dut/*" in run)
check(f"report tcl 里 -strip_path = {{{mod}/dut}}", f"{{-strip_path}} {mod}/dut" in rep
      or f"strip_path {{{mod}/dut}}" in rep)

# 6.6 TB 单次解码窗口等待上限（ce4 约 100~120 拍，留足余量）
m_win = re.search(r"led_n\[0\]\s*!==\s*1'b0\s*&&\s*guard\s*<\s*(\d+)", tb)
win_lim = int(m_win.group(1)) if m_win else -1
check(f"TB 解码等待上限 {win_lim} 拍 >= 600", win_lim >= 600,
      "" if win_lim >= 600 else "← 留够余量，否则会误报 FAIL timeout")

# 6.7 步骤 1 产物是否存在（首次跑之前应为无）
hier = HERE / "saif_hier_v4.vh"
print(f"  [提示] 步骤 1 产物 saif_hier_v4.vh：{'已存在（可重跑）' if hier.exists() else '尚未生成（先跑步骤 1）'}")

print("\n" + "=" * 74)
if ok:
    print(" 预检通过 —— 可以运行： sim_v4\\saif\\run_saif_v4_all.bat        (默认 ce4)")
    print(" 换档运行：          sim_v4\\saif\\run_saif_v4_all.bat ce2")
else:
    print(" 预检未通过 —— 先补齐上面标 [缺失] 的项")
print("=" * 74)
sys.exit(0 if ok else 1)
