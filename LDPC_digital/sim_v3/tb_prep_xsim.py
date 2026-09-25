# -*- coding: utf-8 -*-
"""tb_prep_xsim.py — 生成 XSim 逐位等价 testbench 的输入数据与金标期望。

用法 (cwd 任意):
    python tb_prep_xsim.py

输入: sim_v3/tb_vectors_v3.csv
      (由 v3_verify_bitwidth.export_tb_vectors 生成, 每行 V<i>,38个Q8.8整数)

输出:
  sim_v3/tb_frame_data.vh   — 内嵌帧数据 (Q8.8→Q4.1 打包, 228bit/帧) + 取数函数
  sim_v3/tb_golden_xsim.csv — 逐迭代金标期望 (Q4.1 模型, 与 rtl_version3 逐位等价)

之后流程:
  1) vivado -mode batch -source fpga/create_vivado_2018.3_v3_sim.tcl   (手动跑 XSim)
  2) python tb_check_xsim.py                                          (RTL vs 金标比对)
"""
import csv
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from v3_verify_bitwidth import DIGITAL, H, N, decode_q, q88_to_q  # noqa: E402

SIM = DIGITAL / "sim_v3"
W = 6
N_ITER = 6


def load_tb_frames():
    """从 tb_vectors_v3.csv 提取输入帧 (跳过注释行和旧版 E 期望行)。"""
    frames = []
    for line in (SIM / "tb_vectors_v3.csv").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split(",")
        if not parts[0].startswith("V"):
            continue                      # E 行是旧版粗粒度期望, 弃用
        vals = [int(x) for x in parts[1:]]
        assert len(vals) == N, f"{parts[0]} 应有 {N} 个值, 实际 {len(vals)}"
        frames.append(vals)
    return np.asarray(frames, dtype=np.int64)


def main():
    lch_q88 = load_tb_frames()
    n = lch_q88.shape[0]
    lch_q = q88_to_q(lch_q88, W)          # (n,38) Q4.1 stored 单位
    res = decode_q(lch_q88, w=W, iterations=N_ITER, keep_trace=True)

    # ---------- 1) tb_frame_data.vh: 帧数据内嵌进 testbench ----------
    # 打包与 RTL 一致: lch_flat[i*W +: W] = q[i] 的 6bit 二补码
    lines = [
        "// 自动生成: python tb_prep_xsim.py —— 请勿手改",
        f"// 共 {n} 帧, 每帧 38x{W}=228 bit Q4.1 (二补码, 变量 i 占 bit[{W}*i+:{W}])",
        f"localparam integer TB_N_FRAMES = {n};",
        "",
        "function [227:0] tb_frame_data;",
        "    input integer f;",
        "    begin",
        "        case (f)",
    ]
    for i in range(n):
        val = 0
        for v in range(N):
            val |= (int(lch_q[i, v]) & 0x3F) << (W * v)
        lines.append(f"            {i}: tb_frame_data = 228'h{val:057x};")
    lines += [
        "            default: tb_frame_data = 228'h0;",
        "        endcase",
        "    end",
        "endfunction",
    ]
    (SIM / "tb_frame_data.vh").write_text("\n".join(lines) + "\n", encoding="utf-8")

    # ---------- 2) tb_golden_xsim.csv: 逐迭代金标期望 ----------
    with open(SIM / "tb_golden_xsim.csv", "w", newline="", encoding="utf-8") as fh:
        wr = csv.writer(fh)
        wr.writerow(["frame", "iter"] + [f"p{v}" for v in range(N)]
                    + ["hard", "syn", "synw"])
        for i in range(n):
            for t in res["trace"]:
                hard_row = np.asarray(t["hard"][i], dtype=np.int64)
                hard_int = sum(int(b) << v for v, b in enumerate(hard_row))
                syn_vec = (hard_row @ H.T) % 2      # 13 个校验式伴随位
                syn_int = sum(int(b) << c for c, b in enumerate(syn_vec))
                assert int(syn_vec.sum()) == int(t["syndrome"][i]), \
                    f"伴随式重量与 trace 不符: 帧 {i} 迭代 {t['iteration']}"
                wr.writerow([i, t["iteration"]]
                            + [int(x) for x in t["posterior"][i]]
                            + [hard_int, syn_int, int(syn_vec.sum())])

    print(f"[prep] {n} 帧 x {N_ITER} 迭代 = {n * N_ITER} 行期望")
    print(f"[prep] 写出 {SIM / 'tb_frame_data.vh'}")
    print(f"[prep] 写出 {SIM / 'tb_golden_xsim.csv'}")
    print("[next] vivado -mode batch -source fpga/create_vivado_2018.3_v3_sim.tcl")
    print("[next] python tb_check_xsim.py")


if __name__ == "__main__":
    main()
