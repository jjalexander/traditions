# Builds the game (optimised for speed) into bin/traditions-private.exe, then
# starts it with the live API and the truce settings. Arguments given to the
# script are passed on to the game after the defaults, e.g.
#   tools/build_and_run.ps1 --vsync
#
# The script's own parameters are named only, so a bare argument (such as
# `--vsync` or a value after it) is never taken for -Game or -TruceSoldiers.
[CmdletBinding(PositionalBinding = $false)]
param(
	[string]$Game = "D:/GOG Games/Cultures",
	[int]$Api = 8765,
	[int]$TruceSoldiers = 30,
	[Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $root "bin/traditions-private.exe"

Push-Location $root
try {
	New-Item -ItemType Directory -Force (Join-Path $root "bin") | Out-Null
	Write-Host "Building $exe ..."
	odin build src -collection:traditions=src "-out:$exe" -o:speed
	if ($LASTEXITCODE -ne 0) { throw "Build failed (exit $LASTEXITCODE)." }

	$gameArgs = @("--game", $Game, "--api", $Api, "--truce-soldiers", $TruceSoldiers) + $Rest
	Write-Host "Starting: $exe $($gameArgs -join ' ')"
	& $exe @gameArgs
	exit $LASTEXITCODE
} finally {
	Pop-Location
}
