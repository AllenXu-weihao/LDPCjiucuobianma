$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$rtl = Join-Path $root 'rtl'
$manifest = Join-Path $root 'manifest\FPGA_BASELINE_SHA256.txt'

$required = @(
    'ldpc_clip.vh',
    'ldpc_decoder.v',
    'ldpc_fpga_top.v',
    'ldpc_graph.vh',
    'ldpc_minsum.v',
    'ldpc_mvm.v',
    'ldpc_params.vh',
    'ldpc_syndrome.v',
    'ldpc_asic_top.v'
)

foreach ($name in $required) {
    $path = Join-Path $rtl $name
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Missing RTL file: $path"
    }
}

$expected = @{}
Get-Content -LiteralPath $manifest | ForEach-Object {
    if ($_ -match '^([0-9a-f]{64})\s+(.+)$') {
        $expected[$Matches[2]] = $Matches[1]
    }
}

foreach ($name in $expected.Keys) {
    $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $rtl $name)).Hash.ToLower()
    if ($actual -ne $expected[$name]) {
        throw "Baseline hash mismatch: $name expected=$($expected[$name]) actual=$actual"
    }
}

Write-Output "PASS: $($expected.Count) frozen FPGA-v4 source hashes match."
Write-Output "PASS: ASIC wrapper and required RTL files are present."

$xvlog = 'E:\Vivado_2018.3\Vivado\2018.3\bin\xvlog.bat'
if (Test-Path -LiteralPath $xvlog) {
    Write-Output "INFO: Vivado xvlog is available: $xvlog"
} else {
    Write-Output 'INFO: Vivado xvlog not found; hash/file precheck only.'
}

