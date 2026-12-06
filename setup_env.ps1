$ossBin = "$env:LOCALAPPDATA\Programs\oss-cad-suite\bin"
$ossLib = "$env:LOCALAPPDATA\Programs\oss-cad-suite\lib"

if (-not (Test-Path "$ossBin\iverilog.exe")) {
    winget install --id YosysHQ.oss-cad-suite -e --source winget
}

if (Test-Path $ossBin) {
    $env:PATH = "$ossBin;$ossLib;$env:PATH"
}

if (Get-Command python -ErrorAction SilentlyContinue) {
    python tb/golden_model.py
}

if ((Get-Command iverilog -ErrorAction SilentlyContinue) -and (Get-Command vvp -ErrorAction SilentlyContinue)) {
    iverilog -g2012 -Wall -o sim_core.vvp src/int8_classifier_core.sv tb/tb_int8_classifier_core.sv
    vvp sim_core.vvp
}