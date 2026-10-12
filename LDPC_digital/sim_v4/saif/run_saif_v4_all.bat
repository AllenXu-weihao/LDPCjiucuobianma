@echo off
setlocal
REM ============================================================================
REM  v4 SAIF annotation - one-click 3 steps (run in cmd or double-click)
REM ----------------------------------------------------------------------------
REM  Usage:
REM    run_saif_v4_all.bat            <- default tier ce4 (12.5 MHz)
REM    run_saif_v4_all.bat ce2        <- tier 25 MHz
REM    run_saif_v4_all.bat clk36      <- tier 36 MHz probe
REM
REM  Prereq: impl_1\ldpc_board_top_routed.dcp exists for that tier
REM  Output:
REM    sim_v4\saif\ldpc_decode_v4.saif
REM    sim_v4\saif\ldpc_board_top_v4_power_saif_<tier>.rpt
REM
REM  Total ~3-8 min (xvlog compile + sim of funcsim netlist dominates).
REM  NOTE: keep this file ASCII ONLY. Chinese chars here break cmd (GBK).
REM ============================================================================

set TIER=%1
if "%TIER%"=="" set TIER=ce4

set VIV=E:\Vivado_2018.3\Vivado\2018.3\bin
set GLBL=E:\Vivado_2018.3\Vivado\2018.3\data\verilog\src\glbl.v
set SAIFDIR=%~dp0
set WORK=%SAIFDIR%saif_work

echo.
echo ############################################################
echo #  v4 SAIF annotation   tier = %TIER%
echo #  dir   = %SAIFDIR%
echo ############################################################
echo.

if not exist "%VIV%\vivado.bat" (
    echo [ERROR] Vivado not found: %VIV%\vivado.bat
    exit /b 1
)

echo ============ step 1/3  export funcsim netlist ============
call "%VIV%\vivado.bat" -mode batch -source "%SAIFDIR%export_funcsim_v4.tcl" -tclargs %TIER%
if errorlevel 1 goto :err
if not exist "%SAIFDIR%ldpc_board_top_v4_funcsim.v" (
    echo [ERROR] funcsim netlist not generated
    exit /b 1
)

echo.
echo ============ step 2/3  xsim compile + record SAIF ============
if not exist "%WORK%" mkdir "%WORK%"
pushd "%WORK%"

echo   [2.1] xvlog compile netlist + TB
REM  NOTE: -i path ends with "\." on purpose - SAIFDIR has a trailing backslash
REM        and  \"  inside a quoted arg is parsed as an escaped quote by the
REM        C runtime, which shreds the whole argument list (xvlog prints help).
call "%VIV%\xvlog.bat" -L unisims_ver -L secureip -i "%SAIFDIR%." "%SAIFDIR%ldpc_board_top_v4_funcsim.v" "%SAIFDIR%tb_saif_board_v4.v"
if errorlevel 1 goto :err_pop
call "%VIV%\xvlog.bat" -L secureip "%GLBL%"
if errorlevel 1 goto :err_pop

echo   [2.2] xelab build snapshot
call "%VIV%\xelab.bat" -L unisims_ver -L unimacro_ver -L secureip -debug typical work.tb_saif_board_v4 work.glbl -s saif_v4_snap
if errorlevel 1 goto :err_pop

echo   [2.3] xsim run sim + dump SAIF
REM  xsim is Tcl: backslash paths get eaten as escapes (\r \U ...). Use
REM  forward slashes - same as the v3 flow that actually worked.
set SAIFFWD=%SAIFDIR:\=/%
call "%VIV%\xsim.bat" saif_v4_snap -tclbatch "%SAIFFWD%run_saif_v4.tcl"
if errorlevel 1 goto :err_pop

popd

if not exist "%SAIFDIR%ldpc_decode_v4.saif" (
    echo [ERROR] SAIF not generated - check FAIL lines in xsim output above
    exit /b 1
)

echo.
echo ============ step 3/3  annotate SAIF + report power ============
call "%VIV%\vivado.bat" -mode batch -source "%SAIFDIR%report_power_saif_v4.tcl" -tclargs %TIER%
if errorlevel 1 goto :err

echo.
echo ############################################################
echo #  DONE. Open:
echo #   %SAIFDIR%ldpc_board_top_v4_power_saif_%TIER%.rpt
echo #  Check in 1. Summary:
echo #    Dynamic / Simulation Activity File / Design Nets Matched
echo ############################################################
goto :eof

:err_pop
popd
:err
echo.
echo *** FAILED, see output above ***
exit /b 1
