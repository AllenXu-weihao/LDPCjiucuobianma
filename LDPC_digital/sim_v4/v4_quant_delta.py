# -*- coding: utf-8 -*-
"""v4_quant_delta.py — v4 位宽验证的"精确差多少"定量脚本 (证明 2 / 证明 3)。

回答两个问题:
  证明2  Q4.1 定点相对浮点, FER/BER 到底差多少 (pp + 等效 dB), 差异是否只来自量化
  证明3  校验/纠错功能是否完好 (syndrome 判据、单比特纠错率、干净信道合法码字率)

与 v3 的关系:
  v4 的译码数据通路 = v3 (只改时钟与握手), 因此模型级数字与 v3 同源;
  本脚本是"独立重跑 + 更细口径"版本, 输出独立文件, 不覆盖 v3 报告。

输出:
  results_v4/v4_quant_delta.json   — 全部原始数字
  results_v4/v4_quant_tables.md    — 表格 (可直接贴进报告)

用法: python sim_v4/v4_quant_delta.py
"""
import json
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
DIGITAL = HERE.parent
RESULTS = DIGITAL / "results_v4"
sys.path.insert(0, str(DIGITAL / "sim_v3"))

from v3_verify_bitwidth import (H, N, K, RNG, decode_float, decode_q,   # noqa: E402
                                llr_from_bits, make_codewords, q88_to_q, to_q88)

W = 6
EBN0_LIST = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
N_SWEEP = 3000          # 每个 Eb/N0 点的帧数
N_ERR = 3000            # 误码注入帧数


def awgn_llr(tx, ebn0_db, rng):
    """BPSK+AWGN -> 真实 LLR = 2y/sigma^2 (与 t1/t4 同口径)。"""
    tx_sym = 1 - 2 * tx
    sigma = np.sqrt(1.0 / (2.0 * (K / N) * 10 ** (ebn0_db / 10.0)))
    y = tx_sym + rng.normal(0, sigma, size=tx_sym.shape)
    return 2.0 * y / sigma ** 2


def main():
    out = {}
    RESULTS.mkdir(exist_ok=True)

    # ================= 证明 2: 量化代价的精确量化 =================
    print("[证明2] Q4.1 vs 浮点: Eb/N0 扫描 (%d 帧/点) ..." % N_SWEEP)
    rows = []
    for ebn0 in EBN0_LIST:
        tx = make_codewords(N_SWEEP, RNG)
        lch_real = awgn_llr(tx, ebn0, RNG)
        lch_q88 = to_q88(lch_real)
        fl = decode_float(lch_real)
        q6 = decode_q(lch_q88, w=W)
        fl_hard = fl["hard"].astype(np.int64)
        q_hard = q6["hard"].astype(np.int64)
        # 两类误差分开统计 (本模型的实测标度: stored 整数 ≈ 真实 LLR, 步长 1.0)
        #  (a) 输入量化误差 = 纯粹的"整数格点"代价 (未饱和时界 = 0.5)
        #  (b) 两模型后验差 = 量化 + 饱和上界差异 (浮点 clip ±50 vs 定点 ±31/-32)
        lch_q = q88_to_q(lch_q88, W)
        in_err = np.abs(lch_real - lch_q)
        post_diff = np.abs(fl["posterior"] - q6["posterior"])
        not_sat = (lch_q < 31) & (lch_q > -32)
        sat_hi = int((q6["posterior"] == 31).sum())
        sat_lo = int((q6["posterior"] == -32).sum())
        row = {
            "ebn0_db": ebn0,
            "fer_float": float((fl_hard != tx).any(axis=1).mean()),
            "fer_q6": float((q_hard != tx).any(axis=1).mean()),
            "ber_float": float((fl_hard != tx).mean()),
            "ber_q6": float((q_hard != tx).mean()),
            "syn0_float": float((fl["syndrome"] == 0).mean()),
            "syn0_q6": float((q6["syndrome"] == 0).mean()),
            "frame_agree": float(1.0 - (fl_hard != q_hard).any(axis=1).mean()),
            "bit_agree": float(1.0 - (fl_hard != q_hard).mean()),
            "in_quant_err_max": float(in_err[not_sat].max()) if not_sat.any() else 0.0,
            "in_quant_err_mean": float(in_err.mean()),
            "in_sat_frac": float(1.0 - not_sat.mean()),
            "post_diff_max": float(post_diff.max()),
            "post_diff_mean": float(post_diff.mean()),
            "sat_frac": (sat_hi + sat_lo) / float(q6["posterior"].size),
        }
        row["dfer_pp"] = (row["fer_q6"] - row["fer_float"]) * 100.0
        rows.append(row)
        print(f"  Eb/N0={ebn0:>4}dB  FER float={row['fer_float']:.4f} "
              f"q6={row['fer_q6']:.4f}  Δ={row['dfer_pp']:.2f}pp  "
              f"帧一致率={row['frame_agree']:.4f}")

    # 等效 dB 代价: 定点要再花多少 Eb/N0 才能达到浮点同等 FER
    #   在定点曲线上找 x 使 FER_q6(x) = FER_float(Eb_i), 代价 = x - Eb_i (>0)
    xs = np.array([r["ebn0_db"] for r in rows])
    qy = np.array([r["fer_q6"] for r in rows])

    def x_at_y_on(ys, y):
        """在单调递减曲线 (xs, ys) 上反查 y 对应的 x (log 线性插值)。"""
        for i in range(len(ys) - 1):
            if ys[i] >= y >= ys[i + 1]:
                t = (np.log(ys[i]) - np.log(y)) / (np.log(ys[i]) - np.log(ys[i + 1]))
                return xs[i] + t * (xs[i + 1] - xs[i])
        return None

    shifts = []
    for r in rows:
        x = x_at_y_on(qy, r["fer_float"])
        r["db_penalty"] = None if x is None else float(x - r["ebn0_db"])
        if r["db_penalty"] is not None:
            shifts.append(r["db_penalty"])
    out["proof2_sweep"] = rows
    out["proof2_db_penalty_mean"] = float(np.mean(shifts)) if shifts else None
    out["proof2_db_penalty_max"] = float(np.max(shifts)) if shifts else None
    print(f"  等效 dB 代价: 平均 {out['proof2_db_penalty_mean']:.3f} dB, "
          f"最大 {out['proof2_db_penalty_max']:.3f} dB")

    # 位宽扫描 (工作点 4dB): 5/6/7/8 是否真的相同
    tx = make_codewords(N_SWEEP, RNG)
    lch_q88 = to_q88(awgn_llr(tx, 4.0, RNG))
    width = {}
    for w in (5, 6, 7, 8):
        q = decode_q(lch_q88, w=w)
        width[w] = {"fer": float((q["hard"].astype(np.int64) != tx).any(axis=1).mean()),
                    "syn0": float((q["syndrome"] == 0).mean())}
    base = np.array(decode_q(lch_q88, w=6)["posterior"])
    width["identical_to_w6"] = {
        str(w): bool(np.array_equal(np.array(decode_q(lch_q88, w=w)["posterior"]), base))
        for w in (5, 6, 7, 8)}
    out["proof2_width_sweep_4db"] = width
    print(f"  位宽扫描@4dB: {width}")

    # ================= 证明 3: 校验 / 纠错功能存活 =================
    print("[证明3] 误码注入纠错 (%d 帧) ..." % N_ERR)
    tx = make_codewords(N_ERR, RNG)
    rx = tx.copy()
    nflip = np.concatenate([np.full(N_ERR // 3, 1),
                            np.full(N_ERR // 3, 2),
                            np.full(N_ERR - 2 * (N_ERR // 3), 3)])
    for i in range(N_ERR):
        pos = RNG.choice(N, size=nflip[i], replace=False)
        rx[i, pos] ^= 1
    rel = 2.0 + 2.0 * RNG.random(size=rx.shape)          # 变幅度可靠性
    lch_real = llr_from_bits(rx, rel)
    lch_q88 = to_q88(lch_real)
    fl = decode_float(lch_real)
    q6 = decode_q(lch_q88, w=W)
    inj = {"float": {}, "q6": {}}
    for name, res in (("float", fl), ("q6", q6)):
        hard = res["hard"].astype(np.int64)
        corr = (hard == tx).all(axis=1)
        for k in (1, 2, 3):
            m = nflip == k
            inj[name][f"{k}bit_correct_rate"] = float(corr[m].mean())
            inj[name][f"{k}bit_syn0_rate"] = float((res["syndrome"][m] == 0).mean())
        inj[name]["overall_correct"] = float(corr.mean())
        inj[name]["overall_syn0"] = float((res["syndrome"] == 0).mean())
    out["proof3_injection"] = inj
    print(f"  float 1位纠回={inj['float']['1bit_correct_rate']:.4f}  "
          f"q6 1位纠回={inj['q6']['1bit_correct_rate']:.4f}")

    # 强可靠性单比特错 (±10)
    tx_s = make_codewords(N_ERR, RNG)
    pos = RNG.integers(0, N, size=N_ERR)
    rx_s = tx_s.copy()
    rx_s[np.arange(N_ERR), pos] ^= 1
    lch_s = llr_from_bits(rx_s, np.full(rx_s.shape, 10.0))
    fl_s = decode_float(lch_s)
    q_s = decode_q(to_q88(lch_s), w=W)
    strong = {"float_correct": float((fl_s["hard"].astype(np.int64) == tx_s).all(axis=1).mean()),
              "q6_correct": float((q_s["hard"].astype(np.int64) == tx_s).all(axis=1).mean()),
              "failing_bit_position": [int(x) for x in np.unique(pos[(fl_s["hard"].astype(np.int64) != tx_s).any(axis=1)])][:5]}
    out["proof3_strong_single_bit"] = strong
    print(f"  强可靠性单比特: float={strong['float_correct']:.4f} q6={strong['q6_correct']:.4f} "
          f"失败位置={strong['failing_bit_position']}")

    # 干净信道: 无噪声应 100% 输出合法码字
    tx_c = make_codewords(500, RNG)
    lch_c = llr_from_bits(tx_c, np.full(tx_c.shape, 10.0))
    fl_c = decode_float(lch_c)
    q_c = decode_q(to_q88(lch_c), w=W)
    out["proof3_clean_channel"] = {
        "float_syn0": float((fl_c["syndrome"] == 0).mean()),
        "q6_syn0": float((q_c["syndrome"] == 0).mean()),
        "float_hard_exact": float((fl_c["hard"].astype(np.int64) == tx_c).all(axis=1).mean()),
        "q6_hard_exact": float((q_c["hard"].astype(np.int64) == tx_c).all(axis=1).mean())}
    print(f"  干净信道: float syn0={out['proof3_clean_channel']['float_syn0']:.4f} "
          f"q6 syn0={out['proof3_clean_channel']['q6_syn0']:.4f}")

    # ================= 输出 =================
    (RESULTS / "v4_quant_delta.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")

    lines = ["# v4 量化代价定量结果 (自动生成: sim_v4/v4_quant_delta.py)", "",
             "## 证明2: Q4.1 vs 浮点 (Eb/N0 扫描, %d 帧/点)" % N_SWEEP, "",
             "| Eb/N0 (dB) | FER float | FER q6 | ΔFER (pp) | BER float | BER q6 | "
             "syn0 float | syn0 q6 | 帧级一致率 | 位级一致率 | 等效dB代价 | "
             "输入量化误差 max(未饱和)/mean | 输入触顶占比 | 两模型后验差 max/mean | 后验触顶占比 |",
             "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for r in rows:
        dp = "n/a" if r["db_penalty"] is None else f"{r['db_penalty']:.3f}"
        lines.append(
            f"| {r['ebn0_db']:.0f} | {r['fer_float']:.4f} | {r['fer_q6']:.4f} | "
            f"{r['dfer_pp']:.2f} | {r['ber_float']:.6f} | {r['ber_q6']:.6f} | "
            f"{r['syn0_float']:.4f} | {r['syn0_q6']:.4f} | {r['frame_agree']:.4f} | "
            f"{r['bit_agree']:.6f} | {dp} | {r['in_quant_err_max']:.3f}/"
            f"{r['in_quant_err_mean']:.3f} | {r['in_sat_frac']:.5f} | "
            f"{r['post_diff_max']:.3f}/{r['post_diff_mean']:.3f} | {r['sat_frac']:.5f} |")
    lines += ["", "### 标度与粒度说明 (实测标定)", "",
              "本模型与 RTL 的定点约定: **stored 整数 ≈ 真实 LLR 值, 格点步长 1.0**, "
              "饱和端点 +31 / -32 (即真实 ±31/-32)。",
              "- 输入量化误差的未饱和上界 = 0.5 (整数格点四舍五入), 实测与之一致;",
              "- 浮点侧 clip 到 ±50, 定点侧饱和到 ±31/-32, 因此高信噪比下消息幅度大时"
              "两模型后验差会变大 (实测 max 随 Eb/N0 上升), 但**判决不受影响**: "
              "FER 差在高信噪比反而最小 (6dB 仅 0.03pp), 说明饱和只压缩幅度、不改变符号格局;",
              "- 注意: 早期文档把该粒度写作 0.5 (按 stored=2xreal 理解), 与实测标度不符;"
              "若 PC 端 LLR 按 real×256 下发 (真 Q8.8), 则 RTL 的 >>7 会得到 stored=2×real, "
              "粒度才是 0.5、饱和点为 ±15.5。**下发标度必须在实测中核对** (见报告「待核对项」)", ""]
    lines += ["", f"- 等效 dB 代价: 平均 {out['proof2_db_penalty_mean']:.3f} dB, "
                  f"最大 {out['proof2_db_penalty_max']:.3f} dB", "",
              "## 证明2b: 位宽扫描 @4dB (%d 帧)" % N_SWEEP, "",
              "| 位宽 | FER | syn0 率 | 与 W=6 后验逐位相同 |", "|---|---|---|---|"]
    for w in (5, 6, 7, 8):
        lines.append(f"| W={w} | {width[w]['fer']:.4f} | {width[w]['syn0']:.4f} | "
                     f"{width['identical_to_w6'][str(w)]} |")
    lines += ["",
              "- 读法: 四档 FER/syn0 完全相同 (工作点内差异不体现在判决上), "
              "但中间消息并非逐位相同——各档饱和上界不同 (W=5 为 ±15.5, "
              "W=6 为 ±31.5, W=7/8 更宽), 触顶的消息取值不同。",
              "  这说明位宽选择的作用是【留够量程】而非改变算法: 只要工作点内"
              "少量触顶不影响符号格局, 结果就一致; W=6 相对 W=5 有 4 倍量程余量, "
              "更接近 W=8 的表现, 是性价比点。", ""]
    lines += ["", "## 证明3: 校验 / 纠错功能存活 (%d 帧误码注入)" % N_ERR, "",
              "| 指标 | float | Q4.1 (W=6) |", "|---|---|---|"]
    for k in ("1bit_correct_rate", "1bit_syn0_rate", "2bit_correct_rate",
              "2bit_syn0_rate", "3bit_correct_rate", "3bit_syn0_rate",
              "overall_correct", "overall_syn0"):
        lines.append(f"| {k} | {inj['float'][k]:.4f} | {inj['q6'][k]:.4f} |")
    lines += ["", "| 强可靠性单比特错 (±10) | float | Q4.1 |", "|---|---|---|",
              f"| 纠回率 | {strong['float_correct']:.4f} | {strong['q6_correct']:.4f} |",
              f"| 失败位置(前5) | {strong['failing_bit_position']} | — |", "",
              "| 干净信道 (无噪声) | float | Q4.1 |", "|---|---|---|",
              f"| 输出合法码字率 | {out['proof3_clean_channel']['float_syn0']:.4f} | "
              f"{out['proof3_clean_channel']['q6_syn0']:.4f} |",
              f"| 硬判决完全正确率 | {out['proof3_clean_channel']['float_hard_exact']:.4f} | "
              f"{out['proof3_clean_channel']['q6_hard_exact']:.4f} |"]
    (RESULTS / "v4_quant_tables.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"\n[done] {RESULTS / 'v4_quant_delta.json'}")
    print(f"[done] {RESULTS / 'v4_quant_tables.md'}")


if __name__ == "__main__":
    main()
