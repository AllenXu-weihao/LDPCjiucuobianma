#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Dump actual HE-100 int4 weights into results/weight_actually.

Read-only: sdk.get_weight_int4 only. Does not program the array.
"""
from __future__ import print_function

import argparse
import csv
import json
import shutil
import sys
from datetime import datetime
from pathlib import Path

import numpy as np

from ldpc_rram_endpoint import (
    ANALOG_DIFF_TOLERANCE,
    load_sdk_array,
    readback_metrics,
)


def write_pair_table(path, region_name, target, actual, used):
    target_l = target[:, 0::2].astype(np.int16)
    target_r = target[:, 1::2].astype(np.int16)
    actual_l = actual[:, 0::2].astype(np.int16)
    actual_r = actual[:, 1::2].astype(np.int16)
    tdiff = target_l - target_r
    adiff = actual_l - actual_r
    used = np.asarray(used, dtype=bool)
    with Path(path).open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow([
            "region", "row", "pair", "used",
            "target_left", "target_right", "target_diff",
            "actual_left", "actual_right", "actual_diff",
            "diff_error", "analog_within_2",
        ])
        rows, pairs = tdiff.shape
        for row in range(rows):
            for pair in range(pairs):
                err = int(abs(int(adiff[row, pair]) - int(tdiff[row, pair])))
                writer.writerow([
                    region_name, row, pair, int(used[row, pair]),
                    int(target_l[row, pair]), int(target_r[row, pair]),
                    int(tdiff[row, pair]),
                    int(actual_l[row, pair]), int(actual_r[row, pair]),
                    int(adiff[row, pair]),
                    err, int(err <= ANALOG_DIFF_TOLERANCE),
                ])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--layout-dir", default="prepared_endpoint_layout")
    parser.add_argument("--output-dir", default="results/weight_actually")
    parser.add_argument("--chip-id", type=int, default=0)
    parser.add_argument("--reads", type=int, default=3)
    args = parser.parse_args()
    if args.reads < 1:
        parser.error("reads must be positive")

    layout_dir = Path(args.layout_dir).resolve()
    manifest = json.loads((layout_dir / "layout.json").read_text(encoding="utf-8"))
    out = Path(args.output_dir).resolve()
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    run_dir = out / stamp
    for name in ("00_conditions", "01_target", "02_actual", "03_compare"):
        (run_dir / name).mkdir(parents=True, exist_ok=False)
    shutil.copy2(str(layout_dir / "layout.json"),
                 str(run_dir / "00_conditions" / "layout.json"))

    sys.path.insert(0, "/root/He-100_Demo")
    SDKArray = load_sdk_array()

    sdk = SDKArray(int(args.chip_id), adc_cal_en=0)
    report = {
        "status": "started",
        "kind": "weight_actually_readback",
        "write": False,
        "chip_id": int(args.chip_id),
        "reads": int(args.reads),
        "started_at": datetime.now().isoformat(),
        "regions": {},
    }
    print("OUTPUT_DIR=" + str(run_dir), flush=True)

    summary_rows = [[
        "region", "used_pairs", "cell_exact_rate",
        "pair_strict_exact_rate", "functional_error_rate",
        "uncertain_rate", "analog_within_2_rate", "analog_diff_mae",
    ]]

    for region in manifest["regions"]:
        name = region["name"]
        addr = [int(v) for v in region["addr"]]
        target = np.load(str(layout_dir / region["target_file"])).astype(np.int8)
        used = np.load(str(layout_dir / region["used_pair_mask_file"]))
        np.save(str(run_dir / "01_target" / (name + "_target.npy")), target)
        np.savetxt(str(run_dir / "01_target" / (name + "_target.csv")),
                   target, delimiter=",", fmt="%d")

        reads = []
        per_read = []
        for index in range(1, int(args.reads) + 1):
            actual = np.asarray(sdk.get_weight_int4(addr=addr, verbose=0),
                                dtype=np.int8)
            reads.append(actual)
            metrics = readback_metrics(target, actual, used)
            metrics["read_index"] = index
            per_read.append(metrics)
            np.save(str(run_dir / "02_actual" /
                        ("%s_read%02d.npy" % (name, index))), actual)
            np.savetxt(str(run_dir / "02_actual" /
                           ("%s_read%02d.csv" % (name, index))),
                       actual, delimiter=",", fmt="%d")
        median = np.rint(np.median(np.stack(reads), axis=0)).astype(np.int8)
        np.save(str(run_dir / "02_actual" / (name + "_median.npy")), median)
        np.savetxt(str(run_dir / "02_actual" / (name + "_median.csv")),
                   median, delimiter=",", fmt="%d")
        write_pair_table(run_dir / "03_compare" / (name + "_pair_table.csv"),
                         name, target, median, used)
        median_metrics = readback_metrics(target, median, used)
        report["regions"][name] = {
            "addr": addr,
            "reads": per_read,
            "median": median_metrics,
        }
        summary_rows.append([
            name,
            median_metrics["used_pairs"],
            median_metrics["cell_exact_rate"],
            median_metrics["used_pair_strict_exact_rate"],
            median_metrics["used_pair_functional_error_rate"],
            median_metrics["used_pair_uncertain_rate"],
            median_metrics["used_pair_analog_within_2_rate"],
            median_metrics["used_pair_analog_diff_mae"],
        ])
        print("READ %s analog_within_2=%s functional_error=%s" %
              (name,
               median_metrics["used_pair_analog_within_2_rate"],
               median_metrics["used_pair_functional_error_rate"]),
              flush=True)

    with (run_dir / "03_compare" / "summary_table.csv").open(
            "w", encoding="utf-8", newline="") as handle:
        csv.writer(handle).writerows(summary_rows)

    report["status"] = "complete"
    report["completed_at"] = datetime.now().isoformat()
    (run_dir / "03_compare" / "report.json").write_text(
        json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    (out / "LATEST.txt").write_text(str(run_dir) + "\n", encoding="utf-8")
    print("WEIGHT_ACTUALLY_COMPLETE=" + str(run_dir), flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
