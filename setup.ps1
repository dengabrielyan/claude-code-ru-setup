<#
.SYNOPSIS
    1-command native Claude Code setup in Russia without VPN (AggreGate AI).

.DESCRIPTION
    Configures ANTHROPIC_BASE_URL and ANTHROPIC_AUTH_TOKEN in the User environment
    ([Environment]::SetEnvironmentVariable(..., "User")) for native Claude Code
    support via POST /v1/messages (no claude-code-router required).

.PARAMETER Key
    AggreGate AI API key (sk-ag-...). Prompted securely if omitted.

.PARAMETER Gateway
    Gateway route:
      direct - https://api.aggregate.surf (default, fastest in Russia/CIS)
      cf     - https://gw.aggregate.surf (Cloudflare route for VPN/abroad)

.PARAMETER DryRun
    Validate inputs and print planned changes without modifying environment variables.

.PARAMETER SkipCheck
    Skip live HTTP reachability check to /v1/models/status.

.PARAMETER Uninstall
    Remove ANTHROPIC_BASE_URL and ANTHROPIC_AUTH_TOKEN from User environment variables.

.EXAMPLE
    .\setup.ps1 -Key "sk-ag-your-key"

.EXAMPLE
    .\setup.ps1 -DryRun -Key "sk-ag-demo123"

.EXAMPLE
    .\setup.ps1 -Gateway cf -Key "sk-ag-your-key"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$Key = "",

    [Parameter(Mandatory = $false)]
    [ValidateSet("direct", "cf")]
    [string]$Gateway = "direct",

    [switch]$DryRun,
    [switch]$SkipCheck,
    [switch]$Uninstall
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$ScriptVersion = "1.0.0"
$UrlDirect = "https://api.aggregate.surf"
$UrlCf = "https://gw.aggregate.surf"

function Write-Info([string]$Msg) { Write-Host "[info]  $Msg" }
function Write-Ok([string]$Msg)   { Write-Host "[ok]    $Msg" -ForegroundColor Green }
function Write-Warn([string]$Msg) { Write-Warning $Msg }

function Format-MaskedKey([string]$RawKey) {
    if ($RawKey.Length -le 10) {
        $prefixLen = [Math]::Min(4, $RawKey.Length)
        return $RawKey.Substring(0, $prefixLen) + "***"
    }
    return $RawKey.Substring(0, 8) + "***" + $RawKey.Substring($RawKey.Length - 4)
}

Write-Host "AggreGate AI — Claude Code RU Setup v$ScriptVersion (PowerShell)"
Write-Host "Native POST /v1/messages (no VPN, no claude-code-router)"
Write-Host ""

if ($Uninstall) {
    if ($DryRun) {
        Write-Info "[dry-run] Would remove User env vars: ANTHROPIC_BASE_URL, ANTHROPIC_AUTH_TOKEN"
        Write-Ok "[dry-run] Complete. No environment variables were changed."
        exit 0
    }
    [Environment]::SetEnvironmentVariable("ANTHROPIC_BASE_URL", $null, "User")
    [Environment]::SetEnvironmentVariable("ANTHROPIC_AUTH_TOKEN", $null, "User")
    Remove-Item Env:ANTHROPIC_BASE_URL -ErrorAction SilentlyContinue
    Remove-Item Env:ANTHROPIC_AUTH_TOKEN -ErrorAction SilentlyContinue
    Write-Ok "Removed ANTHROPIC_BASE_URL and ANTHROPIC_AUTH_TOKEN from User environment."
    exit 0
}

$BaseUrl = if ($Gateway -eq "cf") { $UrlCf } else { $UrlDirect }

if ([string]::IsNullOrWhiteSpace($Key)) {
    $SecureKey = Read-Host -Prompt "Enter your AggreGate AI API key (sk-ag-...)" -AsSecureString
    $Bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecureKey)
    try {
        $Key = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($Bstr)
    } finally {
        [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($Bstr)
    }
}

$Key = $Key.Trim()
if ([string]::IsNullOrWhiteSpace($Key)) {
    Write-Error "API key cannot be empty. Get one at https://aggregate.surf/register?utm_source=github&utm_medium=oss&utm_campaign=claude_code_ru_setup"
    exit 2
}
if ($Key -match "[\r\n]") {
    Write-Error "API key must be a single line without newline characters."
    exit 2
}
if (-not $Key.StartsWith("sk-ag-")) {
    Write-Warn "Key does not start with 'sk-ag-'. Double-check your AggreGate AI API key."
}

$MaskedKey = Format-MaskedKey $Key
Write-Info "Gateway: $Gateway -> $BaseUrl"
Write-Info "API key: $MaskedKey"

# 1. Reachability check without VPN
if ($SkipCheck) {
    Write-Info "Skipping HTTP reachability check (-SkipCheck)."
} else {
    $StatusUrl = "$BaseUrl/v1/models/status"
    Write-Info "Checking gateway without VPN: $StatusUrl"
    try {
        $Sw = [System.Diagnostics.Stopwatch]::StartNew()
        $Resp = Invoke-WebRequest -Uri $StatusUrl -Method Get -TimeoutSec 6 -UseBasicParsing
        $Sw.Stop()
        if ($Resp.StatusCode -eq 200) {
            Write-Ok ("Gateway reachable (HTTP {0}, {1} ms): {2}" -f $Resp.StatusCode, $Sw.ElapsedMilliseconds, $BaseUrl)
        } else {
            Write-Warn ("Gateway returned HTTP {0} at {1}" -f $Resp.StatusCode, $StatusUrl)
        }
    } catch {
        Write-Warn "Could not reach $StatusUrl ($($_.Exception.Message))."
        if ($Gateway -eq "direct") {
            Write-Warn "Tip: if you are behind VPN or abroad, retry with: -Gateway cf ($UrlCf)"
        }
    }
}

# 2. Check Claude Code CLI
$ClaudeCmd = Get-Command claude -ErrorAction SilentlyContinue
if ($null -ne $ClaudeCmd) {
    $ClaudeVer = ""
    try { $ClaudeVer = (& claude --version 2>$null | Select-Object -First 1) } catch {}
    if ($ClaudeVer) {
        Write-Ok "Claude Code CLI found: $($ClaudeCmd.Source) ($ClaudeVer)"
    } else {
        Write-Ok "Claude Code CLI found: $($ClaudeCmd.Source)"
    }
} else {
    Write-Warn "Claude Code CLI ('claude') not found in PATH."
    Write-Info "Install it with: npm install -g @anthropic-ai/claude-code"
}

# 3. Persist User environment variables (idempotent overwrite)
if ($DryRun) {
    Write-Info "[dry-run] Would set User environment variables (no changes written):"
    Write-Host "  [Environment]::SetEnvironmentVariable('ANTHROPIC_BASE_URL', '$BaseUrl', 'User')"
    Write-Host "  [Environment]::SetEnvironmentVariable('ANTHROPIC_AUTH_TOKEN', '$MaskedKey', 'User')"
    Write-Host ""
    Write-Ok "[dry-run] Complete. No environment variables were changed."
    exit 0
}

[Environment]::SetEnvironmentVariable("ANTHROPIC_BASE_URL", $BaseUrl, "User")
[Environment]::SetEnvironmentVariable("ANTHROPIC_AUTH_TOKEN", $Key, "User")

# Also populate current PowerShell session so 'claude' works immediately
$env:ANTHROPIC_BASE_URL = $BaseUrl
$env:ANTHROPIC_AUTH_TOKEN = $Key

Write-Ok "Saved ANTHROPIC_BASE_URL and ANTHROPIC_AUTH_TOKEN to User environment (key: $MaskedKey)."
Write-Host ""
Write-Ok "Setup complete! You can run 'claude' right now in this terminal (or open a new PowerShell window)."
