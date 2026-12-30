#Requires -Version 7.0
<#
.SYNOPSIS
    Configures a Salesforce Agentic SDLC workspace for greenfield or brownfield delivery.
.DESCRIPTION
    Generic, reusable setup script for VS Code + GitHub Copilot + no-Docker Jira/Git MCP servers.
    Supports interactive or parameterized configuration of sdlc.config.json and optional .env template.
.EXAMPLE
    pwsh -File scripts/Initialize-SDLC.ps1 -Mode brownfield -ProjectName "Acme CRM" -JiraBaseUrl "https://acme.atlassian.net" -BaseBranch main -TargetPrBranch qa -ReleaseOrgAlias demo_sf_dev -ReleaseTestLevel RunLocalTests
.NOTES
    Builds pipeline.stages: TargetPrBranch (feature PR stage, org = -TargetOrgAlias) and, when it differs from
    BaseBranch, a release stage for BaseBranch (org = -ReleaseOrgAlias) fed by cherry-picks from TargetPrBranch.
    -TargetTestLevel / -ReleaseTestLevel set each stage's Apex test level (default: salesforce.testLevel).
#>
[CmdletBinding()]
param(
    [ValidateSet('brownfield', 'greenfield')]
    [string]$Mode,
    [string]$ProjectName,
    [string]$TargetOrgAlias,
    [string]$ApiVersion = '67.0',
    [string]$BaseBranch,
    [string]$TargetPrBranch,
    [string]$ReleaseOrgAlias,
    [ValidateSet('NoTestRun', 'RunSpecifiedTests', 'RunLocalTests', 'RunAllTestsInOrg')]
    [string]$TargetTestLevel,
    [ValidateSet('NoTestRun', 'RunSpecifiedTests', 'RunLocalTests', 'RunAllTestsInOrg')]
    [string]$ReleaseTestLevel,
    [string]$FeatureBranchTemplate,
    [string]$ReleaseBranchTemplate = 'release/{source}-{target}-{dateIso}-{time}',
    [ValidateSet('auto', 'github', 'gitlab', 'bitbucket', 'bitbucket-server', 'azure-devops', 'generic')]
    [string]$GitProvider = 'auto',
    [ValidateSet('cloud', 'server', 'datacenter')]
    [string]$JiraDeploymentType = 'cloud',
    [ValidateSet('auto', 'basic', 'bearer')]
    [string]$JiraAuthType = 'auto',
    [string]$JiraBaseUrl,
    [string]$JiraProjectKey,
    [switch]$CreateEnvFile,
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
$configPath = Join-Path $repoRoot 'sdlc.config.json'

Write-Host "`n=== Salesforce Agentic SDLC Setup ===" -ForegroundColor Cyan

# Prompt interactively if key options are omitted
if (-not $Mode) {
    $choice = Read-Host "Select implementation mode [1=brownfield (default), 2=greenfield]"
    $Mode = if ($choice -eq '2') { 'greenfield' } else { 'brownfield' }
}
if (-not $ProjectName) {
    $ProjectName = Read-Host "Project name (e.g., Enterprise CRM)"
    if (-not $ProjectName) { $ProjectName = "Salesforce Project ($Mode)" }
}
if (-not $BaseBranch) {
    $inputBase = Read-Host "Base branch for creating feature branches [main]"
    $BaseBranch = if ($inputBase) { $inputBase } else { 'main' }
}
if (-not $TargetPrBranch) {
    $inputPr = Read-Host "Branch that feature-branch Pull Requests target [qa]"
    $TargetPrBranch = if ($inputPr) { $inputPr } else { 'qa' }
}

$presetPath = Join-Path $repoRoot "config\presets\$Mode.sdlc.config.json"
if (-not (Test-Path $presetPath)) {
    throw "Preset file not found: $presetPath"
}

if ((Test-Path $configPath) -and -not $Force) {
    $backup = "$configPath.bak"
    Copy-Item $configPath $backup -Force
    Write-Host "Backed up existing sdlc.config.json -> sdlc.config.json.bak" -ForegroundColor Yellow
}

$cfg = Get-Content $presetPath -Raw | ConvertFrom-Json
$cfg.'$schema' = './sdlc.config.schema.json'
$cfg.project.name = $ProjectName
$cfg.project.mode = $Mode
$cfg.salesforce.apiVersion = $ApiVersion
$cfg.git.provider = $GitProvider
$cfg.pipeline.baseBranch = $BaseBranch
$cfg.pipeline.featureTarget = $TargetPrBranch
if ($FeatureBranchTemplate) { $cfg.pipeline.featureBranchTemplate = $FeatureBranchTemplate }
$stages = @([ordered]@{ name = $TargetPrBranch; branch = $TargetPrBranch; orgAlias = "$TargetOrgAlias" })
if ($TargetTestLevel) {
    if (-not $TargetOrgAlias) { throw '-TargetTestLevel needs -TargetOrgAlias (Apex tests run in an org).' }
    $stages[0].testLevel = $TargetTestLevel
}
if ($TargetPrBranch -ne $BaseBranch) {
    $releaseStage = [ordered]@{
        name      = $BaseBranch
        branch    = $BaseBranch
        orgAlias  = "$ReleaseOrgAlias"
    }
    if ($ReleaseTestLevel) {
        if (-not $ReleaseOrgAlias) { throw '-ReleaseTestLevel needs -ReleaseOrgAlias (Apex tests run in an org).' }
        $releaseStage.testLevel = $ReleaseTestLevel
    }
    $releaseStage.promoteVia = [ordered]@{
        type           = 'release'
        createFrom     = $BaseBranch
        cherryPickFrom = $TargetPrBranch
        branchTemplate = $ReleaseBranchTemplate
    }
    $stages += $releaseStage
} elseif ($ReleaseTestLevel) {
    throw '-ReleaseTestLevel needs a release stage (TargetPrBranch different from BaseBranch).'
}
$cfg.pipeline.stages = $stages
$cfg.jira.deploymentType = $JiraDeploymentType
$cfg.jira.authType = $JiraAuthType
if ($JiraBaseUrl) { $cfg.jira.baseUrl = $JiraBaseUrl.TrimEnd('/') }
if ($JiraProjectKey) { $cfg.jira.projectKey = $JiraProjectKey.ToUpper() }

$cfg | ConvertTo-Json -Depth 12 | Set-Content -Path $configPath -Encoding UTF8
Write-Host "Wrote sdlc.config.json (mode=$Mode, base=$BaseBranch, featureTarget=$TargetPrBranch, stages=$(($stages | ForEach-Object { $_.branch }) -join ' -> '))" -ForegroundColor Green

# Optional local git-ignored .env creation (never puts secrets into git)
$envExample = Join-Path $repoRoot '.env.example'
$envFile = Join-Path $repoRoot '.env'
if ($CreateEnvFile -and -not (Test-Path $envFile) -and (Test-Path $envExample)) {
    Copy-Item $envExample $envFile
    Write-Host "Created git-ignored .env from .env.example — fill in YOUR personal credentials." -ForegroundColor Green
} elseif (Test-Path $envFile) {
    Write-Host ".env already exists (left untouched)." -ForegroundColor Yellow
}

# Ensure runtime state directory exists
New-Item -ItemType Directory -Path (Join-Path $repoRoot '.sdlc\state') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $repoRoot '.sdlc\reports') -Force | Out-Null

Write-Host "`nNext steps:" -ForegroundColor Cyan
Write-Host "  1. Run: pwsh -File scripts/Test-SDLCSetup.ps1"
Write-Host "  2. Authenticate Salesforce CLI: sf org login web --alias <your-sandbox-alias>"
Write-Host "  3. Open this folder in VS Code and allow MCP servers (enter YOUR Jira & Git tokens when prompted)."
Write-Host "  4. In Copilot Chat, select @sf-sdlc-orchestrator or run /sdlc-start."
