#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""CPU-only self-test for the MATLAB port and endpoint transformation."""

from __future__ import print_function

import argparse
from pathlib import Path
import tempfile

import numpy as np

from ldpc_reference import decode, load_matrices
from ldpc_rram_endpoint import prepare_layout


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--matrix-dir", default="matrices")
    parser.add_argument("--iterations", type=int, default=6)
    parser.add_argument("--seed", type=int, default=1)
    args = parser.parse_args()
    matrix_dir = Path(args.matrix_dir).resolve()
    matrices = load_matrices(matrix_dir)

    rng = np.random.RandomState(args.seed)
    lch = rng.uniform(-8.0, 8.0, size=38)
    direct = decode(lch, matrix_dir, args.iterations, "multivalue_cpu")
    endpoint = decode(lch, matrix_dir, args.iterations,
                      "endpoint_equivalent_cpu")

    if not np.array_equal(direct["hard_bits"], endpoint["hard_bits"]):
        raise RuntimeError("hard decisions differ between equivalent paths")
    if not np.allclose(direct["posterior"], endpoint["posterior"],
                       rtol=0.0, atol=1e-12):
        raise RuntimeError("posterior differs between equivalent paths")
    for left, right in zip(direct["trace"], endpoint["trace"]):
        for key in ("alpha", "beta", "posterior"):
            if not np.allclose(left[key], right[key], rtol=0.0, atol=1e-12):
                raise RuntimeError("trace mismatch at iteration %d field %s" %
                                   (left["iteration"], key))

    with tempfile.TemporaryDirectory(prefix="ldpc_endpoint_selftest_") as temp:
        manifest = prepare_layout(matrix_dir, temp)
        if len(manifest["regions"]) != 3:
            raise RuntimeError("expected three physical endpoint regions")
        for item in manifest["regions"]:
            target = np.load(str(Path(temp) / item["target_file"]))
            difference = (target[:, 0::2].astype(np.int16) -
                          target[:, 1::2].astype(np.int16))
            if not np.isin(difference, (-15, 0, 15)).all():
                raise RuntimeError("invalid endpoint difference in %s" % item["name"])

    print("SELFTEST_PASS")
    print("matrix levels A2=%s A5=%s" %
          (np.unique(matrices["A2_multivalue"]).tolist(),
           np.unique(matrices["A5_multivalue"]).tolist()))
    print("edge scale levels=%s" % np.unique(matrices["edge_scale"]).tolist())
    print("posterior max abs difference=%.3g" %
          float(np.max(np.abs(direct["posterior"] - endpoint["posterior"]))))
    print("hard decisions equal=%s, syndrome=%d" %
          (np.array_equal(direct["hard_bits"], endpoint["hard_bits"]),
           direct["syndrome_weight"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

