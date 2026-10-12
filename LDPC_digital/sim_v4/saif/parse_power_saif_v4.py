#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
v4 SAIF 功耗报告解析 + 三方对照

用法（在 LDPC_digital 下）：
    python sim_v4\\saif\\parse_power_saif_v4.py            # 默认档位 ce4
    python sim_v4\\saif\\parse_power_saif_v4.py clk36

对照三列：
    A) v4 + SAIF   ← 本次刚跑出来的（真实翻转率反标，可引用）
    B) v4 无 SAIF  ← 实现工程自带的矢量无关估算（默认翻转率，只可做趋势）
    C) v1 + SAIF   ← 仓库里 sim/ldpc_board_top_power_saif.rpt（v1 旧设计，LUT 16512，非 v3）

只用标准库。
"""
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
DIGITAL = HERE.parent.parent

TIERS = {
    "ce4":   ("vivado_xc7a35t_v4_ce4",    "ldpc_a35t_v4_ce4",    "ce4"),
    "ce2":   ("vivado_xc7a35t_v4_ce2",    "ldpc_a35t_v4_ce2",    "ce2"),
    "ce1":   ("vivado_xc7a35t_v4_ce1",    "ldpc_a35t_v4_ce1",    "ce1"),
    "clk36": ("vivado_xc7a35t_v4_clk36.0", "ldpc_a35t_v4_clk36.0", "clk36.0"),
}


def grab(text, pattern, group=1):
    m = re.search(pattern, text, re.M)
    return m.group(group).strip() if m else "—"


def parse(path):
    """从一个 report_power 文本里抓关键字段，返回 dict；文件不存在返回 None。"""
    p = Path(path)
    if not p.exists():
        return None
    t = p.read_text(encoding="utf-8", errors="ignore")
    d = {}

    d["total"]  = grab(t, r"\|\s*Total On-Chip Power \(W\)\s*\|\s*([\d.]+|<[\d.]+)\s*\|")
    d["dyn"]    = grab(t, r"\|\s*Dynamic \(W\)\s*\|\s*([\d.]+|<[\d.]+)\s*\|")
    d["static"] = grab(t, r"\|\s*Device Static \(W\)\s*\|\s*([\d.]+|<[\d.]+)\s*\|")
    d["conf"]   = grab(t, r"\|\s*Overall confidence level\s*\|\s*(\w+)\s*\|")

    saf = grab(t, r"\|\s*Simulation Activity File\s*\|\s*(.*?)\s*\|")
    d["saif"] = "无（矢量无关估算）" if saf in ("---", "") else Path(saf).name
    d["matched"] = grab(t, r"\|\s*Design Nets Matched\s*\|\s*(.*?)\s*\|")

    # On-Chip 明细
    d["clocks"]  = grab(t, r"^\|\s*Clocks\s*\|\s*([\d.]+|<[\d.]+)\s*\|")
    d["logic"]   = grab(t, r"^\|\s*Slice Logic\s*\|\s*([\d.]+|<[\d.]+)\s*\|")
    d["lut"]     = grab(t, r"^\|\s*LUT as Logic\s*\|\s*([\d.]+|<[\d.]+)\s*\|\s*(\d+)\s*\|", 1)
    d["lut_cnt"] = grab(t, r"^\|\s*LUT as Logic\s*\|\s*([\d.]+|<[\d.]+)\s*\|\s*(\d+)\s*\|", 2)
    d["reg"]     = grab(t, r"^\|\s*Register\s*\|\s*([\d.]+|<[\d.]+)\s*\|\s*(\d+)\s*\|", 1)
    d["reg_cnt"] = grab(t, r"^\|\s*Register\s*\|\s*([\d.]+|<[\d.]+)\s*\|\s*(\d+)\s*\|", 2)
    d["signals"] = grab(t, r"^\|\s*Signals\s*\|\s*([\d.]+|<[\d.]+)\s*\|")

    # 分层次
    for key, name in (("h_core", "u_core"), ("h_mvm", "u_mvm"), ("h_dec", "u_dec")):
        d[key] = grab(t, r"^\|\s*" + name + r"\s*\|\s*([\d.]+|<[\d.]+)\s*\|")

    return d


def main():
    tier = sys.argv[1] if len(sys.argv) > 1 else "ce4"
    if tier not in TIERS:
        print("档位必须是 ce4 / ce2 / ce1 / clk36")
        return 1
    proj, run, tag = TIERS[tier]

    src_new  = HERE / f"ldpc_board_top_v4_power_saif_{tier}.rpt"
    src_nosaf = DIGITAL / proj / f"timing_power_{tag}_power.rpt"
    src_v3   = DIGITAL / "sim" / "ldpc_board_top_power_saif.rpt"

    A = parse(src_new)
    B = parse(src_nosaf)
    C = parse(src_v3)

    if A is None:
        print(f"[缺] 还没有本次 SAIF 报告：{src_new}")
        print("     先运行： sim_v4\\saif\\run_saif_v4_all.bat" + (f" {tier}" if tier != "ce4" else ""))
        return 1

    cols = [("A) v4 + SAIF", A), ("B) v4 无 SAIF", B), ("C) v1 + SAIF", C)]
    rows = [
        ("活动率来源", "saif"),
        ("网表匹配", "matched"),
        ("置信度", "conf"),
        ("动态功耗 (W)", "dyn"),
        ("  时钟树 Clocks", "clocks"),
        ("  Slice Logic", "logic"),
        ("    其中 LUT", "lut"),
        ("    Register", "reg"),
        ("  Signals", "signals"),
        ("静态功耗 (W)", "static"),
        ("总功耗 (W)", "total"),
        ("--- 分层次 ---", None),
        ("u_core (W)", "h_core"),
        ("u_mvm (W)", "h_mvm"),
        ("u_dec (W)", "h_dec"),
    ]

    namew = 18
    print("=" * 96)
    print(f" v4 SAIF 三方对照   档位 = {tier}")
    print("=" * 96)
    print(f"{'':<{namew}}" + "".join(f"{c[0]:>24}" for c in cols))
    print("-" * 96)
    for label, key in rows:
        if key is None:
            print(f"{label:<{namew}}")
            continue
        line = f"{label:<{namew}}"
        for _, d in cols:
            v = d.get(key, "—") if d else "（文件不存在）"
            line += f"{v:>24}"
        print(line)
    print("-" * 96)

    # LUT/FF 计数行（单独一行更易读）
    line = f"{'  LUT 个数':<{namew}}"
    for _, d in cols:
        line += f"{(d.get('lut_cnt', '—') if d else '—'):>24}"
    print(line)
    line = f"{'  FF 个数':<{namew}}"
    for _, d in cols:
        line += f"{(d.get('reg_cnt', '—') if d else '—'):>24}"
    print(line)

    print()
    print("读法提示：")
    print("  · A 与 B 的差异 = 默认翻转率估算的误差倍数（v4 上曾出现 <0.001 vs 0.019，约 18x）")
    print("  · A 与 C 才是可引用的「真实活动率」跨版本对比（C 列是 v1 设计，LUT 16512 = v4 的 3 倍多，非同代对比）")
    print("  · 若 A 的网表匹配 <100% 或置信度不是 High，先别引用，回头查 read_saif 的 strip_path")
    return 0


if __name__ == "__main__":
    sys.exit(main())
