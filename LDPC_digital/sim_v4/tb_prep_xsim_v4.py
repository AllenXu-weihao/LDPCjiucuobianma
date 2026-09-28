# -*- coding: utf-8 -*-
"""tb_prep_xsim_v4.py — 为 rtl_version4 生成 XSim 输入数据与逐迭代金标期望。

为什么可以直接复用 v3 的金标:
  v4 相对 v3 只改了「时钟结构」与「握手时序」——拆掉 MMCM 改用 clock enable,
  并把 S_DONE 改成直接接受下一帧。数据通路 (W=6 Q4.1、饱和 MVM、Min-Sum)
  一字未改, 所以金标模型 (sim_v3/v3_verify_bitwidth.py 里的 decode_q) 完全适用。
  换言之: 本脚本的期望值就是"v4 RTL 应该逐位等于的东西"。

用法 (cwd 任意):
    python tb_prep_xsim_v4.py

输入: sim_v3/tb_vectors_v3.csv         (20 帧, 每行 38 个 Q8.8 整数 LLR)
输出:
  sim_v4/tb_frame_data.vh              — 帧数据内嵌进 TB (228bit/帧 Q4.1 打包)
  sim_v4/tb_golden_xsim.csv            — 逐迭代金标期望 (120 行 x 41 字段)

之后流程:
  1) vivado -mode batch -source fpga/create_vivado_2018.3_v4_sim.tcl   (手动跑 XSim)
  2) python sim_v4/tb_check_xsim_v4.py                                 (双重比对)
"""
import csv
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent           # sim_v4
DIGITAL = HERE.parent                            # LDPC_digital
V3_DIR = DIGITAL / "sim_v3"
sys.path.insert(0, str(V3_DIR))

from v3_verify_bitwidth import H, N, decode_q, q88_to_q   # noqa: E402

W = 6
N_ITER = 6


def load_tb_frames():
    """从 v3 的测试矢量里取出输入帧 (V 开头行; E 行是旧版粗粒度期望, 弃用)。"""
    frames = []
    for line in (V3_DIR / "tb_vectors_v3.csv").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split(",")
        if not parts[0].startswith("V"):
            continue
        vals = [int(x) for x in parts[1:]]
        assert len(vals) == N, f"{parts[0]} 应有 {N} 个值, 实际 {len(vals)}"
        frames.append(vals)
    return np.asarray(frames, dtype=np.int64)


def main():
    lch_q88 = load_tb_frames()
    n = lch_q88.shape[0]
    lch_q = q88_to_q(lch_q88, W)                 # (n,38) Q4.1 stored 整数
    res = decode_q(lch_q88, w=W, iterations=N_ITER, keep_trace=True)

    # ---------- 1) tb_frame_data.vh: 帧数据内嵌 (避免仿真时的文件路径问题) ----------
    lines = [
        "// 自动生成: python tb_prep_xsim_v4.py —— 请勿手改",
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
    (HERE / "tb_frame_data.vh").write_text("\n".join(lines) + "\n", encoding="utf-8")

    # ---------- 2) tb_golden_xsim.csv: 逐迭代金标期望 ----------
    with open(HERE / "tb_golden_xsim.csv", "w", newline="", encoding="utf-8") as fh:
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
    print(f"[prep] 写出 {HERE / 'tb_frame_data.vh'}")
    print(f"[prep] 写出 {HERE / 'tb_golden_xsim.csv'}")
    print("[next] vivado -mode batch -source fpga/create_vivado_2018.3_v4_sim.tcl")
    print("[next] python sim_v4/tb_check_xsim_v4.py")


if __name__ == "__main__":
    main()
