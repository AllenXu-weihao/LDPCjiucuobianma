@echo off
setlocal
cd /d "%~dp0.."
call "E:\Vivado_2018.3\Vivado\2018.3\settings64.bat"
if "%RUN_IMPL%"=="" set RUN_IMPL=1
echo RUN_IMPL=%RUN_IMPL%
vivado -mode batch -source "fpga\create_vivado_2018.3.tcl"
echo Exit %ERRORLEVEL%
