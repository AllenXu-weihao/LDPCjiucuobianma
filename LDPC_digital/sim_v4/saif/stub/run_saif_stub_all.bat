@echo off
setlocal
REM ============================================================================
REM  MVM-stub power delta experiment - SAIF annotation, one-click 3 steps
REM ----------------------------------------------------------------------------
REM  Purpose: quantify the cost of the sparse-MVM adders (A2 154 + A5 95 = 249
REM           adders + saturation) by comparing two builds under SAIF:
REM             A) rtl_version4        (real MVM)      -> ../ldpc_board_top_v4_power_saif_<tier>.rpt
REM             B) rtl_version4_stub   (no adders)     -> ./ldpc_board_top_v4_power_saif_stub_<tier>.rpt
REM           delta B->A = the MVM arithmetic account.
REM
REM  Prereq:
REM    1) fpga\create_vivado_2018.3_v4_stub.tcl has been run for this tier
REM       (creates vivado_xc7a35t_v4_stub_<tier>\...\ldpc_board_top_routed.dcp)
REM    2) the REAL v4 SAIF report exists for the same tier (step A above)
REM
REM  Usage (cmd or PowerShell):
REM    run_saif_stub_all.bat            <- default tier ce4
REM    run_saif_stub_all.bat clk36
REM
REM  Output:
REM    ldpc_decode_v4_stub.saif
REM    ldpc_board_top_v4_power_saif_stub_<tier>.rpt
REM
REM  Then compare:
REM    python compare_mvm_cost.py ce4
REM
REM  NOTE: keep this file ASCII ONLY. Non-ASCII chars break cmd parsing (GBK).
REM ============================================================================

set TIER=%1
if "%TIER%"=="" set TIER=ce4

set VIV=E:\Vivado_2018.3\Vivado\2018.3\bin
set GLBL=E:\Vivado_2018.3\Vivado\2018.3\data\verilog\src\glbl.v
set STUBDIR=%~dp0
set WORK=%STUBDIR%saif_work_stub

echo.
echo ############################################################
echo #  MVM-stub power delta   tier = %TIER%
echo #  dir   = %STUBDIR%
echo ############################################################
echo.

if not exist "%VIV%\vivado.bat" (
    echo [ERROR] Vivado not found: %VIV%\vivado.bat
    exit /b 1
)

echo ============ step 1/3  export funcsim netlist from stub project ============
call "%VIV%\vivado.bat" -mode batch -source "%STUBDIR%export_funcsim_stub.tcl" -tclargs %TIER%
if errorlevel 1 goto :err
if not exist "%STUBDIR%ldpc_board_top_v4_stub_funcsim.v" (
    echo [ERROR] funcsim netlist not generated
    exit /b 1
)

echo.
echo ============ step 2/3  xsim compile + record SAIF ============
if not exist "%WORK%" mkdir "%WORK%"
pushd "%WORK%"

echo   [2.1] xvlog compile netlist + TB
REM  NOTE: -i path ends with "\." on purpose - DIR has a trailing backslash and
REM        \" inside a quoted arg is parsed as an escaped quote by the C runtime.
call "%VIV%\xvlog.bat" -L unisims_ver -L secureip -i "%STUBDIR%." "%STUBDIR%ldpc_board_top_v4_stub_funcsim.v" "%STUBDIR%tb_saif_board_v4.v"
if errorlevel 1 goto :err_pop
call "%VIV%\xvlog.bat" -L secureip "%GLBL%"
if errorlevel 1 goto :err_pop

echo   [2.2] xelab build snapshot
call "%VIV%\xelab.bat" -L unisims_ver -L unimacro_ver -L secureip -debug typical work.tb_saif_board_v4 work.glbl -s saif_stub_snap
if errorlevel 1 goto :err_pop

echo   [2.3] xsim run sim + dump SAIF
REM  xsim is Tcl: backslash paths get eaten as escapes (\r \U ...). Use forward slashes.
set DIRFWD=%STUBDIR:\=/%
call "%VIV%\xsim.bat" saif_stub_snap -tclbatch "%DIRFWD%run_saif_stub.tcl"
if errorlevel 1 goto :err_pop

popd

if not exist "%STUBDIR%ldpc_decode_v4_stub.saif" (
    echo [ERROR] SAIF not generated - check FAIL lines in xsim output above
    exit /b 1
)

echo.
echo ============ step 3/3  annotate SAIF + report power ============
call "%VIV%\vivado.bat" -mode batch -source "%STUBDIR%report_power_saif_stub.tcl" -tclargs %TIER%
if errorlevel 1 goto :err

echo.
echo ############################################################
echo #  DONE.
echo #  stub report: %STUBDIR%ldpc_board_top_v4_power_saif_stub_%TIER%.rpt
echo #  Now run:     python compare_mvm_cost.py %TIER%
echo ############################################################
goto :eof

:err_pop
popd
:err
echo.
echo *** FAILED, see output above ***
exit /b 1
