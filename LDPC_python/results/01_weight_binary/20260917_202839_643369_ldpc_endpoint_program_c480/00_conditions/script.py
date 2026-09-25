#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Prepare, optionally program, and read endpoint-pair LDPC weights.

Safety
------
The default action is a dry run.  No HE-100 SDK is imported and no RRAM is
modified unless ``--execute`` is explicitly supplied.

The current deployed matrices contain 0.5 only in the first 95 message rows.
That scale is moved to the digital input, leaving binary 0/1 connectivity in
RRAM.  Compact non-zero columns are encoded with adjacent physical columns:

    +1 -> [ 7, -8]   pair difference +15
     0 -> [-8, -8]   pair difference   0
    -1 -> [-8,  7]   pair difference -15

Only +1 is used by the current compact A2/A5 matrices; the full ternary helper
is retained for future signed matrices.
"""

from __future__ import print_function

import argparse
from datetime import datetime
import hashlib
import json
from pathlib import Path
import shutil
import sys
import time

import numpy as np

from ldpc_reference import load_matrices


ENDPOINT_LOW = -8
ENDPOINT_HIGH = 7
DIFFERENTIAL_SCALE = 15.0
# Analog MVM uses the actual pair difference, so accept only |diff-target| <= 2.
ANALOG_DIFF_TOLERANCE = 2
ZERO_THRESHOLD = ANALOG_DIFF_TOLERANCE
POSITIVE_THRESHOLD = int(DIFFERENTIAL_SCALE) - ANALOG_DIFF_TOLERANCE
ARRAY_ROWS = 576
ARRAY_COLS = 128

# Compact A2 has height 3 and 95 logical columns.  A differential pair doubles
# width, so it is split 64 + 31.  Compact A5 is height 4 and width 38*2=76.
REGION_PLAN = {
    "A2": [
        {"name": "A2_0_63", "addr": [0, 0, 3, 128], "first": 0, "stop": 64},
        {"name": "A2_64_94", "addr": [3, 0, 3, 62], "first": 64, "stop": 95},
    ],
    "A5": [
        {"name": "A5_0_37", "addr": [6, 0, 4, 76], "first": 0, "stop": 38},
    ],
}


def endpoint_encode_ternary(logical):
    """Encode {-1,0,+1} logical weights as adjacent int4 endpoint columns."""
    logical = np.asarray(logical)
    if logical.ndim != 2:
        raise ValueError("logical weight matrix must be two-dimensional")
    if not np.isin(logical, (-1, 0, 1)).all():
        raise ValueError("endpoint mapping requires ternary weights")
    target = np.full((logical.shape[0], logical.shape[1] * 2),
                     ENDPOINT_LOW, dtype=np.int8)
    target[:, 0::2] = np.where(logical == 1,
                               ENDPOINT_HIGH, ENDPOINT_LOW).astype(np.int8)
    target[:, 1::2] = np.where(logical == -1,
                               ENDPOINT_HIGH, ENDPOINT_LOW).astype(np.int8)
    difference = (target[:, 0::2].astype(np.int16) -
                  target[:, 1::2].astype(np.int16))
    if not np.array_equal(difference, logical.astype(np.int16) * 15):
        raise RuntimeError("endpoint mapping self-check failed")
    return target


def compress_columns(matrix):
    """Remove zeros independently in each column and record original rows."""
    matrix = np.asarray(matrix, dtype=np.float64)
    rows_list = []
    values_list = []
    heights = []
    for column in range(matrix.shape[1]):
        rows = np.flatnonzero(matrix[:, column] != 0).astype(np.int64)
        values = matrix[rows, column]
        rows_list.append(rows)
        values_list.append(values)
        heights.append(int(rows.size))
    max_height = max(heights) if heights else 0
    values_pad = np.zeros((max_height, matrix.shape[1]), dtype=np.int8)
    rows_pad = -np.ones((max_height, matrix.shape[1]), dtype=np.int64)
    for column, height in enumerate(heights):
        if height:
            rounded = np.rint(values_list[column]).astype(np.int8)
            if not np.array_equal(values_list[column], rounded):
                raise ValueError("compact endpoint matrix must contain integer weights")
            values_pad[:height, column] = rounded
            rows_pad[:height, column] = rows_list[column]
    return values_pad, rows_pad, np.asarray(heights, dtype=np.int64)


def _validate_addr(addr):
    row, col, height, width = [int(v) for v in addr]
    if not (0 <= row < row + height <= ARRAY_ROWS):
        raise ValueError("row address outside HE-100 array: %s" % (addr,))
    if not (0 <= col < col + width <= ARRAY_COLS):
        raise ValueError("column address outside HE-100 array: %s" % (addr,))


def prepare_layout(matrix_dir, output_dir):
    """Create endpoint target blocks and gather metadata without hardware."""
    output_dir = Path(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    matrices = load_matrices(matrix_dir)
    manifest = {
        "schema": "ldpc-endpoint-compact-v1",
        "matrix_dir": str(Path(matrix_dir).resolve()),
        "mapping": {
            "+1": [7, -8], "0": [-8, -8], "-1": [-8, 7],
            "differential_scale": 15,
        },
        "equivalence": (
            "A_multivalue first 95 rows are represented by digitally scaling "
            "beta with edge_scale, while RRAM stores A_all_one connectivity"
        ),
        "regions": [],
    }
    for stage, key in (("A2", "A2_all_one"), ("A5", "A5_all_one")):
        compact, rows_pad, heights = compress_columns(matrices[key])
        for region in REGION_PLAN[stage]:
            _validate_addr(region["addr"])
            first, stop = int(region["first"]), int(region["stop"])
            logical = compact[:, first:stop]
            target = endpoint_encode_ternary(logical)
            expected_shape = tuple(region["addr"][2:4])
            if tuple(target.shape) != expected_shape:
                raise RuntimeError("%s target %s != addr shape %s" %
                                   (region["name"], target.shape, expected_shape))
            prefix = region["name"]
            np.save(str(output_dir / (prefix + "_target.npy")), target)
            np.savetxt(str(output_dir / (prefix + "_target.csv")),
                       target, delimiter=",", fmt="%d")
            np.save(str(output_dir / (prefix + "_rows_pad.npy")),
                    rows_pad[:, first:stop])
            np.save(str(output_dir / (prefix + "_col_height.npy")),
                    heights[first:stop])
            used_pair_mask = rows_pad[:, first:stop] >= 0
            np.save(str(output_dir / (prefix + "_used_pair_mask.npy")),
                    used_pair_mask)
            item = dict(region)
            item.update({
                "stage": stage,
                "target_file": prefix + "_target.npy",
                "rows_file": prefix + "_rows_pad.npy",
                "height_file": prefix + "_col_height.npy",
                "used_pair_mask_file": prefix + "_used_pair_mask.npy",
                "logical_columns": stop - first,
                "used_pairs": int(np.count_nonzero(used_pair_mask)),
                "target_sha256": hashlib.sha256(target.tobytes()).hexdigest(),
            })
            manifest["regions"].append(item)
    np.save(str(output_dir / "edge_scale.npy"), matrices["edge_scale"])
    (output_dir / "layout.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    return manifest


def load_sdk_array():
    """Import SDKArray on PYNQ Python 3.6 (sdk has a 3.8 debug f-string)."""
    path = Path("/root/He-100_Demo/He100_sdk/sdk_array_newsystem.py")
    source = path.read_text(encoding="utf-8")
    source = source.replace('print(f"{weight.shape = }")', "print(weight.shape)")
    module = type(sys)("He100_sdk.sdk_array_newsystem")
    module.__file__ = str(path)
    sys.modules[module.__name__] = module
    exec(compile(source, str(path), "exec"), module.__dict__)
    return module.SDKArray


def classify_difference(difference):
    """Classify readback pair differences with a deliberate guard band."""
    difference = np.asarray(difference)
    result = np.full(difference.shape, 99, dtype=np.int8)  # 99 = uncertain
    result[difference >= POSITIVE_THRESHOLD] = 1
    result[difference <= -POSITIVE_THRESHOLD] = -1
    result[np.abs(difference) <= ZERO_THRESHOLD] = 0
    return result


def readback_metrics(target, actual, used_pair_mask):
    target = np.asarray(target, dtype=np.int8)
    actual = np.asarray(actual, dtype=np.int8)
    used_pair_mask = np.asarray(used_pair_mask, dtype=bool)
    if actual.shape != target.shape:
        raise ValueError("readback shape %s != target %s" %
                         (actual.shape, target.shape))
    target_diff = (target[:, 0::2].astype(np.int16) -
                   target[:, 1::2].astype(np.int16))
    actual_diff = (actual[:, 0::2].astype(np.int16) -
                   actual[:, 1::2].astype(np.int16))
    logical_target = np.rint(target_diff / DIFFERENTIAL_SCALE).astype(np.int8)
    functional = classify_difference(actual_diff)
    used = used_pair_mask
    uncertain = functional == 99
    functional_wrong = functional != logical_target
    effective = actual_diff.astype(np.float64) / DIFFERENTIAL_SCALE
    analog_err = np.abs(actual_diff.astype(np.int16) - target_diff)
    analog_ok = analog_err <= ANALOG_DIFF_TOLERANCE
    return {
        "cell_exact_rate": float(np.mean(actual == target)),
        "cell_mae": float(np.mean(np.abs(actual.astype(np.int16) -
                                           target.astype(np.int16)))),
        "used_pairs": int(np.count_nonzero(used)),
        "used_pair_strict_exact_rate": float(np.mean(
            actual_diff[used] == target_diff[used])),
        "used_pair_functional_error_rate": float(np.mean(functional_wrong[used])),
        "used_pair_uncertain_rate": float(np.mean(uncertain[used])),
        "used_pair_analog_within_2_rate": float(np.mean(analog_ok[used])),
        "used_pair_analog_diff_mae": float(np.mean(analog_err[used])),
        "used_pair_effective_weight_mae": float(np.mean(np.abs(
            effective[used] - logical_target[used]))),
        "actual_difference_min": int(actual_diff.min()),
        "actual_difference_max": int(actual_diff.max()),
        "thresholds": {
            "positive_at_least": POSITIVE_THRESHOLD,
            "zero_absolute_at_most": ZERO_THRESHOLD,
            "negative_at_most": -POSITIVE_THRESHOLD,
            "analog_difference_abs_at_most": ANALOG_DIFF_TOLERANCE,
        },
    }


def program_layout(layout_dir, chip_id, prog_cycle, readback_count,
                   result_root):
    """Program all prepared regions.  Called only after CLI --execute."""
    layout_dir = Path(layout_dir)
    manifest = json.loads((layout_dir / "layout.json").read_text(encoding="utf-8"))
    sys.path.insert(0, "/root/He-100_Demo")
    sdk = load_sdk_array()(int(chip_id), adc_cal_en=0)
    result_dir = (Path(result_root) /
                  (datetime.now().strftime("%Y%m%d_%H%M%S_%f") +
                   "_ldpc_endpoint_program_c%d" % int(prog_cycle)))
    for name in ("00_conditions", "01_target", "02_before",
                 "03_readback", "04_compare"):
        (result_dir / name).mkdir(parents=True, exist_ok=False)
    shutil.copy2(str(Path(__file__).resolve()),
                 str(result_dir / "00_conditions" / "script.py"))
    shutil.copy2(str(layout_dir / "layout.json"),
                 str(result_dir / "00_conditions" / "layout.json"))
    report = {
        "status": "started",
        "started_at": datetime.now().isoformat(),
        "chip_id": int(chip_id),
        "prog_cycle": int(prog_cycle),
        "readback_count": int(readback_count),
        "regions": {},
    }
    print("OUTPUT_DIR=" + str(result_dir), flush=True)

    for region in manifest["regions"]:
        name = region["name"]
        addr = [int(v) for v in region["addr"]]
        target = np.load(str(layout_dir / region["target_file"])).astype(np.int8)
        used = np.load(str(layout_dir / region["used_pair_mask_file"]))
        np.save(str(result_dir / "01_target" / (name + "_target.npy")), target)
        before = np.asarray(sdk.get_weight_int4(addr=addr, verbose=0), dtype=np.int8)
        np.save(str(result_dir / "02_before" / (name + "_before.npy")), before)
        print("PROGRAM_START %s addr=%s cycle=%d" %
              (name, addr, int(prog_cycle)), flush=True)
        started = time.time()
        sdk.set_weight_int4(weight=target, addr=addr,
                            prog_cycle=int(prog_cycle), verbose=0)
        elapsed = time.time() - started
        reads = []
        per_read = []
        for index in range(1, int(readback_count) + 1):
            actual = np.asarray(sdk.get_weight_int4(addr=addr, verbose=0),
                                dtype=np.int8)
            reads.append(actual)
            metrics = readback_metrics(target, actual, used)
            metrics["read_index"] = index
            per_read.append(metrics)
            np.save(str(result_dir / "03_readback" /
                        ("%s_read%02d.npy" % (name, index))), actual)
        median = np.rint(np.median(np.stack(reads), axis=0)).astype(np.int8)
        np.save(str(result_dir / "03_readback" / (name + "_median.npy")), median)
        report["regions"][name] = {
            "addr": addr,
            "program_seconds": elapsed,
            "before": readback_metrics(target, before, used),
            "reads": per_read,
            "median": readback_metrics(target, median, used),
        }
        (result_dir / "04_compare" / "report.json").write_text(
            json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")

    report["status"] = "complete"
    report["completed_at"] = datetime.now().isoformat()
    (result_dir / "04_compare" / "report.json").write_text(
        json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    return result_dir


class EndpointRRAMBackend(object):
    """Column-wise endpoint-pair MVM backend for decoder experiments.

    This backend returns raw differential ADC-domain outputs unless per-stage
    calibration coefficients are provided.  Calibration format:

        {"A2": {"slope": ..., "intercept": ...},
         "A5": {"slope": ..., "intercept": ...}}
    """

    def __init__(self, sdk, layout_dir, it_time=8, repeats=2,
                 calibration=None):
        self.sdk = sdk
        self.layout_dir = Path(layout_dir)
        self.manifest = json.loads(
            (self.layout_dir / "layout.json").read_text(encoding="utf-8"))
        self.it_time = int(it_time)
        self.repeats = int(repeats)
        self.calibration = calibration or {}

    def __call__(self, stage, x):
        x = np.asarray(x, dtype=np.float64).reshape(-1)
        regions = [item for item in self.manifest["regions"]
                   if item["stage"] == stage]
        if not regions:
            raise ValueError("no endpoint region for stage %s" % stage)
        outputs = []
        for region in regions:
            rows_pad = np.load(str(self.layout_dir / region["rows_file"]))
            heights = np.load(str(self.layout_dir / region["height_file"]))
            row0, col0, _height_max, _width = [int(v) for v in region["addr"]]
            for local_column, height_value in enumerate(heights):
                height = int(height_value)
                rows = rows_pad[:height, local_column].astype(np.int64)
                xb = np.rint(np.clip(x[rows], -127, 127)).astype(np.int8)[None, :]
                addr = [row0, col0 + 2 * local_column, height, 2]
                samples = []
                for _repeat in range(self.repeats):
                    positive = np.asarray(self.sdk.calculate(
                        xb, addr=addr, it_time=self.it_time, data_type=7,
                        expand_mode=1, ret_mode=0), dtype=np.float64)
                    negative = np.asarray(self.sdk.calculate(
                        -xb, addr=addr, it_time=self.it_time, data_type=7,
                        expand_mode=1, ret_mode=0), dtype=np.float64)
                    dp = positive.reshape(-1)[0] - positive.reshape(-1)[1]
                    dn = negative.reshape(-1)[0] - negative.reshape(-1)[1]
                    samples.append((dp - dn) / 2.0)
                outputs.append(float(np.mean(samples)))
        result = np.asarray(outputs, dtype=np.float64)
        if stage in self.calibration:
            item = self.calibration[stage]
            result = float(item["slope"]) * result + float(item["intercept"])
        return result


def main():
    parser = argparse.ArgumentParser(
        description="Prepare endpoint-pair LDPC weights; program only with --execute")
    parser.add_argument("--matrix-dir", default="matrices")
    parser.add_argument("--layout-dir", default="prepared_endpoint_layout")
    parser.add_argument("--chip-id", type=int, default=1)
    parser.add_argument("--prog-cycle", type=int, default=480)
    parser.add_argument("--readback-count", type=int, default=3)
    parser.add_argument("--result-root", default="results/01_weight")
    parser.add_argument("--execute", action="store_true")
    args = parser.parse_args()
    if args.prog_cycle < 1 or args.readback_count < 1:
        parser.error("program cycle and readback count must be positive")
    manifest = prepare_layout(args.matrix_dir, args.layout_dir)
    print("DRY_LAYOUT_PASS regions=%d layout=%s" %
          (len(manifest["regions"]), Path(args.layout_dir).resolve()))
    if not args.execute:
        print("No RRAM was modified. Add --execute to program the prepared regions.")
        return 0
    result = program_layout(args.layout_dir, args.chip_id, args.prog_cycle,
                            args.readback_count, args.result_root)
    print("PROGRAM_COMPLETE=" + str(result))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

