#Requires -Version 7.0
<#
.SYNOPSIS
    Configures a Salesforce Agentic SDLC workspace for greenfield or brownfield delivery.
.DESCRIPTION
    Generic, reusable setup script for VS Code + GitHub Copilot + no-Docker Jira/Git MCP servers.
    Supports interactive or parameterized configuration of sdlc.config.json and optional .env template.
.EXAMPLE
    pwsh -File scripts/Initialize-SDLC.ps1 -Mode brownfield -ProjectName "Acme CRM" -JiraBaseUrl "https://acme.atlassian.net" -BaseBranch master -TargetPrBranch develop
#>
[CmdletBinding()]
param(
    [ValidateSet('brownfield', 'greenfield')]
    [string]$Mode,
    [string]$ProjectName,
    [string]$TargetOrgAlias,
    [string]$ApiVersion = '62.0',
    [string]$BaseBranch,
    [string]$TargetPrBranch,
    [string]$FeatureBranchTemplate,
    [string]$PromotionBranchTemplate,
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
    $defaultBase = if ($Mode -eq 'greenfield') { 'main' } else { 'master' }
    $inputBase = Read-Host "Base branch for creating feature branches [$defaultBase]"
    $BaseBranch = if ($inputBase) { $inputBase } else { $defaultBase }
}
if (-not $TargetPrBranch) {
    $inputPr = Read-Host "Target branch for Pull Requests [develop]"
    $TargetPrBranch = if ($inputPr) { $inputPr } else { 'develop' }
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
if ($TargetOrgAlias) { $cfg.salesforce.targetOrgAlias = $TargetOrgAlias }
$cfg.git.provider = $GitProvider
$cfg.git.baseBranch = $BaseBranch
$cfg.git.targetPrBranch = $TargetPrBranch
if ($FeatureBranchTemplate) { $cfg.git.featureBranchTemplate = $FeatureBranchTemplate }
if ($PromotionBranchTemplate) { $cfg.git.promotionBranchTemplate = $PromotionBranchTemplate }
$cfg.jira.deploymentType = $JiraDeploymentType
$cfg.jira.authType = $JiraAuthType
if ($JiraBaseUrl) { $cfg.jira.baseUrl = $JiraBaseUrl.TrimEnd('/') }
if ($JiraProjectKey) { $cfg.jira.projectKey = $JiraProjectKey.ToUpper() }

$cfg | ConvertTo-Json -Depth 12 | Set-Content -Path $configPath -Encoding UTF8
Write-Host "Wrote sdlc.config.json (mode=$Mode, base=$BaseBranch, prTarget=$TargetPrBranch)" -ForegroundColor Green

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
