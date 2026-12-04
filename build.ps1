<#
.SYNOPSIS
    Builds the Road Builder plugin (build\RoadBuilder.rbxmx) from src\, and optionally installs it.

.DESCRIPTION
    src\init.server.lua becomes the plugin's Script (named RoadBuilder) and every other src\*.lua a ModuleScript child of
    it, named after its file - the same model Rojo builds from default.project.json. No tools needed beyond PowerShell.

.PARAMETER Install
    Also copies the built plugin into Studio's local Plugins folder (restart Studio, or reload plugins, to load it).

.PARAMETER Output
    Where to write the plugin model (default: build\RoadBuilder.rbxmx).

.EXAMPLE
    .\build.ps1 -Install
#>
[CmdletBinding()]
param(
    [switch]$Install,
    [string]$Output = ''
)

$ErrorActionPreference = 'Stop'
$root = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $Output) { $Output = Join-Path $root 'build\RoadBuilder.rbxmx' }
$src = Join-Path $root 'src'
$entryFile = Join-Path $src 'init.server.lua'
if (-not (Test-Path $entryFile)) { throw "Missing $entryFile" }
if (Get-ChildItem $src -Directory) { throw "src\ must be flat: every module is a direct child of the plugin script." }

function Read-Source([string]$path) {
    $text = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
    $text = $text.Replace("`r`n", "`n")
    if ($text -match '[\x00-\x08\x0B\x0C\x0E-\x1F]') { throw "$path contains a control character XML can't hold." }
    # (CDATA can't hold ']]>': split it across two sections)
    return '<![CDATA[' + $text.Replace(']]>', ']]]]><![CDATA[>') + ']]>'
}

function Escape-Xml([string]$s) { return [System.Security.SecurityElement]::Escape($s) }

$modules = Get-ChildItem $src -File -Filter '*.lua' |
    Where-Object { $_.Name -ne 'init.server.lua' } |
    Sort-Object { $_.BaseName } -Culture ([System.Globalization.CultureInfo]::InvariantCulture)
$names = @{}
foreach ($m in $modules) {
    if ($names.ContainsKey($m.BaseName.ToLowerInvariant())) { throw "Two modules named $($m.BaseName)" }
    $names[$m.BaseName.ToLowerInvariant()] = $true
}

$sb = New-Object System.Text.StringBuilder
[void]$sb.Append("<roblox version=`"4`">`n")
[void]$sb.Append("`t<Item class=`"Script`" referent=`"RBX0`">`n`t`t<Properties>`n")
[void]$sb.Append("`t`t`t<string name=`"Name`">RoadBuilder</string>`n")
[void]$sb.Append("`t`t`t<ProtectedString name=`"Source`">" + (Read-Source $entryFile) + "</ProtectedString>`n")
[void]$sb.Append("`t`t</Properties>`n")
$ref = 1
foreach ($m in $modules) {
    [void]$sb.Append("`t`t<Item class=`"ModuleScript`" referent=`"RBX$ref`">`n`t`t`t<Properties>`n")
    [void]$sb.Append("`t`t`t`t<string name=`"Name`">" + (Escape-Xml $m.BaseName) + "</string>`n")
    [void]$sb.Append("`t`t`t`t<ProtectedString name=`"Source`">" + (Read-Source $m.FullName) + "</ProtectedString>`n")
    [void]$sb.Append("`t`t`t</Properties>`n`t`t</Item>`n")
    $ref++
}
[void]$sb.Append("`t</Item>`n</roblox>`n")

$outDir = Split-Path -Parent $Output
if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }
[System.IO.File]::WriteAllText($Output, $sb.ToString(), (New-Object System.Text.UTF8Encoding $false))
Write-Host ("Built {0} (RoadBuilder script + {1} modules)" -f $Output, $modules.Count)

if ($Install) {
    $plugins = Join-Path $env:LOCALAPPDATA 'Roblox\Plugins'
    if (-not (Test-Path $plugins)) { New-Item -ItemType Directory -Path $plugins | Out-Null }
    Copy-Item -Force $Output (Join-Path $plugins 'RoadBuilder.rbxmx')
    Write-Host "Installed to $plugins\RoadBuilder.rbxmx - restart Studio (or reload plugins) to load it."
    foreach ($old in @('road_builder.lua', 'road_builder.luau', 'RoadBuilder.lua')) {
        if (Test-Path (Join-Path $plugins $old)) {
            Write-Warning "The old single-script plugin $old is also in $plugins - remove it, or Studio loads the plugin twice."
        }
    }
}
