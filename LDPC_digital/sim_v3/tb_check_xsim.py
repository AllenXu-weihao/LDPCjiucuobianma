# -*- coding: utf-8 -*-
"""tb_check_xsim.py — XSim 行为仿真结果 vs Python Q4.1 金标 逐位比对。

用法 (XSim 跑完后):
    python tb_check_xsim.py
    python tb_check_xsim.py path/to/xsim_results.csv   (默认先找 sim_v3/,
     再找 vivado_xc7a35t_v3_sim/*.sim/sim_1/behav/xsim/)

比对口径 (frame, iter) 对齐, 逐字段必须完全相等:
  p0..p37  posterior_flat 38 个 Q4.1 stored 值 (W=6 有符号)
  hard     hard_bits 38bit 无符号整数 (bit i = 变量 i)
  syn      syndrome_bits 13bit 无符号整数 (bit c = 校验式 c)
  synw     syndrome_weight

全部相等 => PASS (rtl_version3 与 Python 金标逐位等价, 位宽验证闭环)
"""
import csv
import sys
from pathlib import Path

SIM = Path(__file__).resolve().parent
DIGITAL = SIM.parent
GOLDEN = SIM / "tb_golden_xsim.csv"


def load_rows(path):
    """读 CSV -> {(frame, iter): [38个posterior, hard, syn, synw]} (全部 int)。"""
    rows = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            parts = line.strip().split(",")
            if len(parts) < 5 or not parts[0].lstrip("-").isdigit():
                continue                          # 跳过表头/注释
            key = (int(parts[0]), int(parts[1]))
            rows[key] = [int(x) for x in parts[2:]]
    return rows


def find_result_file(argv):
    if len(argv) > 1:
        return Path(argv[1])
    cand = SIM / "xsim_results.csv"
    if cand.exists():
        return cand
    sim_proj = DIGITAL / "vivado_xc7a35t_v3_sim"
    if sim_proj.exists():
        for p in sim_proj.rglob("xsim_results.csv"):
            return p
    return cand


def main():
    if not GOLDEN.exists():
        print("[FAIL] 找不到金标, 请先运行: python tb_prep_xsim.py")
        sys.exit(2)
    result_path = find_result_file(sys.argv)
    if not result_path.exists():
        print("[FAIL] 找不到 XSim 输出 xsim_results.csv")
        print("       请先运行: vivado -mode batch -source "
              "fpga/create_vivado_2018.3_v3_sim.tcl")
        sys.exit(2)

    gold = load_rows(GOLDEN)
    rtl = load_rows(result_path)
    print(f"[info] 金标 {GOLDEN.name}: {len(gold)} 行")
    print(f"[info] XSim {result_path.name}: {len(rtl)} 行 ({result_path})")

    missing = sorted(set(gold) - set(rtl))
    extra = sorted(set(rtl) - set(gold))
    if missing:
        print(f"[FAIL] XSim 缺行 {len(missing)} 个, 例如: {missing[:5]}")
    if extra:
        print(f"[WARN] XSim 多出行 {len(extra)} 个, 例如: {extra[:5]}")

    n_post_bad = n_hard_bad = n_syn_bad = 0
    bad_keys = []
    for key in sorted(set(gold) & set(rtl)):
        g, r = gold[key], rtl[key]
        if len(g) != len(r):
            print(f"[FAIL] {key} 字段数不同: 金标 {len(g)} vs XSim {len(r)}")
            sys.exit(1)
        if g[:38] != r[:38]:
            n_post_bad += 1
        if g[38] != r[38]:
            n_hard_bad += 1
        if g[39:41] != r[39:41]:
            n_syn_bad += 1
        if g != r:
            bad_keys.append(key)

    total = len(set(gold) & set(rtl))
    print("-" * 60)
    print(f"比对迭代行: {total}  (应 = 帧数 x 6)")
    print(f"posterior 不一致行: {n_post_bad}")
    print(f"hard_bits 不一致行: {n_hard_bad}")
    print(f"syndrome 不一致行:  {n_syn_bad}")

    if total == len(gold) and not bad_keys:
        print("\n[PASS] rtl_version3 与 Python Q4.1 金标逐位等价 "
              f"({total} 行 x {41} 字段全一致)")
        print("       位宽管理不影响校验/纠错功能 —— XSim 证据闭环。")
        sys.exit(0)
    else:
        print(f"\n[FAIL] 有 {len(bad_keys)} 行不一致, 例如: {bad_keys[:5]}")
        if bad_keys:
            k = bad_keys[0]
            g, r = gold[k], rtl[k]
            diff = [(i, g[i], r[i]) for i in range(len(g)) if g[i] != r[i]]
            print(f"  首个不一致 {k}: {diff[:8]}")
        sys.exit(1)


if __name__ == "__main__":
    main()
