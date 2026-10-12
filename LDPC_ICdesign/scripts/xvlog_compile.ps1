$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$rtl = Join-Path $root 'rtl'
$tb = Join-Path $root 'tb'
$xvlog = 'E:\Vivado_2018.3\Vivado\2018.3\bin\xvlog.bat'

if (-not (Test-Path -LiteralPath $xvlog)) {
    throw "Vivado xvlog not found: $xvlog"
}

$sources = @(
    (Join-Path $rtl 'ldpc_syndrome.v'),
    (Join-Path $rtl 'ldpc_minsum.v'),
    (Join-Path $rtl 'ldpc_mvm.v'),
    (Join-Path $rtl 'ldpc_decoder.v'),
    (Join-Path $rtl 'ldpc_fpga_top.v'),
    (Join-Path $rtl 'ldpc_asic_top.v'),
    (Join-Path $tb 'tb_ldpc_v4_bitexact.v'),
    (Join-Path $tb 'tb_ldpc_asic_top.v')
)

foreach ($source in $sources) {
    & $xvlog -i $rtl -i $tb $source
    if ($LASTEXITCODE -ne 0) {
        throw "xvlog failed: $source"
    }
}

Write-Output "PASS: xvlog compiled $($sources.Count) files as independent compilation units."

