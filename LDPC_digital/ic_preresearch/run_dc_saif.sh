#!/bin/bash
cd /tmp/ldpc_dc || exit 1
script -q -c "/usr/synopsys/syn/V-2023.12-SP1/bin/dc_shell -x 'source /mnt/c/Users/123/Desktop/LDPCjiucuobianma/LDPC_digital/ic_preresearch/dc_nangate45_saif.tcl'" /tmp/ldpc_dc/dc_saif_log.txt
echo EXIT:$?
tail -n 80 /tmp/ldpc_dc/dc_saif_log.txt
