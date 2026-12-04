<#
.SYNOPSIS
    Downloads the pinned Luau toolchain the tests use into tools\bin (Lune runs the tests; luau-compile and luau-ast
    check that every module compiles).

.EXAMPLE
    .\tools\setup.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$root = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$bin = Join-Path $root 'bin'
New-Item -ItemType Directory -Force -Path $bin | Out-Null

$downloads = @(
    @{ Name = 'Lune 0.11.2'; Url = 'https://github.com/lune-org/lune/releases/download/v0.11.2/lune-0.11.2-windows-x86_64.zip'; Check = 'lune.exe' },
    @{ Name = 'Luau 0.748'; Url = 'https://github.com/luau-lang/luau/releases/download/0.748/luau-windows.zip'; Check = 'luau-compile.exe' }
)
foreach ($d in $downloads) {
    if (Test-Path (Join-Path $bin $d.Check)) {
        Write-Host "$($d.Name): already in tools\bin"
        continue
    }
    $zip = Join-Path $bin 'download.zip'
    Write-Host "Downloading $($d.Name)..."
    Invoke-WebRequest -Uri $d.Url -OutFile $zip
    Expand-Archive -Force $zip -DestinationPath $bin
    Remove-Item $zip
}
Write-Host "Tools ready in $bin"
