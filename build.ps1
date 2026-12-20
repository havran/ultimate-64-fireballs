# Draw the graphics and assemble the game. Needs Python 3.
#   pwsh -File build.ps1
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

function Invoke-Step([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe $arguments failed ($LASTEXITCODE)" }
}

Invoke-Step python @("tools/gen_art.py")
Invoke-Step "tools/64tass/64tass.exe" @("-a", "-q", "main.asm", "-o", "build/fireballs.prg", "-l", "build/fireballs.lbl")
# the same game, timing its ticks (tools/playtest.py --measure)
Invoke-Step "tools/64tass/64tass.exe" @("-a", "-q", "-D", "MEASURE=1", "main.asm", "-o", "build/measure.prg", "-l", "build/measure.lbl")
"fireballs.prg {0} bytes" -f (Get-Item "build/fireballs.prg").Length
