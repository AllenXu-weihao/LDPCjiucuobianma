# -*- coding: utf-8 -*-
"""v3 位宽验证套件：证明 6bit Q4.1 位宽管理不影响校验/纠错功能。

四级验证（设计文档《版本3设计_20260924.md》第 7 节）：
  T0  浮点金标交叉校验   —— 本文件浮点实现 vs LDPC_python 参考实现（已与 MATLAB 自检 PASS）
  T1  位宽扫描等价性     —— 5/6/7/8bit 定点 vs 浮点，最终硬判决/逐迭代一致率
  T2  伴随式自洽         —— 定点输出 hard 满足 H*x^T=0 的比例
  T3  确定性误码注入     —— 翻 1/2/3 位，纠回率（校验功能存活证明）
  T4  AWGN BER/FER       —— 1000 帧/点，浮点 vs 各位宽
另：生成 XSim 用测试矢量（等 V3 行为仿真跑 RTL 逐位比对）。

定点模型与 rtl_version3 逐位等价，严格复刻：
  - ldpc_q88_to_q41  : 符号对称 (|v|+64)>>>7 舍入 + 饱和
  - ldpc_mvm         : W_ACC=W+2 累加, 出口 sat_clip（绝不截断回卷）
  - ldpc_minsum      : sat_abs 特判 -2^(W-1), 严格小于首达平局, 0 视为正
  - ldpc_decoder     : beta>>>1 进 MVM, sat_mul2 恢复（beta 量化到偶存储值）
"""
import sys
import json
import numpy as np
from pathlib import Path

DIGITAL = Path(__file__).resolve().parents[1]
PY_REF = DIGITAL.parent / "LDPC_python"
sys.path.insert(0, str(PY_REF))

from ldpc_reference import (  # noqa: E402
    N, K, M, EDGE_COUNT,
    parity_check_matrix, graph_metadata, decode, default_matrix_dir,
)

RNG = np.random.default_rng(20260925)
RESULTS = DIGITAL / "results_v3"
RESULTS.mkdir(exist_ok=True)

# ---------------------------------------------------------------- 图结构
GM = graph_metadata()
H = GM["H"]
BIT_OF_EDGE = np.asarray(GM["bit_index"], dtype=np.int64)      # 边 e -> 变量位
BY_CHECK = [np.asarray(e, dtype=np.int64) for e in GM["by_check"]]
BY_BIT = [np.asarray(e, dtype=np.int64) for e in GM["by_bit"]]
PEERS = [np.array([p for p in BY_BIT[BIT_OF_EDGE[e]] if p != e], dtype=np.int64)
         for e in range(EDGE_COUNT)]

# 与 ldpc_graph.vh 逐项核对（保证模型连的图和 RTL 相同）
def _check_graph_vh():
    import re
    txt = (DIGITAL / "rtl_version3" / "ldpc_graph.vh").read_text()
    ok = True
    for c in range(M):
        for k in range(len(BY_CHECK[c])):
            m = re.search(r"\{4'd%d, 3'd%d\}: ldpc_chk_edge = 7'd(\d+);" % (c, k), txt)
            if int(m.group(1)) != int(BY_CHECK[c][k]):
                ok = False
    return ok

GRAPH_VH_MATCH = _check_graph_vh()

# ---------------------------------------------------------------- 定点原语
def sat_clip(v, w):
    """饱和到 w bit 有符号范围 [-(2^(w-1)), 2^(w-1)-1]。对应 ldpc_clip_msg。"""
    mx = (1 << (w - 1)) - 1
    mn = -(1 << (w - 1))
    return np.clip(v, mn, mx)

def q88_to_q(v, w):
    """int16 Q8.8 -> w bit Q4.1（stored=2*real）。
    复刻 ldpc_q88_to_q41: 正数 (v+64)>>>7, 负数 -((|v|+64)>>>7), 再饱和。"""
    v = np.asarray(v, dtype=np.int64)
    mag = np.abs(v)
    q = (mag + 64) >> 7                      # 算术右移 = floor, mag>=0 无歧义
    q = np.where(v >= 0, q, -q)
    return sat_clip(q, w)

# ---------------------------------------------------------------- 定点译码
def decode_q(lch_q88, w=6, iterations=6, keep_trace=False):
    """与 rtl_version3 逐位等价的 Q4.1 译码（DEPLOYED=1 路径）。
    lch_q88: (F,38) int, Q8.8 整数（板上 UART 收到的原始值）。
    返回 dict: hard(F,38) 最终硬判决, syndrome(F,), trace。"""
    lch_q88 = np.asarray(lch_q88, dtype=np.int64)
    F = lch_q88.shape[0]
    lch = q88_to_q(lch_q88, w)               # (F,38) stored 单位
    beta = np.zeros((F, EDGE_COUNT), dtype=np.int64)
    wmax = (1 << (w - 1)) - 1
    wmin = -(1 << (w - 1))
    trace = []
    for _ in range(iterations):
        # ---- A2: alpha[e] = lch[v(e)] + sum(beta[p]>>>1, p in peers(e))
        x_edge = beta >> 1                   # 算术右移（负数 floor），复刻 >>>
        alpha = lch[:, BIT_OF_EDGE].copy()   # (F,95)
        for e in range(EDGE_COUNT):
            ps = PEERS[e]
            if ps.size:
                alpha[:, e] += x_edge[:, ps].sum(axis=1)
        alpha = sat_clip(alpha, w)           # MVM 出口饱和（v3 改动点）

        # ---- 校验节点 Min-Sum（复刻 ldpc_minsum.v）
        beta_raw = np.zeros((F, EDGE_COUNT), dtype=np.int64)
        for edges in BY_CHECK:
            a = alpha[:, edges]              # (F,deg)
            neg = a < 0                      # 0 视为正
            total = (neg.sum(axis=1) & 1).astype(bool)
            mag = np.abs(a)
            mag = np.where(a == wmin, wmax, mag)   # sat_abs 特判 -2^(w-1)
            idx = np.argmin(mag, axis=1)           # 严格小于首达 = 第一最小
            rows = np.arange(F)
            min1 = mag[rows, idx]
            mag2 = mag.copy()
            mag2[rows, idx] = 1 << 30
            min2 = mag2.min(axis=1)                # 次小含重复值
            sel = np.where(np.arange(len(edges))[None, :] == idx[:, None],
                           min2[:, None], min1[:, None])
            out = np.where(total[:, None] ^ neg, -sel, sel)
            beta_raw[:, edges] = out

        # ---- beta 更新: sat_mul2(clip_msg(beta_raw>>>1)) —— 偶存储值量化
        beta = sat_clip(2 * sat_clip(beta_raw >> 1, w), w)

        # ---- A5: post[v] = lch[v] + sum(beta[e]>>>1, e in by_bit(v))
        x_edge = beta >> 1
        post = lch.copy()
        for v in range(N):
            post[:, v] += x_edge[:, BY_BIT[v]].sum(axis=1)
        post = sat_clip(post, w)
        hard = post < 0
        if keep_trace:
            syn = ((hard @ H.T) % 2).sum(axis=1)
            trace.append({"iteration": len(trace) + 1,
                          "posterior": post.copy(), "hard": hard.copy(),
                          "syndrome": syn})
    syn = ((hard @ H.T) % 2).sum(axis=1)
    return {"hard": hard, "syndrome": syn, "posterior": post, "trace": trace}

# ---------------------------------------------------------------- 浮点金标
def decode_float(lch_real, iterations=6, keep_trace=False):
    """浮点金标，逐行复刻 LDPC_matlab deployed 流程（edgeWeight=0.5 全 1 矩阵）。
    lch_real: (F,38) float。"""
    lch_real = np.asarray(lch_real, dtype=np.float64)
    F = lch_real.shape[0]
    beta_in = np.zeros((F, EDGE_COUNT), dtype=np.float64)
    trace = []
    post = None
    hard = None
    for _ in range(iterations):
        alpha = lch_real[:, BIT_OF_EDGE].copy()
        for e in range(EDGE_COUNT):
            ps = PEERS[e]
            if ps.size:
                alpha[:, e] += 0.5 * beta_in[:, ps].sum(axis=1)
        beta_raw = np.zeros((F, EDGE_COUNT), dtype=np.float64)
        for edges in BY_CHECK:
            a = alpha[:, edges]
            neg = a < 0                               # 0 -> 正, 同 sign() fixup
            total = (neg.sum(axis=1) & 1).astype(bool)
            mag = np.abs(a)
            idx = np.argmin(mag, axis=1)
            rows = np.arange(F)
            min1 = mag[rows, idx]
            mag2 = mag.copy()
            mag2[rows, idx] = np.inf
            min2 = mag2.min(axis=1)
            sel = np.where(np.arange(len(edges))[None, :] == idx[:, None],
                           min2[:, None], min1[:, None])
            beta_raw[:, edges] = np.where(total[:, None] ^ neg, -sel, sel)
        effective = np.clip(0.5 * beta_raw, -50.0, 50.0)   # MATLAB clip(llrClip)
        beta_in = effective / 0.5
        post = lch_real.copy()
        for v in range(N):
            post[:, v] += 0.5 * beta_in[:, BY_BIT[v]].sum(axis=1)
        post = np.clip(post, -50.0, 50.0)
        hard = post < 0
        if keep_trace:
            syn = ((hard @ H.T) % 2).sum(axis=1)
            trace.append({"iteration": len(trace) + 1, "hard": hard.copy(),
                          "syndrome": syn})
    syn = ((hard @ H.T) % 2).sum(axis=1)
    return {"hard": hard, "syndrome": syn, "posterior": post, "trace": trace}

# ---------------------------------------------------------------- 码字工具
def make_codewords(n_frames, rng):
    """信息位随机 -> IRA 楼梯补奇偶 -> H*x=0 的码字 (n,38)。"""
    u = rng.integers(0, 2, size=(n_frames, K))
    s = (u @ H[:, :K].T) % 2
    p = np.zeros((n_frames, M), dtype=np.int64)
    p[:, 0] = s[:, 0]
    for j in range(1, M):
        p[:, j] = s[:, j] ^ p[:, j - 1]
    x = np.concatenate([u, p], axis=1).astype(np.int64)
    assert ((x @ H.T) % 2 == 0).all(), "codeword generation broken"
    return x

def llr_from_bits(rx_bits, reliability):
    """BPSK 对数似然: bit=0 -> +rel, bit=1 -> -rel。"""
    return (1 - 2 * rx_bits) * reliability

def to_q88(llr_real):
    """真实 LLR -> int16 Q8.8（发串口前的取整），限幅 int16。"""
    v = np.rint(np.asarray(llr_real) * 128.0).astype(np.int64)
    return np.clip(v, -32768, 32767)

# ---------------------------------------------------------------- 测试
def t0_cross_check(n_vec=30):
    """T0: 本文件浮点实现 vs LDPC_python 参考实现（输入取 0.5 步进，二进制
    精确可表示 -> 求和无舍入差 -> 硬判决必须逐位一致）。"""
    lch = (RNG.integers(-16, 17, size=(n_vec, N)) * 0.5)
    ref = []
    for i in range(n_vec):
        r = decode(lch[i], default_matrix_dir(), iterations=6,
                   mode="endpoint_equivalent_cpu", keep_trace=False)
        ref.append(r["hard_bits"].astype(np.int64))
    ref = np.array(ref)
    mine = decode_float(lch)["hard"].astype(np.int64)
    mism = int((ref != mine).any(axis=1).sum())
    return {"frames": n_vec, "hard_bit_mismatch_frames": mism,
            "bit_mismatch": int((ref != mine).sum())}

def t1_width_sweep(n_vec=500):
    """T1: 5/6/7/8bit vs 浮点。
    (a) 结构化矢量: 码字过 AWGN@3dB（贴近真实工作点）；
    (b) 饱和压力矢量: 大幅度 LLR，验证各位宽饱和路径真的不同。"""
    # (a) 结构化
    tx = make_codewords(n_vec, RNG)
    tx_sym = 1 - 2 * tx
    sigma = np.sqrt(1.0 / (2.0 * (K / N) * 10 ** (3.0 / 10)))
    lch_real = 2 * (tx_sym + RNG.normal(0, sigma, size=tx_sym.shape)) / sigma ** 2
    lch_q88 = to_q88(lch_real)
    fl = decode_float(lch_real)
    fl_hard = fl["hard"].astype(np.int64)
    out = {"awgn3db": {}}
    for w in (5, 6, 7, 8):
        q = decode_q(lch_q88, w=w)
        q_hard = q["hard"].astype(np.int64)
        out["awgn3db"][w] = {
            "frame_agree": 1.0 - (q_hard != fl_hard).any(axis=1).mean(),
            "bit_agree": 1.0 - (q_hard != fl_hard).mean(),
            "syn0_rate": float((q["syndrome"] == 0).mean()),
            "fer": float((q_hard != tx).any(axis=1).mean())}
    out["awgn3db"]["float"] = {
        "syn0_rate": float((fl["syndrome"] == 0).mean()),
        "fer": float((fl_hard != tx).any(axis=1).mean())}
    # (b) 饱和压力: 幅度覆盖各宽度满量程之外
    big = np.zeros((64, N))
    big[:, :] = RNG.choice([-40.0, -15.5, -8.0, 0.5, 8.0, 15.5, 40.0], size=(64, N))
    big_q88 = to_q88(big)
    sat = {}
    for w in (5, 6, 7, 8):
        q = decode_q(big_q88, w=w)
        fl_b = decode_float(big)
        sat[w] = {"frame_agree": 1.0 - (q["hard"] != fl_b["hard"]).any(axis=1).mean()}
    out["saturation_stress"] = sat
    return out

def t3_error_injection(n_frames=1000):
    """T3: 码字翻 1/2/3 位 -> 变幅度可靠性 LLR -> 纠回率（校验功能存活证明）。
    每位可靠性 = 2 + 2*U(0,1)，避免等幅 LLR 让 Min-Sum 退化成纯符号判决。"""
    tx = make_codewords(n_frames, RNG)
    rx = tx.copy()
    nflip = np.concatenate([np.full(n_frames // 3, 1),
                            np.full(n_frames // 3, 2),
                            np.full(n_frames - 2 * (n_frames // 3), 3)])
    for i in range(n_frames):
        pos = RNG.choice(N, size=nflip[i], replace=False)
        rx[i, pos] ^= 1
    rel = 2.0 + 2.0 * RNG.random(size=rx.shape)
    lch_real = llr_from_bits(rx, rel)
    lch_q88 = to_q88(lch_real)
    out = {}
    fl = decode_float(lch_real)
    out["float"] = _correct_stats(fl, tx, nflip)
    for w in (5, 6, 7, 8):
        q = decode_q(lch_q88, w=w)
        out[w] = _correct_stats(q, tx, nflip)
    out["nflip_hist"] = {int(k): int(v) for k, v in
                         zip(*np.unique(nflip, return_counts=True))}
    # 保存矢量供 MATLAB 金标对比
    np.savetxt(DIGITAL / "sim_v3" / "vectors_real.csv", lch_real[:200],
               delimiter=",", fmt="%.6f")
    np.savetxt(DIGITAL / "sim_v3" / "vectors_tx.csv", tx[:200],
               delimiter=",", fmt="%d")
    return out

def compare_matlab(lch_real=None):
    """TM: 与 MATLAB 母源结果对比（matlab_gold_batch.m 的输出存在时）。"""
    sws_f = DIGITAL / "sim_v3" / "matlab_gold_sws.csv"
    hard_f = DIGITAL / "sim_v3" / "matlab_gold_hard.csv"
    vec_f = DIGITAL / "sim_v3" / "vectors_real.csv"
    if not (sws_f.exists() and hard_f.exists()):
        return {"status": "matlab results not found (run matlab_gold_batch.m)"}
    sws = np.loadtxt(sws_f, delimiter=",", ndmin=2)
    ml_hard = np.loadtxt(hard_f, delimiter=",", ndmin=2).astype(np.int64)
    lch = np.loadtxt(vec_f, delimiter=",", ndmin=2)
    fl = decode_float(lch)
    q6 = decode_q(to_q88(lch), w=6)
    fl_match = int((fl["hard"].astype(np.int64) != ml_hard).any(axis=1).sum())
    q_match = int((q6["hard"].astype(np.int64) != ml_hard).any(axis=1).sum())
    sw_match = int((q6["syndrome"][:, None] != sws.astype(np.int64)).any(axis=1).sum())
    return {"frames": int(lch.shape[0]),
            "float_vs_matlab_mismatch_frames": fl_match,
            "q41_vs_matlab_mismatch_frames": q_match,
            "q41_vs_matlab_syndrome_mismatch_frames": sw_match}

def _correct_stats(res, tx, nflip):
    hard = res["hard"].astype(np.int64)
    corrected = (hard == tx).all(axis=1)
    err_now = (hard != tx).sum(axis=1)
    worse = (err_now > nflip).sum()
    return {"corrected_rate": float(corrected.mean()),
            "syndrome0_rate": float((res["syndrome"] == 0).mean()),
            "frames_worse": int(worse)}

def t4_awgn(ebn0_list=(1, 2, 3, 4, 5), n_frames=1000):
    """T4: AWGN+BPSK, 码率 K/N, 1000 帧/点, 浮点 vs 各位宽 BER/FER。"""
    rate = K / N
    tx = make_codewords(n_frames, RNG)
    tx_sym = 1 - 2 * tx                     # BPSK: 0->+1, 1->-1
    rows = []
    for ebn0_db in ebn0_list:
        ebn0 = 10 ** (ebn0_db / 10.0)
        sigma = np.sqrt(1.0 / (2.0 * rate * ebn0))
        noise = RNG.normal(0, sigma, size=tx_sym.shape)
        llr_real = 2 * (tx_sym + noise) / sigma ** 2
        lch_q88 = to_q88(llr_real)
        row = {"ebn0_db": ebn0_db}
        fl = decode_float(llr_real)
        row["float"] = _ber_stats(fl, tx)
        for w in (5, 6, 7, 8):
            q = decode_q(lch_q88, w=w)
            row[w] = _ber_stats(q, tx)
        rows.append(row)
        print(f"  Eb/N0={ebn0_db}dB float FER={row['float']['fer']:.4f} "
              f"q6 FER={row[6]['fer']:.4f}")
    return rows

def _ber_stats(res, tx):
    hard = res["hard"].astype(np.int64)
    return {"ber": float((hard != tx).mean()),
            "fer": float((hard != tx).any(axis=1).mean()),
            "syn0_rate": float((res["syndrome"] == 0).mean())}

def export_tb_vectors(n_vec=20):
    """生成 XSim 行为仿真用矢量: Q8.8 输入帧 + Q4.1 模型逐迭代期望输出。"""
    tx = make_codewords(n_vec, RNG)
    rx = tx.copy()
    for i in range(n_vec):                   # 每帧注入 1~3 位错
        pos = RNG.choice(N, size=int(RNG.integers(1, 4)), replace=False)
        rx[i, pos] ^= 1
    lch_real = llr_from_bits(rx, 3.0)
    lch_q88 = to_q88(lch_real)
    res = decode_q(lch_q88, w=6, iterations=6, keep_trace=True)
    with open(DIGITAL / "sim_v3" / "tb_vectors_v3.csv", "w", encoding="utf-8") as f:
        f.write("# frame,lch_q88(38 comma ints)\n")
        for i in range(n_vec):
            f.write("V%d,%s\n" % (i, ",".join(str(int(x)) for x in lch_q88[i])))
        f.write("# expected per-iteration hard bits + syndrome (Q4.1 model)\n")
        for i in range(n_vec):
            for t in res["trace"]:
                hb = "".join(str(int(b)) for b in t["hard"][i])
                f.write("E%d,it%d,%s,%d\n" % (i, t["iteration"], hb, t["syndrome"][i]))
    return n_vec

# ---------------------------------------------------------------- 主流程
def main():
    print("=" * 64)
    print("v3 位宽验证套件 —— 位宽管理是否影响校验/纠错")
    print("=" * 64)
    assert GRAPH_VH_MATCH, "graph.vh 与 Python 图不一致！"
    print(f"[setup] graph.vh 与 Python 图逐边一致: {GRAPH_VH_MATCH}")

    print("\n[T0] 浮点金标交叉校验 (vs LDPC_python 参考/MATLAB 等价) ...")
    r0 = t0_cross_check()
    print(f"  {r0}")

    print("\n[T1] 位宽扫描等价性 (500 帧 AWGN@3dB + 饱和压力矢量) ...")
    r1 = t1_width_sweep()
    for w in (5, 6, 7, 8):
        a = r1["awgn3db"][w]
        print(f"  W={w}: 帧一致率={a['frame_agree']:.4f} 位一致率={a['bit_agree']:.4f} "
              f"伴随式0率={a['syn0_rate']:.4f} FER={a['fer']:.4f}")
    af = r1["awgn3db"]["float"]
    print(f"  float: 伴随式0率={af['syn0_rate']:.4f} FER={af['fer']:.4f}")
    print("  饱和压力矢量帧一致率:",
          {w: round(r1["saturation_stress"][w]["frame_agree"], 4)
           for w in (5, 6, 7, 8)})

    print("\n[T3] 确定性误码注入 (1000 帧, 翻1/2/3位, 变幅度可靠性) ...")
    r3 = t3_error_injection()
    print(f"  翻位分布: {r3.pop('nflip_hist')}")
    print(f"  {'模型':<8}{'纠回率':>10}{'伴随式0率':>12}{'恶化帧':>8}")
    for name in ("float", 5, 6, 7, 8):
        s = r3[name]
        print(f"  {str(name):<8}{s['corrected_rate']:>10.4f}"
              f"{s['syndrome0_rate']:>12.4f}{s['frames_worse']:>8d}")

    print("\n[T4] AWGN BER/FER (1000 帧/点) ...")
    r4 = t4_awgn()

    print("\n[export] 生成 XSim 测试矢量 tb_vectors_v3.csv ...")
    n_tb = export_tb_vectors()

    print("\n[TM] MATLAB 母源结果对比 (若 matlab_gold_*.csv 已生成) ...")
    rm = compare_matlab()
    print(f"  {rm}")

    # ---- 汇总报告
    lines = ["# v3 位宽验证报告（Q4.1 位宽管理 vs 浮点金标）", "",
             f"- 图校验: rtl_version3/ldpc_graph.vh 与 Python 图逐边一致 = {GRAPH_VH_MATCH}",
             f"- T0 浮点交叉校验: {r0}",
             f"- TM MATLAB 母源对比: {rm}", "",
             "## T1 位宽扫描等价性（AWGN@3dB 500 帧）", "",
             "| 位宽 | 帧硬判决一致率 | 位一致率 | 伴随式0率 | FER |", "|---|---|---|---|---|"]
    for w in (5, 6, 7, 8):
        a = r1["awgn3db"][w]
        lines.append(f"| W={w} | {a['frame_agree']:.4f} | {a['bit_agree']:.4f} | "
                     f"{a['syn0_rate']:.4f} | {a['fer']:.4f} |")
    af = r1["awgn3db"]["float"]
    lines.append(f"| float | — | — | {af['syn0_rate']:.4f} | {af['fer']:.4f} |")
    lines += ["", "## T3 误码注入纠错（1000 帧, 翻1/2/3位, 变幅度可靠性）", "",
              "| 模型 | 纠回率 | 伴随式0率 | 恶化帧 |", "|---|---|---|---|"]
    for name in ("float", 5, 6, 7, 8):
        s = r3[name]
        lines.append(f"| {name} | {s['corrected_rate']:.4f} | "
                     f"{s['syndrome0_rate']:.4f} | {s['frames_worse']} |")
    lines += ["", "## T4 AWGN BER/FER（1000 帧/点）", "",
              "| Eb/N0(dB) | 指标 | float | W=5 | W=6 | W=7 | W=8 |",
              "|---|---|---|---|---|---|---|"]
    for row in r4:
        for metric in ("ber", "fer"):
            cells = [f"{row[k][metric]:.5f}" for k in ("float", 5, 6, 7, 8)]
            lines.append(f"| {row['ebn0_db']} | {metric.upper()} | " +
                         " | ".join(cells) + " |")
    lines += ["", f"- XSim 矢量: sim_v3/tb_vectors_v3.csv ({n_tb} 帧, 含逐迭代期望输出)",
              "", "## 结论", ""]
    q6 = [r for r in r4]
    ber_gap = max(abs(row[6]["fer"] - row["float"]["fer"]) for row in q6)
    lines.append(f"- 6bit 与浮点的 FER 最大绝对差 = {ber_gap:.4f}")
    # 注意: 只写 auto 文件, 不覆盖人工维护的 bitwidth_verification_report.md
    # (后者含 XSim 逐位等价章节, 由人工追加; 早期版本曾覆盖导致章节丢失)
    (RESULTS / "bitwidth_verification_auto.md").write_text("\n".join(lines),
                                                          encoding="utf-8")
    (RESULTS / "bitwidth_verification_raw.json").write_text(
        json.dumps({"t0": r0, "t1": r1, "t3": {str(k): v for k, v in r3.items()},
                    "t4": [{str(k): (v if isinstance(v, (int, float)) else v)
                            for k, v in row.items()} for row in r4]},
                   default=str, ensure_ascii=False, indent=1),
        encoding="utf-8")
    print(f"\n[done] 自动表格 -> {RESULTS / 'bitwidth_verification_auto.md'}")
    print(f"       人工报告(含 XSim 章节) -> {RESULTS / 'bitwidth_verification_report.md'} 不被覆盖")

if __name__ == "__main__":
    main()
