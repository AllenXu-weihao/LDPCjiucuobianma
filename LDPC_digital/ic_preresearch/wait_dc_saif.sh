#!/bin/bash
log=/mnt/c/Users/123/Desktop/LDPC_ICdesign/reports/dc_nangate45_36mhz/dc_saif_run.log
exec > >(tee "$log") 2>&1
echo "WAIT_START $(date)"
if ! pgrep -x lmgrd >/dev/null; then
  sudo -n systemctl restart fix-mac-lic.service
  echo "RESTART_RC:$?"
fi
for i in $(seq 1 30); do
  if pgrep -x lmgrd >/dev/null; then
    echo "LMGRD_UP after ${i}"
    break
  fi
  sleep 2
done
if ! pgrep -x lmgrd >/dev/null; then
  echo "STILL_DOWN"
  systemctl list-units --type=service --all 2>/dev/null | grep -i -E 'syn|lic' || true
  exit 1
fi
cd /tmp/ldpc_dc || exit 1
/usr/synopsys/syn/V-2023.12-SP1/bin/dc_shell -x 'source /mnt/c/Users/123/Desktop/LDPCjiucuobianma/LDPC_digital/ic_preresearch/dc_nangate45_saif.tcl'
echo "WRAPPER_EXIT:$?"
