# From PowerShell, run .\smartpro.ps1 setup once, then .\smartpro.ps1 run --no-sd
$ErrorActionPreference = 'Stop'
$distribution = if ($env:SMARTPRO_DISTRO) { $env:SMARTPRO_DISTRO } else { 'archlinux' }
Push-Location -LiteralPath $PSScriptRoot
try {
    $cfw = if ($env:SMARTPRO_CFW) { $env:SMARTPRO_CFW } else { [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\TrimUICFW')) }
    & wsl.exe -d $distribution --exec env "CFW_WINDOWS=$cfw" bash scripts/wsl-host.sh @args
    $result = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $result
