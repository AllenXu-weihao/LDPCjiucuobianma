#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Python reference for the standalone MATLAB LDPC/FPGA model.

The implementation mirrors the two array stages in ``ldpc_fpga_step.m``:

    A2 MVM -> digital check-node Min-Sum -> A5 MVM -> hard decision

Two mathematically equivalent deployed paths are provided:

``multivalue_cpu``
    Use the exported A2/A5 matrices containing weights 0.5 and 1 directly.

``endpoint_equivalent_cpu``
    Move the 0.5 edge scale to the first 95 input messages and use the
    all-one sparse connectivity matrices.  This is the path intended for
    endpoint-pair RRAM storage.

This module never imports the HE-100 SDK and never writes hardware.
"""

from __future__ import print_function

from pathlib import Path

import numpy as np


N = 38
K = 25
M = 13
EDGE_COUNT = 95

DEFAULT_CONTROL = {
    "channel_scale": 1.0,
    "alpha_beta_scale": 1.0,
    "check_offset": 0.0,
    "posterior_beta_scale": 1.0,
    "posterior_channel_scale": 1.0,
    "damping": 1.0,
    "llr_clip": 50.0,
}


def parity_check_matrix():
    """Return the (13, 38) parity-check matrix used by the board baseline."""
    h = np.zeros((M, N), dtype=np.int64)
    column_rows = [
        [2, 8, 13], [3, 7, 11], [1, 9, 12], [4, 6, 12], [5, 7, 10],
        [4, 9, 13], [2, 6, 10], [3, 5, 13], [1, 5, 8], [6, 8, 11],
        [2, 4, 11], [1, 4, 7], [1, 3, 10], [2, 7, 9], [4, 8, 10],
        [1, 11, 13], [5, 9, 11], [3, 6, 9], [3, 8, 12], [2, 5, 12],
        [7, 13], [10, 12], [1, 6], [7, 12], [6, 13],
    ]
    for bit, rows in enumerate(column_rows):
        h[np.asarray(rows, dtype=np.int64) - 1, bit] = 1
    h[:, K:] = np.eye(M, dtype=np.int64)
    h[1:, K:K + M - 1] += np.eye(M - 1, dtype=np.int64)
    return h


def graph_metadata():
    """Construct edge ordering and check/bit adjacency lists."""
    h = parity_check_matrix()
    bit_index, check_index = np.nonzero(h.T)
    if int(check_index.size) != EDGE_COUNT:
        raise RuntimeError("expected %d LDPC edges, got %d" %
                           (EDGE_COUNT, int(check_index.size)))
    by_check = [np.flatnonzero(check_index == c) for c in range(M)]
    by_bit = [np.flatnonzero(bit_index == v) for v in range(N)]
    return {
        "H": h,
        "bit_index": bit_index,
        "check_index": check_index,
        "by_check": by_check,
        "by_bit": by_bit,
    }


def construct_all_one_matrices():
    """Construct the expected sparse A2 and A5 connectivity matrices."""
    graph = graph_metadata()
    bit_index = graph["bit_index"]
    by_bit = graph["by_bit"]

    a2 = np.zeros((EDGE_COUNT + N, EDGE_COUNT), dtype=np.float64)
    for target in range(EDGE_COUNT):
        bit = int(bit_index[target])
        peers = by_bit[bit][by_bit[bit] != target]
        a2[EDGE_COUNT + bit, target] = 1.0
        a2[peers, target] = 1.0

    a5 = np.zeros((EDGE_COUNT + N, N), dtype=np.float64)
    for bit in range(N):
        a5[EDGE_COUNT + bit, bit] = 1.0
        a5[by_bit[bit], bit] = 1.0
    return a2, a5


def _load_csv(path):
    value = np.loadtxt(str(path), delimiter=",")
    if value.ndim == 1:
        value = value.reshape(1, -1)
    return np.asarray(value, dtype=np.float64)


def load_matrices(matrix_dir):
    """Load the four CSV files exported by the MATLAB folder."""
    matrix_dir = Path(matrix_dir)
    names = {
        "A2_all_one": "ldpc_A2_all_one.csv",
        "A5_all_one": "ldpc_A5_all_one.csv",
        "A2_multivalue": "ldpc_A2_multivalue.csv",
        "A5_multivalue": "ldpc_A5_multivalue.csv",
    }
    result = {key: _load_csv(matrix_dir / name)
              for key, name in names.items()}
    validate_matrices(result)
    result["edge_scale"] = recover_edge_scale(result)
    return result


def recover_edge_scale(matrices):
    """Recover the 95 row scales absorbed into multivalue A5.

    Every message row has exactly one active A5 connection, so the ratio of
    multivalue to all-one at that location is the original edge scale.
    """
    base = matrices["A5_all_one"]
    deployed = matrices["A5_multivalue"]
    scale = np.zeros(EDGE_COUNT, dtype=np.float64)
    for edge in range(EDGE_COUNT):
        cols = np.flatnonzero(base[edge] != 0)
        if cols.size != 1:
            raise ValueError("A5 message row %d must contain one connection" % edge)
        scale[edge] = deployed[edge, int(cols[0])] / base[edge, int(cols[0])]
    if np.any(~np.isfinite(scale)) or np.any(scale == 0):
        raise ValueError("edge scale contains non-finite or zero values")
    return scale


def validate_matrices(matrices):
    """Verify dimensions, graph connectivity and the row-scale relation."""
    expected_shapes = {
        "A2_all_one": (133, 95),
        "A5_all_one": (133, 38),
        "A2_multivalue": (133, 95),
        "A5_multivalue": (133, 38),
    }
    for name, shape in expected_shapes.items():
        if tuple(matrices[name].shape) != shape:
            raise ValueError("%s shape %s != %s" %
                             (name, matrices[name].shape, shape))

    expected_a2, expected_a5 = construct_all_one_matrices()
    if not np.array_equal(matrices["A2_all_one"], expected_a2):
        raise ValueError("A2_all_one does not match the reconstructed LDPC graph")
    if not np.array_equal(matrices["A5_all_one"], expected_a5):
        raise ValueError("A5_all_one does not match the reconstructed LDPC graph")

    allowed = np.array([0.0, 0.5, 1.0])
    for name in ("A2_multivalue", "A5_multivalue"):
        if not np.isin(matrices[name], allowed).all():
            raise ValueError("%s contains levels outside {0, 0.5, 1}" % name)


def check_node_min_sum(alpha, by_check):
    """Digital check-node Min-Sum, matching the MATLAB function."""
    alpha = np.asarray(alpha, dtype=np.float64).reshape(-1)
    if alpha.size != EDGE_COUNT:
        raise ValueError("alpha must contain %d values" % EDGE_COUNT)
    beta = np.zeros_like(alpha)
    for edges in by_check:
        values = alpha[edges]
        signs = np.sign(values)
        signs[signs == 0] = 1
        total_sign = np.prod(signs)
        magnitude = np.abs(values)
        minimum_position = int(np.argmin(magnitude))
        minimum_value = float(magnitude[minimum_position])
        other = magnitude.copy()
        other[minimum_position] = np.inf
        second_minimum = float(np.min(other))
        for local_index, edge in enumerate(edges):
            selected = second_minimum if local_index == minimum_position else minimum_value
            beta[int(edge)] = total_sign * signs[local_index] * selected
    return beta


def _clip(value, limit):
    return np.minimum(np.maximum(value, -float(limit)), float(limit))


def syndrome_weight(h, hard_bits):
    return int(np.count_nonzero((h @ np.asarray(hard_bits, dtype=np.int64)) % 2))


def decode(lch, matrix_dir, iterations=6, mode="endpoint_equivalent_cpu",
           control=None, array_mvm=None, keep_trace=True):
    """Run the MATLAB-equivalent fixed-iteration LDPC flow.

    Parameters
    ----------
    lch : array-like, length 38
        Channel LLR input.
    matrix_dir : path-like
        Directory containing the four exported CSV matrices.
    iterations : int
        Number of decoder iterations.
    mode : str
        ``multivalue_cpu`` or ``endpoint_equivalent_cpu``.
    control : dict or None
        Optional overrides for ``DEFAULT_CONTROL``.
    array_mvm : callable or None
        Optional ``array_mvm(stage, x)`` backend.  In endpoint mode it must
        implement all-one A2/A5.  If omitted, NumPy performs the MVM.
    keep_trace : bool
        Save alpha/beta/posterior for each iteration.
    """
    if mode not in ("multivalue_cpu", "endpoint_equivalent_cpu"):
        raise ValueError("unknown mode: %s" % mode)
    lch = np.asarray(lch, dtype=np.float64).reshape(-1)
    if lch.size != N:
        raise ValueError("lch must contain %d values" % N)
    if int(iterations) < 1:
        raise ValueError("iterations must be positive")

    matrices = load_matrices(matrix_dir)
    graph = graph_metadata()
    cfg = dict(DEFAULT_CONTROL)
    if control:
        cfg.update(control)
    edge_scale = matrices["edge_scale"]
    beta_input = np.zeros(EDGE_COUNT, dtype=np.float64)
    trace = []
    posterior = np.zeros(N, dtype=np.float64)
    hard_bits = np.zeros(N, dtype=bool)

    for iteration in range(1, int(iterations) + 1):
        learned_lch = cfg["channel_scale"] * lch
        if mode == "multivalue_cpu":
            x_a2 = np.concatenate((cfg["alpha_beta_scale"] * beta_input,
                                   learned_lch))
            alpha = x_a2 @ matrices["A2_multivalue"]
        else:
            # Exact identity:
            # [beta, Lch] @ A_multivalue == [edge_scale*beta, Lch] @ A_all_one
            x_a2 = np.concatenate((cfg["alpha_beta_scale"] *
                                   edge_scale * beta_input, learned_lch))
            if array_mvm is None:
                alpha = x_a2 @ matrices["A2_all_one"]
            else:
                alpha = np.asarray(array_mvm("A2", x_a2), dtype=np.float64)

        beta_raw = check_node_min_sum(alpha, graph["by_check"])
        effective_raw = edge_scale * beta_raw
        if cfg["check_offset"] > 0:
            effective_raw = (np.sign(effective_raw) *
                             np.maximum(np.abs(effective_raw) -
                                        cfg["check_offset"], 0.0))
        effective_raw = _clip(effective_raw, cfg["llr_clip"])
        previous_effective = edge_scale * beta_input
        next_effective = ((1.0 - cfg["damping"]) * previous_effective +
                          cfg["damping"] * effective_raw)
        beta_input = next_effective / edge_scale

        if mode == "multivalue_cpu":
            x_a5 = np.concatenate((cfg["posterior_beta_scale"] * beta_input,
                                   cfg["posterior_channel_scale"] * learned_lch))
            posterior = x_a5 @ matrices["A5_multivalue"]
        else:
            x_a5 = np.concatenate((cfg["posterior_beta_scale"] *
                                   edge_scale * beta_input,
                                   cfg["posterior_channel_scale"] * learned_lch))
            if array_mvm is None:
                posterior = x_a5 @ matrices["A5_all_one"]
            else:
                posterior = np.asarray(array_mvm("A5", x_a5), dtype=np.float64)
        posterior = _clip(posterior, cfg["llr_clip"])
        hard_bits = posterior < 0
        syn = syndrome_weight(graph["H"], hard_bits)
        if keep_trace:
            trace.append({
                "iteration": iteration,
                "x_a2": x_a2.copy(),
                "alpha": np.asarray(alpha).copy(),
                "beta": beta_input.copy(),
                "x_a5": x_a5.copy(),
                "posterior": posterior.copy(),
                "syndrome_weight": syn,
            })

    return {
        "mode": mode,
        "iterations": int(iterations),
        "posterior": posterior,
        "hard_bits": hard_bits,
        "information_bits": hard_bits[:K],
        "syndrome_weight": syndrome_weight(graph["H"], hard_bits),
        "trace": trace,
    }


def default_matrix_dir():
    return Path(__file__).resolve().parent / "matrices"

