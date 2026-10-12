#!/bin/bash
set -x
export PATH="/usr/synopsys/syn/V-2023.12-SP1/bin:/usr/bin:/bin:$PATH"
command -v dc_shell
dc_shell -version
echo DC_EXIT:$?
command -v lc_shell || true
ls /usr/synopsys/syn/V-2023.12-SP1/bin | head -n 40
ls -l /mnt/c/Users/123/Desktop/LDPC_ICdesign/rtl/ldpc_asic_top.v
ls -l /mnt/c/Users/123/Desktop/LDPC_ICdesign/libs/nangate45/NangateOpenCellLibrary_typical.lib
