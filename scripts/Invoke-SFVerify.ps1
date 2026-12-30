#Requires -Version 7.0
<#
.SYNOPSIS
    Runs standardized Salesforce verification for a pipeline stage: dry-run (or real) deploy, Apex tests, and Code Analyzer.
.DESCRIPTION
    The org is resolved from sdlc.config.json pipeline.stages (stage orgAlias) for -TargetBranch
    (default: pipeline.featureTarget). A stage without an org runs static checks only.
    The Apex test level is the stage testLevel, else salesforce.testLevel (legacy configs without a
    pipeline use RunSpecifiedTests when -TestClasses are given).
    -Deploy performs a REAL deployment to the stage org and, on success, records the deployed source
    fingerprint in the workflow state file; the git MCP tools require that record before commit/push
    for stages with requireDeploy. Protected org aliases (salesforce.protectedOrgAliases) are always refused.
.EXAMPLE
    pwsh -File scripts/Invoke-SFVerify.ps1 -TargetBranch qa
    pwsh -File scripts/Invoke-SFVerify.ps1 -TargetBranch main -TestClasses "AccountServiceTest"
    pwsh -File scripts/Invoke-SFVerify.ps1 -TargetBranch main -Deploy -TestClasses "AccountServiceTest"
#>
[CmdletBinding()]
param(
    [string]$TargetBranch = '',
    [string]$TargetOrgAlias = '',
    [string[]]$TestClasses = @(),
    [string]$SourceDir = '',
    [switch]$Deploy,
    [switch]$SkipCodeAnalyzer,
    [switch]$SkipDeployDryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$configPath = Join-Path $repoRoot 'sdlc.config.json'
if (-not (Test-Path $configPath)) {
    throw "Missing sdlc.config.json at $configPath"
}
$cfg = Get-Content $configPath -Raw | ConvertFrom-Json -AsHashtable
$sf = $cfg['salesforce']

# Resolve stage + org
$stage = $null
$pipeline = $cfg['pipeline']
if ($pipeline) {
    $key = if ($TargetBranch) { $TargetBranch } elseif ($pipeline['featureTarget']) { $pipeline['featureTarget'] } else { $pipeline['stages'][0]['name'] }
    $stage = @($pipeline['stages']) | Where-Object { $_['name'] -eq $key -or $_['branch'] -eq $key } | Select-Object -First 1
    if (-not $stage) {
        throw "'$key' is not a pipeline stage. Stages: $((@($pipeline['stages']) | ForEach-Object { $_['branch'] }) -join ', ')"
    }
} elseif ($TargetBranch) {
    throw "-TargetBranch requires a 'pipeline' section in sdlc.config.json."
}

$stageOrg = if ($stage -and $stage['orgAlias']) { [string]$stage['orgAlias'] } else { '' }
$org = if ($TargetOrgAlias) { $TargetOrgAlias } elseif ($stage) { $stageOrg } else { [string]$sf['targetOrgAlias'] }
$stageLabel = if ($stage) { "stage=$($stage['name'])" } else { 'legacy config' }

if ($org -and (@($sf['protectedOrgAliases']) -contains $org)) {
    throw "SAFETY BLOCK: Refusing to run verification/deploy commands against protected org alias '$org'."
}

$sourcePaths = @($sf['sourcePaths'])
$src = if ($SourceDir) { $SourceDir } else { $sourcePaths[0] }
$minCov = [int]$sf['minimumCodeCoverage']
# Same rule as the git MCP deploy check: stage testLevel, else salesforce.testLevel.
$testLevel = if ($stage -and $stage['testLevel']) { [string]$stage['testLevel'] } else { [string]$sf['testLevel'] }
if (-not $stage -and $TestClasses.Count -gt 0) { $testLevel = 'RunSpecifiedTests' }
if (-not $testLevel) { $testLevel = if ($TestClasses.Count -gt 0) { 'RunSpecifiedTests' } else { 'RunLocalTests' } }
if ($TestClasses.Count -gt 0 -and $testLevel -ne 'RunSpecifiedTests') {
    Write-Host "Configured test level is $testLevel; -TestClasses are not passed to the deploy." -ForegroundColor Yellow
}
if ($testLevel -eq 'RunSpecifiedTests' -and $TestClasses.Count -eq 0) {
    # The Salesforce CLI rejects RunSpecifiedTests without --tests.
    Write-Host "No -TestClasses given; using RunLocalTests instead of RunSpecifiedTests." -ForegroundColor Yellow
    $testLevel = 'RunLocalTests'
}

Write-Host "`n=== Salesforce Verification ($stageLabel | org=$(if ($org) { $org } else { '(none)' }) | testLevel=$testLevel | mode=$($cfg['project']['mode'])) ===" -ForegroundColor Cyan

function Get-SourceFingerprint {
    # Pin the config to this repo so the hash matches what the git MCP server computes.
    $previous = $env:SDLC_CONFIG_PATH
    $env:SDLC_CONFIG_PATH = $configPath
    try {
        $out = & node (Join-Path $repoRoot 'mcp-servers/shared/source-fingerprint.js')
        if ($LASTEXITCODE -ne 0) { throw 'Could not compute source fingerprint (node + git required).' }
    } finally {
        $env:SDLC_CONFIG_PATH = $previous
    }
    return ($out | ConvertFrom-Json)
}

function Save-Deployment([hashtable]$Record) {
    $rel = if ($cfg['workflow'] -and $cfg['workflow']['stateFilePath']) { $cfg['workflow']['stateFilePath'] } else { '.sdlc/state/current-story.json' }
    $file = [System.IO.Path]::GetFullPath((Join-Path $repoRoot $rel))
    if (-not $file.StartsWith($repoRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "workflow.stateFilePath must stay inside the project root."
    }
    $state = if (Test-Path $file) { Get-Content $file -Raw | ConvertFrom-Json -AsHashtable } else { [ordered]@{} }
    $state['deployment'] = $Record
    $state['updatedAt'] = (Get-Date).ToUniversalTime().ToString('o')
    New-Item -ItemType Directory -Path (Split-Path $file) -Force | Out-Null
    $state | ConvertTo-Json -Depth 20 | Set-Content -Path $file -Encoding utf8NoBOM
    Write-Host "Recorded deployment in $rel" -ForegroundColor Green
}

# 1. Deploy (real, -Deploy) or dry-run validation
if ($Deploy) {
    if (-not $stage) { throw '-Deploy requires a pipeline stage (-TargetBranch).' }
    if ($TargetOrgAlias -and $TargetOrgAlias -ne $stageOrg) { throw "-Deploy always uses the stage org ('$stageOrg'); do not override -TargetOrgAlias." }
    if ($SourceDir) { throw '-Deploy deploys all salesforce.sourcePaths; -SourceDir is not allowed.' }
    if (-not $org) { throw "Stage '$($stage['name'])' has no orgAlias; nothing to deploy to." }

    $existing = @($sourcePaths | Where-Object { Test-Path (Join-Path $repoRoot $_) })
    if ($existing.Count -eq 0) { throw "No source directories found: $($sourcePaths -join ', ')" }
    $branch = (& git -C $repoRoot rev-parse --abbrev-ref HEAD).Trim()
    $before = Get-SourceFingerprint

    $deployArgs = @('project', 'deploy', 'start', '--target-org', $org, '--test-level', $testLevel, '--wait', '60')
    foreach ($p in $existing) { $deployArgs += @('--source-dir', $p) }
    if ($testLevel -eq 'RunSpecifiedTests' -and $TestClasses.Count -gt 0) { $deployArgs += @('--tests') + $TestClasses }
    Write-Host "`n[1/2] DEPLOYING: sf $($deployArgs -join ' ')" -ForegroundColor Cyan
    & sf @deployArgs
    $ok = ($LASTEXITCODE -eq 0)
    $after = Get-SourceFingerprint
    if ($ok -and $after.fingerprint -ne $before.fingerprint) {
        throw 'Source files changed during deployment; re-run the deployment.'
    }
    Save-Deployment ([ordered]@{
        stage        = $stage['name']
        stageBranch  = $stage['branch']
        orgAlias     = $org
        sourceBranch = $branch
        status       = if ($ok) { 'Succeeded' } else { 'Failed' }
        fingerprint  = $before.fingerprint
        fileCount    = $before.fileCount
        testLevel    = $testLevel
        deployedAt   = (Get-Date).ToUniversalTime().ToString('o')
    })
    if (-not $ok) { throw "Salesforce deployment to '$org' failed (exit code $LASTEXITCODE). Fix and redeploy before commit/push." }
} elseif (-not $org) {
    Write-Host "[1/2] [SKIPPED] No org for $stageLabel - dry-run deploy and Apex tests skipped; static checks only." -ForegroundColor Yellow
} elseif (-not $SkipDeployDryRun) {
    if (Test-Path (Join-Path $repoRoot $src)) {
        $deployArgs = @(
            'project', 'deploy', 'start',
            '--source-dir', $src,
            '--target-org', $org,
            '--dry-run',
            '--test-level', $testLevel,
            '--wait', '30'
        )
        if ($testLevel -eq 'RunSpecifiedTests' -and $TestClasses.Count -gt 0) {
            $deployArgs += @('--tests') + $TestClasses
        }
        Write-Host "`n[1/2] Running: sf $($deployArgs -join ' ')" -ForegroundColor Cyan
        & sf @deployArgs
        if ($LASTEXITCODE -ne 0) {
            throw "Salesforce dry-run deploy failed (exit code $LASTEXITCODE)."
        }
    } else {
        Write-Host "[1/2] [SKIPPED] Source directory not found: $src" -ForegroundColor Yellow
    }
}

# 2. Salesforce Code Analyzer (optional if plugin installed)
if (-not $SkipCodeAnalyzer -and $sf['codeAnalyzer'] -and $sf['codeAnalyzer']['enabled']) {
    if (Test-Path (Join-Path $repoRoot $src)) {
        Write-Host "`n[2/2] Running Salesforce Code Analyzer on $src ..." -ForegroundColor Cyan
        & sf code-analyzer run --target $src --view table
        if ($LASTEXITCODE -ne 0) {
            Write-Host "WARNING: Code Analyzer reported findings or is not installed. Review above output." -ForegroundColor Yellow
        }
    } else {
        Write-Host "[2/2] [SKIPPED] Source directory not found: $src" -ForegroundColor Yellow
    }
}

Write-Host "`nVerification complete. Confirm code coverage >= $minCov% before marking Changes OK." -ForegroundColor Green
