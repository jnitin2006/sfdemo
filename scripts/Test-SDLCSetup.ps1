#Requires -Version 7.0
<#
.SYNOPSIS
    Validates local prerequisites, sdlc.config.json, skills, and both no-Docker MCP servers.
.DESCRIPTION
    Performs a live stdio JSON-RPC 2.0 handshake (initialize + tools/list) against
    jira-mcp and git-mcp without requiring Docker or printing any secrets.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Continue'

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
$failures = 0

function Write-Check([string]$Name, [bool]$Ok, [string]$Detail) {
    $label = if ($Ok) { 'PASS' } else { 'FAIL' }
    $color = if ($Ok) { 'Green' } else { 'Red' }
    Write-Host ("[{0}] {1,-32} {2}" -f $label, $Name, $Detail) -ForegroundColor $color
    if (-not $Ok) { $script:failures++ }
}

Write-Host "`n=== Salesforce Agentic SDLC Diagnostics ===" -ForegroundColor Cyan

# 1. Check required runtimes
foreach ($tool in @('node', 'git', 'sf', 'pwsh', 'python')) {
    $cmd = Get-Command $tool -ErrorAction SilentlyContinue
    if ($cmd) {
        $ver = try { (& $tool --version 2>&1 | Select-Object -First 1) } catch { 'detected' }
        Write-Check "Runtime: $tool" $true "$ver"
    } else {
        Write-Check "Runtime: $tool" ($tool -eq 'python') "Not found on PATH"
    }
}

# 2. Validate sdlc.config.json
$configPath = Join-Path $repoRoot 'sdlc.config.json'
if (Test-Path $configPath) {
    try {
        $cfg = Get-Content $configPath -Raw | ConvertFrom-Json
        if ($cfg.PSObject.Properties['pipeline']) {
            $stages = @($cfg.pipeline.stages)
            $ok = ($cfg.project.mode -in @('brownfield', 'greenfield')) -and $cfg.pipeline.baseBranch -and $stages.Count -gt 0
            $flow = ($stages | ForEach-Object { if ($_.PSObject.Properties['orgAlias'] -and $_.orgAlias) { "$($_.branch)[$($_.orgAlias)]" } else { $_.branch } }) -join ' -> '
            Write-Check 'Config: sdlc.config.json' $ok "mode=$($cfg.project.mode), base=$($cfg.pipeline.baseBranch), stages=$flow"
        } else {
            $ok = ($cfg.project.mode -in @('brownfield', 'greenfield')) -and $cfg.git.baseBranch -and $cfg.git.targetPrBranch
            Write-Check 'Config: sdlc.config.json' $ok "mode=$($cfg.project.mode), base=$($cfg.git.baseBranch), prTarget=$($cfg.git.targetPrBranch) (legacy)"
        }
    } catch {
        Write-Check 'Config: sdlc.config.json' $false "Invalid JSON: $_"
    }
} else {
    Write-Check 'Config: sdlc.config.json' $false 'Missing sdlc.config.json'
}

# 3. Validate .vscode/mcp.json & skills count
$mcpJsonPath = Join-Path $repoRoot '.vscode\mcp.json'
Write-Check 'VS Code: .vscode/mcp.json' (Test-Path $mcpJsonPath) $mcpJsonPath

$skillFiles = Get-ChildItem (Join-Path $repoRoot '.github\skills') -Filter 'SKILL.md' -Recurse -ErrorAction SilentlyContinue
Write-Check 'Copilot Skills' ($skillFiles.Count -gt 0) "$($skillFiles.Count) SKILL.md files found"

$agentFiles = Get-ChildItem (Join-Path $repoRoot '.github\agents') -Filter '*.agent.md' -ErrorAction SilentlyContinue
Write-Check 'Copilot Agents' ($agentFiles.Count -gt 0) "$($agentFiles.Count) agent files found"

$promptFiles = Get-ChildItem (Join-Path $repoRoot '.github\prompts') -Filter '*.prompt.md' -ErrorAction SilentlyContinue
Write-Check 'Copilot Prompts' ($promptFiles.Count -gt 0) "$($promptFiles.Count) prompt files found"

# 4. Probe MCP servers via stdio JSON-RPC 2.0 handshake
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
    $payload = @(
        '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"sdlc-healthcheck","version":"1.0"}}}'
        '{"jsonrpc":"2.0","method":"notifications/initialized"}'
        '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
    ) -join "`n"

    foreach ($srv in @('jira-mcp', 'git-mcp')) {
        $entry = Join-Path $repoRoot "mcp-servers\$srv\index.js"
        if (-not (Test-Path $entry)) {
            Write-Check "MCP: $srv" $false "Missing $entry"
            continue
        }
        try {
            $output = ($payload | & node $entry 2>$null)
            $toolsLine = $output | Where-Object { $_ -match '"id":2' } | Select-Object -First 1
            if ($toolsLine) {
                $parsed = $toolsLine | ConvertFrom-Json
                $count = @($parsed.result.tools).Count
                Write-Check "MCP: $srv" ($count -gt 0) "Handshake OK ($count tools registered)"
            } else {
                Write-Check "MCP: $srv" $false "No tools/list response received"
            }
        } catch {
            Write-Check "MCP: $srv" $false "Error: $_"
        }
    }
}

# 5. Secret hygiene quick check (never prints secret values)
$envPath = Join-Path $repoRoot '.env'
if (Test-Path $envPath) {
    $tracked = $false
    if (Get-Command git -ErrorAction SilentlyContinue) {
        git -C $repoRoot ls-files --error-unmatch .env *> $null
        $tracked = ($LASTEXITCODE -eq 0)
    }
    Write-Check 'Security: .env git-ignored' (-not $tracked) $(if ($tracked) { '.env IS TRACKED IN GIT! Remove immediately!' } else { '.env exists and is untracked' })
} else {
    Write-Check 'Security: .env' $true 'Not present (using VS Code prompt inputs or OS env vars)'
}

Write-Host ""
if ($failures -gt 0) {
    Write-Host "Diagnostics finished with $failures issue(s)." -ForegroundColor Red
    exit 1
} else {
    Write-Host "All checks passed! Ready for Salesforce Agentic SDLC in VS Code." -ForegroundColor Green
    exit 0
}
