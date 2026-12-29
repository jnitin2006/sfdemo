#Requires -Version 7.0
<#
.SYNOPSIS
    Scans Salesforce source directories to build a reusable component inventory catalog.
.DESCRIPTION
    Supports Step 9 ("Scan org / Find reusable items") of the Agentic SDLC workflow.
    Reads sourcePaths and reuseScan settings from sdlc.config.json and outputs JSON or Markdown.
.EXAMPLE
    pwsh -File scripts/Scan-SalesforceReuse.ps1 -OutputFormat markdown -OutFile .sdlc/reports/reuse-catalog.md
#>
[CmdletBinding()]
param(
    [ValidateSet('json', 'markdown')]
    [string]$OutputFormat = 'markdown',
    [string]$OutFile = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
$configPath = Join-Path $repoRoot 'sdlc.config.json'
$sourcePaths = @('force-app/main/default')

if (Test-Path $configPath) {
    $cfg = Get-Content $configPath -Raw | ConvertFrom-Json
    if ($cfg.salesforce.sourcePaths) {
        $sourcePaths = @($cfg.salesforce.sourcePaths)
    }
}

$catalog = [ordered]@{
    generatedAt      = (Get-Date).ToUniversalTime().ToString('o')
    sourcePaths      = $sourcePaths
    classes          = @()
    triggers         = @()
    lwc              = @()
    aura             = @()
    flows            = @()
    objects          = @()
    customMetadata   = @()
    labels           = @()
    permissionsets   = @()
    permissionsetgroups = @()
    namedCredentials = @()
}

foreach ($rel in $sourcePaths) {
    $base = Join-Path $repoRoot $rel
    if (-not (Test-Path $base)) { continue }

    # Apex Classes (extract sharing & public role tags)
    $clsDir = Join-Path $base 'classes'
    if (Test-Path $clsDir) {
        $catalog.classes += Get-ChildItem $clsDir -Filter '*.cls' | ForEach-Object {
            $txt = Get-Content $_.FullName -Raw
            $sharing = if ($txt -match '\bwith\s+sharing\b') { 'with sharing' }
                       elseif ($txt -match '\binherited\s+sharing\b') { 'inherited sharing' }
                       elseif ($txt -match '\bwithout\s+sharing\b') { 'without sharing' }
                       else { 'unspecified' }
            $role = if ($_.BaseName -match 'Test$') { 'Test' }
                    elseif ($_.BaseName -match 'Service$') { 'Service' }
                    elseif ($_.BaseName -match 'Selector$') { 'Selector' }
                    elseif ($_.BaseName -match 'Domain$') { 'Domain' }
                    elseif ($_.BaseName -match 'Handler$') { 'TriggerHandler' }
                    elseif ($_.BaseName -match 'Controller$') { 'Controller' }
                    elseif ($_.BaseName -match '(Util|Helper)$') { 'Utility' }
                    else { 'General' }
            [ordered]@{ name = $_.BaseName; role = $role; sharing = $sharing; path = [System.IO.Path]::GetRelativePath($repoRoot, $_.FullName) }
        }
    }

    # Apex Triggers (extract sObject)
    $trgDir = Join-Path $base 'triggers'
    if (Test-Path $trgDir) {
        $catalog.triggers += Get-ChildItem $trgDir -Filter '*.trigger' | ForEach-Object {
            $first = (Get-Content $_.FullName -TotalCount 10) -join ' '
            $obj = if ($first -match 'trigger\s+\w+\s+on\s+(\w+)') { $Matches[1] } else { 'unknown' }
            [ordered]@{ name = $_.BaseName; sObject = $obj; path = [System.IO.Path]::GetRelativePath($repoRoot, $_.FullName) }
        }
    }

    # LWC & Aura bundles
    foreach ($ui in @('lwc', 'aura')) {
        $uiDir = Join-Path $base $ui
        if (Test-Path $uiDir) {
            $catalog[$ui] += Get-ChildItem $uiDir -Directory | Where-Object { $_.Name -notmatch '^__' } | ForEach-Object { $_.Name }
        }
    }

    # Flows
    $flowDir = Join-Path $base 'flows'
    if (Test-Path $flowDir) {
        $catalog.flows += Get-ChildItem $flowDir -Filter '*.flow-meta.xml' | ForEach-Object { $_.Name -replace '\.flow-meta\.xml$', '' }
    }

    # Objects & field counts
    $objDir = Join-Path $base 'objects'
    if (Test-Path $objDir) {
        $catalog.objects += Get-ChildItem $objDir -Directory | ForEach-Object {
            $fDir = Join-Path $_.FullName 'fields'
            $vDir = Join-Path $_.FullName 'validationRules'
            [ordered]@{
                name            = $_.Name
                fieldCount      = if (Test-Path $fDir) { @(Get-ChildItem $fDir -Filter '*.field-meta.xml').Count } else { 0 }
                validationRules = if (Test-Path $vDir) { @(Get-ChildItem $vDir -Filter '*.validationRule-meta.xml').Count } else { 0 }
            }
        }
    }

    # Simple name-based metadata directories
    foreach ($pair in @(
        @{ key = 'customMetadata'; dir = 'customMetadata'; ext = '.md-meta.xml' },
        @{ key = 'permissionsets'; dir = 'permissionsets'; ext = '.permissionset-meta.xml' },
        @{ key = 'permissionsetgroups'; dir = 'permissionsetgroups'; ext = '.permissionsetgroup-meta.xml' },
        @{ key = 'namedCredentials'; dir = 'namedCredentials'; ext = '.namedCredential-meta.xml' }
    )) {
        $d = Join-Path $base $pair.dir
        if (Test-Path $d) {
            $catalog[$pair.key] += Get-ChildItem $d -Filter "*$($pair.ext)" | ForEach-Object { $_.Name -replace [regex]::Escape($pair.ext) + '$', '' }
        }
    }

    # Custom Labels
    $lblFile = Join-Path $base 'labels\CustomLabels.labels-meta.xml'
    if (Test-Path $lblFile) {
        [xml]$xml = Get-Content $lblFile
        $catalog.labels += @($xml.CustomLabels.labels | ForEach-Object { $_.fullName })
    }
}

$output = if ($OutputFormat -eq 'json') {
    $catalog | ConvertTo-Json -Depth 6
} else {
    $lines = @(
        "# Salesforce Reuse Discovery Catalog"
        ""
        "- Generated: $($catalog.generatedAt)"
        "- Source Paths: $($catalog.sourcePaths -join ', ')"
        ""
        "## Summary Counts"
        "| Category | Count |"
        "|----------|-------|"
        "| Apex Classes | $(@($catalog.classes).Count) |"
        "| Apex Triggers | $(@($catalog.triggers).Count) |"
        "| LWC Bundles | $(@($catalog.lwc).Count) |"
        "| Aura Bundles | $(@($catalog.aura).Count) |"
        "| Flows | $(@($catalog.flows).Count) |"
        "| Objects | $(@($catalog.objects).Count) |"
        "| Custom Metadata Records | $(@($catalog.customMetadata).Count) |"
        "| Custom Labels | $(@($catalog.labels).Count) |"
        "| Permission Sets | $(@($catalog.permissionsets).Count) |"
        "| Permission Set Groups | $(@($catalog.permissionsetgroups).Count) |"
        "| Named Credentials | $(@($catalog.namedCredentials).Count) |"
    )
    if (@($catalog.triggers).Count -gt 0) {
        $lines += @("", "## Triggers (Check for Duplicates!)")
        $catalog.triggers | ForEach-Object { $lines += "- **$($_.name)** on ``$($_.sObject)``" }
    }
    if (@($catalog.classes).Count -gt 0) {
        $lines += @("", "## Apex Classes")
        $catalog.classes | ForEach-Object { $lines += "- **$($_.name)** ($($_.role), ``$($_.sharing)``)" }
    }
    $lines -join "`n"
}

if ($OutFile) {
    $dest = if ([System.IO.Path]::IsPathRooted($OutFile)) { $OutFile } else { Join-Path $repoRoot $OutFile }
    New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
    Set-Content -Path $dest -Value $output -Encoding UTF8
    Write-Host "Wrote reuse catalog -> $dest" -ForegroundColor Green
} else {
    Write-Output $output
}
