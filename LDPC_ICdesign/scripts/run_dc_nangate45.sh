#!/bin/bash
set -u
mkdir -p /mnt/c/Users/123/Desktop/LDPC_ICdesign/reports
sed -i 's/\r$//' /mnt/c/Users/123/Desktop/LDPC_ICdesign/scripts/dc_nangate45_36mhz.tcl
mkdir -p /tmp/ldpc_dc
cd /tmp/ldpc_dc
/usr/synopsys/syn/V-2023.12-SP1/bin/dc_shell -f /mnt/c/Users/123/Desktop/LDPC_ICdesign/scripts/dc_nangate45_36mhz.tcl > /mnt/c/Users/123/Desktop/LDPC_ICdesign/reports/dc_nangate45_36mhz.log 2>&1
echo DC_SCRIPT_EXIT:$?
