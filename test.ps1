<#
.SYNOPSIS
    Builds the plugin and runs every test: the lint (every module compiles, no missing imports) and every scenario in a
    mock Roblox Studio, checked against the goldens and the geometric checks, with pictures in tests\output.

.PARAMETER Filter
    Only scenarios whose name contains this text (e.g. "junction_"), or any of several (e.g. "junction_,ramp_").

.PARAMETER Update
    Write the goldens from this run: after a change you meant to make, once its pictures (tests\output) look right.

.PARAMETER Fast
    No pictures.

.EXAMPLE
    .\test.ps1
    .\test.ps1 -Filter ramp_
    .\test.ps1 -Filter junction_,ramp_
    .\test.ps1 -Update
#>
[CmdletBinding()]
param(
    [string[]]$Filter = @(),
    [switch]$Update,
    [switch]$Fast
)

$ErrorActionPreference = 'Stop'
$root = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
Set-Location $root
$lune = Join-Path $root 'tools\bin\lune.exe'
if (-not (Test-Path $lune) -or -not (Test-Path (Join-Path $root 'tools\bin\luau-ast.exe'))) {
    & (Join-Path $root 'tools\setup.ps1')
}

& (Join-Path $root 'build.ps1')

& $lune run tests/lint
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$runArgs = @()
if ($Update) { $runArgs += '--update' }
if ($Fast) { $runArgs += '--fast' }
# (comma-separated too: powershell -File passes "a,b" as one string)
$runArgs += @($Filter | ForEach-Object { $_ -split ',' } | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })
& $lune run tests/run -- @runArgs
exit $LASTEXITCODE
