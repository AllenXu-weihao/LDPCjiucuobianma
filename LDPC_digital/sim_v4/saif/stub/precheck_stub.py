#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
MVM-stub 差值实验 —— 前置条件预检（跑 Vivado 之前自查）

用法：
    C:\\Users\\123\\AppData\\Local\\Programs\\Python\\Python312\\python.exe sim_v4\\saif\\stub\\precheck_stub.py

检查内容：
  [1] Vivado 命令行工具
  [2] 本目录流程脚本齐全
  [3] stub RTL 与真版 ldpc_mvm.v 端口逐项一致（差值实验的公平性前提）
  [4] stub RTL 里确实没有加法器/饱和逻辑（否则差值就没意义了）
  [5] 真版 SAIF 报告存在（差值实验的对照基准）
  [6] stub 工程 routed.dcp 是否已生成（首次跑之前应为"尚无"）
  [7] bat 纯 ASCII（Windows cmd 按 GBK 解码，非 ASCII 会搅乱解析）
  [8] TB ↔ tcl 交叉一致性

只用标准库。
"""
import os
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent            # .../LDPC_digital/sim_v4/saif/stub
SAIF_DIR = HERE.parent                            # .../LDPC_digital/sim_v4/saif
DIGITAL = SAIF_DIR.parent.parent                  # .../LDPC_digital
VIVADO_BIN = Path(r"E:\Vivado_2018.3\Vivado\2018.3\bin")
GLBL = Path(r"E:\Vivado_2018.3\Vivado\2018.3\data\verilog\src\glbl.v")

TIERS = ("ce4", "ce2", "ce1", "clk36")

ok = True


def check(label, cond, detail=""):
    global ok
    if not cond:
        ok = False
    print(f"  [{'OK  ' if cond else '缺失'}] {label}" + (f"   {detail}" if detail else ""))
    return cond


def info(label, detail=""):
    print(f"  [提示] {label}" + (f"   {detail}" if detail else ""))


print("=" * 76)
print(" MVM-stub 能耗差值实验 · 前置条件预检")
print("=" * 76)

print("\n[1] Vivado 命令行工具")
for tool in ("vivado.bat", "xvlog.bat", "xelab.bat", "xsim.bat"):
    check(tool, (VIVADO_BIN / tool).exists(), str(VIVADO_BIN / tool))
check("glbl.v", GLBL.exists(), str(GLBL))

print("\n[2] 本目录流程脚本")
for f in ("export_funcsim_stub.tcl", "run_saif_stub.tcl", "report_power_saif_stub.tcl",
          "run_saif_stub_all.bat", "tb_saif_board_v4.v"):
    check(f, (HERE / f).exists())

print("\n[3] stub RTL ↔ 真版 ldpc_mvm.v 端口逐项比对")
stub_rtl = DIGITAL / "rtl_version4_stub" / "ldpc_mvm.v"
real_rtl = DIGITAL / "rtl_version4" / "ldpc_mvm.v"
stub_txt = stub_rtl.read_text(encoding="utf-8", errors="ignore") if stub_rtl.exists() else ""
real_txt = real_rtl.read_text(encoding="utf-8", errors="ignore") if real_rtl.exists() else ""


def grab_ports(txt):
    """抓出 (方向, 位宽, 名) 三元组列表"""
    found = []
    for m in re.finditer(r"\b(input|output|inout)\s+(?:wire|reg)\s*(\[[^\]]*\])?\s*([A-Za-z_]\w*)", txt):
        width = (m.group(2) or "").replace(" ", "")
        found.append((m.group(1), width, m.group(3)))
    return found


rp, sp = grab_ports(real_txt), grab_ports(stub_txt)
check("真版 RTL 存在", real_rtl.exists(), str(real_rtl))
check("stub RTL 存在", stub_rtl.exists(), str(stub_rtl))
if rp and sp:
    same = rp == sp
    check(f"端口列表逐项一致（{len(rp)} 个）", same)
    if not same:
        print(f"        真版: {rp}")
        print(f"        stub: {sp}")
    # 模块名与参数也要一样，否则实例化接不上
    check("模块名都是 ldpc_mvm",
          bool(re.search(r"module\s+ldpc_mvm\b", real_txt)) and bool(re.search(r"module\s+ldpc_mvm\b", stub_txt)))
    check("参数都是 W = 6",
          len(re.findall(r"parameter\s+integer\s+W\s*=\s*6", real_txt)) == 1
          and len(re.findall(r"parameter\s+integer\s+W\s*=\s*6", stub_txt)) == 1)

print("\n[4] stub 里确实没有运算逻辑（差值实验的成立条件）")


def code_only(txt):
    """去掉注释行，只留代码（注释里提到 sat_clip 只为说明，不算违规）"""
    lines = []
    for l in txt.splitlines():
        s = l.strip()
        if s.startswith("//") or s.startswith("*") or s.startswith("/*"):
            continue
        lines.append(l)
    return "\n".join(lines)


stub_code = code_only(stub_txt)
real_code = code_only(real_txt)
check("stub 代码段不含 sat_clip（注释提及不算）", "sat_clip" not in stub_code)
check("stub 代码段不含 ACC_W（累加器宽度）", "ACC_W" not in stub_code)
adder_ops = re.findall(r"\$signed\s*\([^)]*\)\s*\+", stub_code)
check("stub 代码段没有 $signed(...) + ... 形式的加法", len(adder_ops) == 0,
      f"命中 {len(adder_ops)} 处" if adder_ops else "")
# 真版里应当有：A2 154 + A5 95 = 249 —— 这条同时是对「249 个加法器」的机读物证
real_ops = re.findall(r"\$signed\s*\([^)]*\)\s*\+", real_code)
check(f"真版加法条数（对照，应 249 = A2 154 + A5 95）", len(real_ops) == 249,
      f"实测命中 {len(real_ops)} 处")
check("真版有 sat_clip 调用（饱和逻辑存在）", "sat_clip" in real_code)

print("\n[5] 真版 SAIF 报告（差值实验的对照基准）")
for tier in ("ce4", "clk36"):
    p = SAIF_DIR / f"ldpc_board_top_v4_power_saif_{tier}.rpt"
    mark = "OK  " if p.exists() else ("缺失" if tier == "ce4" else "可选")
    if tier == "ce4" and not p.exists():
        ok = False
    print(f"  [{mark}] 真版 {tier}: {p.name}")

print("\n[6] stub 工程实现后检查点")
for tier in TIERS:
    dcp = (DIGITAL / f"vivado_xc7a35t_v4_stub_{tier}" /
           f"ldpc_a35t_v4_stub_{tier}.runs" / "impl_1" / "ldpc_board_top_routed.dcp")
    if dcp.exists():
        info(f"stub {tier}: 已生成 {dcp.stat().st_size/1e6:.1f} MB")
    else:
        info(f"stub {tier}: 尚未生成（需先跑 create_vivado_2018.3_v4_stub.tcl）")

print("\n[7] bat 纯 ASCII（cmd 按 GBK 解码，非 ASCII 会搅乱解析）")
for bat in sorted(HERE.glob("*.bat")):
    data = bat.read_bytes()
    bad = [b for b in data if b > 0x7F]
    check(f"{bat.name} 纯 ASCII", not bad, f"含 {len(bad)} 个非 ASCII 字节" if bad else "")

print("\n[8] TB ↔ tcl 交叉一致性")
tb = (HERE / "tb_saif_board_v4.v").read_text(encoding="utf-8", errors="ignore")
run = (HERE / "run_saif_stub.tcl").read_text(encoding="utf-8", errors="ignore")
rep = (HERE / "report_power_saif_stub.tcl").read_text(encoding="utf-8", errors="ignore")
exp = (HERE / "export_funcsim_stub.tcl").read_text(encoding="utf-8", errors="ignore")
check("TB 模块名 = tb_saif_board_v4", "module tb_saif_board_v4" in tb)
check("run tcl 的 get_objects 路径 = /tb_saif_board_v4/dut/*", "/tb_saif_board_v4/dut/*" in run)
check("report tcl 的 -strip_path = {tb_saif_board_v4/dut}", "{tb_saif_board_v4/dut}" in rep)
check("export tcl 指向 stub 工程目录", "vivado_xc7a35t_v4_stub_" in exp)
check("report tcl 指向 stub 工程目录", "vivado_xc7a35t_v4_stub_" in rep)
check("run tcl 的 SAIF 落盘在本目录（不覆盖真版）",
      "sim_v4/saif/stub" in run and "ldpc_decode_v4_stub.saif" in run)
check("TB 用端口 led_n[2] 做 ARM 判据（不引用内部信号）", "led_n[2] !== 1'b0" in tb)
check("TB force 值 23'd4000000", "23'd4000000" in tb)
check("TB 时钟 #10000ps = 50 MHz", "#10000 clk_50m" in tb)

print("\n[9] 产物目录可写")
check("sim_v4/saif/stub 可写", os.access(HERE, os.W_OK), str(HERE))

print("\n" + "=" * 76)
if ok:
    print(" 预检通过 —— 顺序：")
    print("   1) 建 stub 工程： vivado -mode batch -source fpga\\create_vivado_2018.3_v4_stub.tcl -tclargs ce4")
    print("   2) 跑差值 SAIF： sim_v4\\saif\\stub\\run_saif_stub_all.bat ce4")
    print("   3) 出对照结论： python sim_v4\\saif\\stub\\compare_mvm_cost.py ce4")
else:
    print(" 预检未通过 —— 先补齐上面标 [缺失] 的项")
print("=" * 76)
sys.exit(0 if ok else 1)
