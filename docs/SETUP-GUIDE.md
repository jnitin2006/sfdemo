# Setup Guide (No Docker, Per-User Credentials)

## 1. Prerequisites
Verify these are installed on each developer's workstation (and on `PATH`):
- **VS Code** (latest) with **GitHub Copilot** & **GitHub Copilot Chat** extensions
- **Node.js** 18+ (runs both MCP servers directly — zero `npm install`, zero Docker!)
- **Git** CLI
- **Salesforce CLI (`sf`)** v2+
- **PowerShell 7 (`pwsh`)**
- **Python 3.11–3.15+** (optional, for `scripts/validate_config.py`)

> **Tip:** Copy this entire kit directly into any existing or new Salesforce DX repository root (merging `.vscode/`, `.github/`, `mcp-servers/`, `tests/`, `config/`, `templates/`, `scripts/`, `docs/`, `sdlc.config.json`, `sdlc.config.schema.json`, `.env.example`, `.gitattributes`, `.gitignore`), OR open this folder directly as a standalone workspace. If you already have `.github/CODEOWNERS` or `.github/workflows/`, merge the kit's entries instead of overwriting, and put your own team in `CODEOWNERS`.

---

## 2. Choose Per-User Credential Mode

Every developer authenticates with **their own individual credentials**. Pick one option:

### Option A — VS Code Secret Prompts (Recommended Default)
Already wired in [`.vscode/mcp.json`](../.vscode/mcp.json)!
1. Open the workspace in VS Code.
2. When VS Code starts the `jira` and `git` MCP servers, enter:
   - `jiraBaseUrl` (e.g., `https://company.atlassian.net` or `https://jira.company.com`)
   - `jiraEmail` (required for Jira Cloud Basic Auth; leave blank for Server/DC Bearer PAT)
   - `jiraApiToken` (masked input → stored in **OS keychain** via VS Code Secret Storage)
   - `gitToken` (masked input → stored in **OS keychain** via VS Code Secret Storage)
3. Zero secrets touch disk inside the repository!

### Option B — Git-Ignored `.env` File
1. Copy [`.env.example`](../.env.example) to `.env` (already ignored by `.gitignore`).
2. Fill in YOUR credentials using [`config/presets/providers-guide.md`](../config/presets/providers-guide.md).
3. Replace `.vscode/mcp.json` with [`.vscode/mcp.env-mode.example.json`](../.vscode/mcp.env-mode.example.json) so VS Code doesn't prompt interactively.

### Option C — OS / PowerShell Profile Environment Variables
Set `JIRA_BASE_URL`, `JIRA_EMAIL`, `JIRA_API_TOKEN`, `GIT_TOKEN` (and optional `JIRA_DEPLOYMENT_TYPE`, `JIRA_AUTH_TYPE`, `GIT_PROVIDER`, `GIT_USERNAME`, `GIT_API_URL`) in your user environment variables, and use `.vscode/mcp.env-mode.example.json`.

---

### Self-Hosted Jira / Git? Allow-List Your Hosts (all options)
The MCP servers only send your tokens to an allow-list of hosts. Defaults: `api.github.com`, `github.com`, `gitlab.com`, `api.bitbucket.org`, `bitbucket.org`, `dev.azure.com`, `*.visualstudio.com`, `*.atlassian.net`. For Jira Server/DC, GitHub Enterprise, self-hosted GitLab, Bitbucket Server, Azure DevOps Server or a custom `GIT_API_URL`, add your hosts to your git-ignored `.env` (this works even if you use VS Code prompts for the tokens, because the servers always read `<project root>/.env`):
```env
SDLC_ALLOWED_HOSTS=jira.company.com,github.company.com
```
It is intentionally **not** set in `sdlc.config.json`, because that file is committed and could be tampered with by a pull request. Without it you will see `Refusing to send request to "<host>": host is not on the allow-list`.

---

## 3. Authenticate Salesforce CLI (Per User)
```powershell
sf org login web --alias <your-dev-sandbox-alias>
sf org list
```
Never share auth URLs or commit `.sf/` or `.sfdx/`.

---

## 4. Corporate Proxy & Self-Signed CA Certificates
If your company uses a corporate TLS inspection proxy or internal root CA for on-prem Jira/Git:
- Set `NODE_EXTRA_CA_CERTS` to your corporate root CA `.pem` file in your user environment variables or `.env`.
- Do **not** disable TLS verification (`NODE_TLS_REJECT_UNAUTHORIZED=0`).

---

## 5. Run Health Check
```powershell
pwsh -File scripts/Test-SDLCSetup.ps1
python scripts/validate_config.py
node --test tests/*.test.js
```
You should see `[PASS]` for both `MCP: jira-mcp` and `MCP: git-mcp` handshakes, config validation, skills count, and secret hygiene.

---

## 6. Quick Credential Sanity Test Inside Copilot Chat
Ask Copilot:
- *"Check my Jira identity using `jira_whoami` and show `jira_get_config`."*
- *"Check my Git identity and detected provider using `git_whoami` and `git_get_config`."*

Neither command ever prints your token!

> **Safety defaults to keep:** leave your MCP client's *auto-approve* OFF for `git_push_branch`, `git_create_pull_request`, `jira_update_issue` and `jira_transition_issue`, and review `.sdlc/logs/audit.jsonl` if you ever want to see exactly what the tools did.
