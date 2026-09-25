#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Write Q8.8 golden vectors for tb_ldpc_decoder.v."""
from __future__ import print_function

import sys
from pathlib import Path

import numpy as np

PY = Path(__file__).resolve().parents[2] / "LDPC_python"
sys.path.insert(0, str(PY))
from ldpc_reference import decode  # noqa: E402


def to_q88(values):
    return np.clip(np.rint(np.asarray(values) * 256.0), -32768, 32767).astype(np.int32)


def main():
    matrix_dir = PY / "matrices"
    sim = Path(__file__).resolve().parents[1] / "sim"
    sim.mkdir(parents=True, exist_ok=True)
    lch = 2.0 * np.ones(38)
    out = decode(lch, matrix_dir, iterations=6, mode="endpoint_equivalent_cpu")
    hard = 0
    for i, bit in enumerate(out["hard_bits"]):
        if bit:
            hard |= 1 << i
    (sim / "golden_lch38.hex").write_text(
        "\n".join("%04x" % (int(v) & 0xFFFF) for v in to_q88(lch)) + "\n",
        encoding="utf-8",
    )
    (sim / "golden_result.txt").write_text(
        "syndrome=%d hard=%010x\n" % (out["syndrome_weight"], hard),
        encoding="utf-8",
    )
    print("hard=%038s syn=%d" % (format(hard, "038b"), out["syndrome_weight"]))
    print("wrote", sim / "golden_lch38.hex")


if __name__ == "__main__":
    main()
