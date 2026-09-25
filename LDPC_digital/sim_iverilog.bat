@echo off
setlocal
cd /d "%~dp0"
python scripts\gen_ldpc_rtl.py
python scripts\gen_golden.py
where iverilog >nul 2>&1
if errorlevel 1 (
  echo RTL generated. iverilog not found, skip sim.
  exit /b 0
)
iverilog -g2005 -o sim\ldpc.vvp -I rtl rtl\ldpc_minsum.v rtl\ldpc_syndrome.v rtl\ldpc_decoder.v rtl\ldpc_mvm.v rtl\ldpc_fpga_top.v sim\tb_ldpc_decoder.v
if errorlevel 1 exit /b 1
vvp sim\ldpc.vvp
