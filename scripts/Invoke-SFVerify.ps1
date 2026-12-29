#Requires -Version 7.0
<#
.SYNOPSIS
    Runs standardized Salesforce verification: dry-run deploy, Apex tests, and Code Analyzer.
.DESCRIPTION
    Enforces production-org safety guardrails defined in sdlc.config.json (protectedOrgAliases).
.EXAMPLE
    pwsh -File scripts/Invoke-SFVerify.ps1 -TestClasses "AccountServiceTest,AccountTriggerTest"
#>
[CmdletBinding()]
param(
    [string]$TargetOrgAlias = '',
    [string[]]$TestClasses = @(),
    [string]$SourceDir = '',
    [switch]$SkipCodeAnalyzer,
    [switch]$SkipDeployDryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
$configPath = Join-Path $repoRoot 'sdlc.config.json'
if (-not (Test-Path $configPath)) {
    throw "Missing sdlc.config.json at $configPath"
}
$cfg = Get-Content $configPath -Raw | ConvertFrom-Json

$org = if ($TargetOrgAlias) { $TargetOrgAlias } else { $cfg.salesforce.targetOrgAlias }
if (-not $org) {
    Write-Host "[SKIPPED] No targetOrgAlias configured in sdlc.config.json or passed via -TargetOrgAlias." -ForegroundColor Yellow
    Write-Host "          Authenticate with 'sf org login web --alias <sandbox-alias>' to enable live org verification."
    exit 0
}

$protected = @($cfg.salesforce.protectedOrgAliases)
if ($protected -contains $org) {
    throw "SAFETY BLOCK: Refusing to run verification/deploy commands against protected org alias '$org'."
}

$src = if ($SourceDir) { $SourceDir } else { $cfg.salesforce.sourcePaths[0] }
$minCov = [int]$cfg.salesforce.minimumCodeCoverage
$testLevel = if ($TestClasses.Count -gt 0) { 'RunSpecifiedTests' } else { $cfg.salesforce.testLevel }

Write-Host "`n=== Salesforce Verification ($org | mode=$($cfg.project.mode)) ===" -ForegroundColor Cyan

# 1. Dry-run deploy validation
if (-not $SkipDeployDryRun) {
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
if (-not $SkipCodeAnalyzer -and $cfg.salesforce.codeAnalyzer.enabled) {
    if (Test-Path (Join-Path $repoRoot $src)) {
        Write-Host "`n[2/2] Running Salesforce Code Analyzer on $src ..." -ForegroundColor Cyan
        & sf code-analyzer run --target $src --view table
        if ($LASTEXITCODE -ne 0) {
            Write-Host "WARNING: Code Analyzer reported findings or is not installed. Review above output." -ForegroundColor Yellow
        }
    }
}

Write-Host "`nVerification complete. Confirm code coverage >= $minCov% before marking Changes OK." -ForegroundColor Green
