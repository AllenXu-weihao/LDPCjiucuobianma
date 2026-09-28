# -*- coding: utf-8 -*-
"""tb_check_xsim_v4.py — rtl_version4 仿真结果的双重逐位比对 (证明 4a / 4b)。

用法 (XSim 跑完后):
    python tb_check_xsim_v4.py
    python tb_check_xsim_v4.py path/to/xsim_results_v4.csv   (可显式指定)

比对口径 (frame, iter) 对齐, 逐字段必须完全相等:
  p0..p37  posterior_flat 38 个 Q4.1 stored 值 (W=6 有符号, 实际值 = 该值/2)
  hard     hard_bits 38bit 无符号整数 (bit i = 变量 i)
  syn      syndrome_bits 13bit 无符号整数 (bit c = 校验式 c)
  synw     syndrome_weight

两个判定:
  证明4a  pass0 (ce 每拍)      == tb_golden_xsim.csv (Python Q4.1 定点金标)
          => 位宽管理 (饱和、无截断) 不影响校验/纠错功能
  证明4b  pass1 (ce 每4拍门控) == pass0 (逐位相同)
          => clock enable 节拍只改时间不改数据 (v4 拆 MMCM 无功能副作用)
"""
import sys
from pathlib import Path

SIM = Path(__file__).resolve().parent          # sim_v4
DIGITAL = SIM.parent
GOLDEN = SIM / "tb_golden_xsim.csv"


def load_v4(path):
    """读 v4 结果 -> {(pass, frame, iter): [38 posterior, hard, syn, synw]}。"""
    rows = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        parts = line.strip().split(",")
        if len(parts) < 6 or not parts[0].lstrip("-").isdigit():
            continue
        if len(parts) < 43:
            continue                            # 跳过表头/半截行
        key = (int(parts[0]), int(parts[1]), int(parts[2]))
        rows[key] = [int(x) for x in parts[3:]]
    return rows


def load_golden(path):
    """读金标 -> {(frame, iter): [38 posterior, hard, syn, synw]}。"""
    rows = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        parts = line.strip().split(",")
        if len(parts) < 6 or not parts[0].lstrip("-").isdigit():
            continue
        rows[(int(parts[0]), int(parts[1]))] = [int(x) for x in parts[2:]]
    return rows


def find_result(argv):
    if len(argv) > 1:
        return Path(argv[1])
    cand = SIM / "xsim_results_v4.csv"
    if cand.exists():
        return cand
    proj = DIGITAL / "vivado_xc7a35t_v4_sim"
    if proj.exists():
        for p in proj.rglob("xsim_results_v4.csv"):
            return p
    return cand


def diff_detail(g, r):
    return [(i, g[i], r[i]) for i in range(min(len(g), len(r))) if g[i] != r[i]]


def compare(label, ref, got, ref_name, got_name):
    """逐行逐字段比对, 返回 (是否全等, 统计字符串)。"""
    keys = sorted(set(ref) & set(got))
    missing = sorted(set(ref) - set(got))
    n_post = n_hard = n_syn = n_bad = 0
    first = None
    for k in keys:
        g, r = ref[k], got[k]
        if g[:38] != r[:38]:
            n_post += 1
        if g[38] != r[38]:
            n_hard += 1
        if g[39:41] != r[39:41]:
            n_syn += 1
        if g != r:
            n_bad += 1
            if first is None:
                first = (k, diff_detail(g, r)[:6])
    ok = (not missing) and n_bad == 0 and len(keys) == len(ref) == len(got)
    print(f"\n[{label}] {ref_name}  vs  {got_name}")
    print(f"  比对行数 {len(keys)} (参考 {len(ref)} 行 / 结果 {len(got)} 行)")
    if missing:
        print(f"  [缺行] {len(missing)} 个, 例如 {missing[:4]}")
    print(f"  posterior 不一致: {n_post}   hard_bits 不一致: {n_hard}   "
          f"syndrome 不一致: {n_syn}   整行不一致: {n_bad}")
    if first:
        print(f"  首个不一致 {first[0]}: {first[1]}")
    print("  => " + ("[PASS] 逐位一致" if ok else "[FAIL] 存在差异"))
    return ok


def main():
    if not GOLDEN.exists():
        print("[FAIL] 找不到金标, 请先运行: python sim_v4/tb_prep_xsim_v4.py")
        sys.exit(2)
    path = find_result(sys.argv)
    if not path.exists():
        print("[FAIL] 找不到 XSim 输出 xsim_results_v4.csv")
        print("       请先运行: vivado -mode batch -source "
              "fpga/create_vivado_2018.3_v4_sim.tcl")
        sys.exit(2)

    v4 = load_v4(path)
    gold = load_golden(GOLDEN)
    if not v4:
        print(f"[FAIL] {path} 解析出 0 行 (格式不符?)")
        sys.exit(1)

    p0 = {k[1:]: v for k, v in v4.items() if k[0] == 0}
    p1 = {k[1:]: v for k, v in v4.items() if k[0] == 1}
    print(f"[info] 金标 {len(gold)} 行 | pass0 {len(p0)} 行 | pass1 {len(p1)} 行")
    print(f"[info] 结果文件: {path}")

    ok_a = compare("证明4a 位宽", gold, p0,
                   "Python Q4.1 金标", "RTL v4 (ce 每拍)")
    ok_b = compare("证明4b 节拍", p0, p1,
                   "RTL v4 (ce 每拍)", "RTL v4 (ce 每4拍)")

    print("\n" + "=" * 64)
    if ok_a and ok_b:
        print("[PASS] v4 双重验证通过:")
        print("  4a) rtl_version4 与 Python Q4.1 金标逐位等价 "
              f"({len(gold)} 行 x 41 字段)")
        print("       => 位宽管理 (W=6 饱和, 无截断) 不影响校验/纠错功能")
        print("  4b) ce 每4拍门控 与 ce 每拍 输出逐位相同")
        print("       => clock enable 节拍只改时间, 不改数据 (拆 MMCM 无副作用)")
        print("  结合证明1/2/3 (浮点基准 + 量化代价 + 校验存活) => v4 证据链闭环。")
        sys.exit(0)
    print("[FAIL] 至少一项未通过, 见上方明细。")
    sys.exit(1)


if __name__ == "__main__":
    main()
