# Standalone session automation script (PowerShell)
# Usage: copy .env.example to .env, set GITHUB_TOKEN, then run:
#   .\create-session.ps1

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Import-DotEnv {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return }
    Get-Content $Path | ForEach-Object {
        $line = $_.Trim()
        if ($line -eq "" -or $line.StartsWith("#")) { return }
        $eq = $line.IndexOf("=")
        if ($eq -lt 1) { return }
        $name = $line.Substring(0, $eq).Trim()
        $value = $line.Substring($eq + 1).Trim()
        Set-Item -Path "env:$name" -Value $value
    }
}

function Fail([string]$Message) {
    Write-Host ""
    Write-Host "FAILED: $Message" -ForegroundColor Red
    exit 1
}

function Get-SafeName([string]$Value) {
    return ($Value -replace '[^a-zA-Z0-9_-]', '_')
}

function Get-AuthRepoUrl([string]$RepoUrl, [string]$Token) {
    switch -Regex ($RepoUrl) {
        '^https://github\.com/' {
            return "https://x-access-token:${Token}@github.com/$($RepoUrl -replace '^https://github\.com/', '')"
        }
        '^https://gitlab\.com/' {
            return "https://oauth2:${Token}@gitlab.com/$($RepoUrl -replace '^https://gitlab\.com/', '')"
        }
        '^https://bitbucket\.org/' {
            return "https://x-token-auth:${Token}@bitbucket.org/$($RepoUrl -replace '^https://bitbucket\.org/', '')"
        }
        default {
            return "https://x-access-token:${Token}@$($RepoUrl -replace '^https://', '')"
        }
    }
}

function Require-Command([string]$Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        Fail "$Name is not installed. Install Git for Windows: https://git-scm.com/download/win"
    }
}

function Get-CommitMessage {
    param(
        [string]$Template,
        [string]$User,
        [string]$Session,
        [string]$Branch
    )
    $date = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd")
    return $Template `
        -replace '\{username\}', $User `
        -replace '\{sessionId\}', $Session `
        -replace '\{branch\}', $Branch `
        -replace '\{date\}', $date
}

Import-DotEnv (Join-Path $ScriptDir ".env")

$GitRepoUrl = if ($env:GIT_REPO_URL) { $env:GIT_REPO_URL } else { "https://github.com/your-org/your-repo.git" }
$SessionBaseDir = if ($env:SESSION_BASE_DIR) { $env:SESSION_BASE_DIR } else { Join-Path $env:USERPROFILE "Documents\nodered-sessions" }
$SessionWorkDir = if ($env:SESSION_WORK_DIR) { $env:SESSION_WORK_DIR } else { Join-Path $env:TEMP "nodered-sessions-work" }
$Username = if ($env:SESSION_USERNAME) { $env:SESSION_USERNAME } else { "testuser" }
$GitToken = if ($env:GITHUB_TOKEN) { $env:GITHUB_TOKEN } elseif ($env:GIT_TOKEN) { $env:GIT_TOKEN } else { "" }
$CommitMessageTemplate = if ($env:COMMIT_MESSAGE) { $env:COMMIT_MESSAGE } else { "chore: sync session workspace snapshot" }
$GitAuthorName = if ($env:GIT_AUTHOR_NAME) { $env:GIT_AUTHOR_NAME } else { "Session Automation" }
$GitAuthorEmail = if ($env:GIT_AUTHOR_EMAIL) { $env:GIT_AUTHOR_EMAIL } else { "automation@local" }

if (-not $GitToken) {
    $envFile = Join-Path $ScriptDir ".env"
    $exampleFile = Join-Path $ScriptDir ".env.example"
    if (-not (Test-Path $envFile) -and (Test-Path $exampleFile)) {
        Copy-Item $exampleFile $envFile
        Write-Host "Created .env from .env.example"
        Write-Host "Edit .env, add your GITHUB_TOKEN, then run this script again."
        exit 1
    }
    Fail "GITHUB_TOKEN not set. Copy .env.example to .env and add your token."
}

Require-Command git

$SessionId = "sess-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
$SafeUser = Get-SafeName $Username
$SafeSession = Get-SafeName $SessionId
$Branch = "session/$SafeUser/$SafeSession"
$CommitMessage = Get-CommitMessage $CommitMessageTemplate $SafeUser $SafeSession $Branch
$SessionDir = Join-Path $SessionBaseDir "$SafeUser\$SafeSession"
$ZipPath = Join-Path $SessionBaseDir "$SafeUser\$SafeSession.zip"
$UnzipDir = Join-Path $SessionWorkDir "$SafeUser\$SafeSession"
$WorkUserDir = Join-Path $SessionBaseDir $SafeUser
$Created = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

Write-Host "==> Session create"
Write-Host "    user:    $SafeUser"
Write-Host "    session: $SafeSession"
Write-Host "    branch:  $Branch"
Write-Host "    repo:    $GitRepoUrl"
Write-Host "    commit:  $CommitMessage"
Write-Host ""

Write-Host "[1/4] Writing files..."
New-Item -ItemType Directory -Force -Path (Join-Path $SessionDir "src") | Out-Null
@(
"# Session $SafeSession",
"",
"User: $SafeUser",
"Created: $Created"
) | Set-Content -Path (Join-Path $SessionDir "README.md") -Encoding UTF8

"console.log(`"session $SafeSession by $SafeUser`");" | Set-Content -Path (Join-Path $SessionDir "src\index.js") -Encoding UTF8

Write-Host "[2/4] Zipping..."
New-Item -ItemType Directory -Force -Path $WorkUserDir | Out-Null
if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }
Compress-Archive -Path $SessionDir -DestinationPath $ZipPath -Force

Write-Host "[3/4] Unzipping to work dir..."
if (Test-Path $UnzipDir) { Remove-Item $UnzipDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $UnzipDir | Out-Null
Expand-Archive -Path $ZipPath -DestinationPath $UnzipDir -Force

Write-Host "[4/4] Git push..."
$RepoUrl = Get-AuthRepoUrl $GitRepoUrl $GitToken
$Src = Join-Path $UnzipDir $SafeSession
$Repo = Join-Path $UnzipDir "repo"

$env:GIT_TERMINAL_PROMPT = "0"
if (Test-Path $Repo) { Remove-Item $Repo -Recurse -Force }

git clone --depth 1 $RepoUrl $Repo
Push-Location $Repo
try {
    git checkout -B $Branch

    if (Test-Path $Src) {
        Copy-Item -Path (Join-Path $Src "*") -Destination . -Recurse -Force
    } else {
        Copy-Item -Path (Join-Path $UnzipDir "*") -Destination . -Recurse -Force
    }

    git add .
    git diff --cached --quiet
    if ($LASTEXITCODE -ne 0) {
        git -c user.name="$GitAuthorName" -c user.email="$GitAuthorEmail" commit -m $CommitMessage
    } else {
        Write-Host "No changes to commit"
    }

    git push -u origin $Branch
    if ($LASTEXITCODE -ne 0) { Fail "git push failed" }
}
finally {
    Pop-Location
}

Write-Host ""
Write-Host "DONE" -ForegroundColor Green
Write-Host "  branch:     $Branch"
Write-Host "  files:      $SessionDir"
Write-Host "  zip:        $ZipPath"
Write-Host "  git remote: $GitRepoUrl"
Write-Host ""
Write-Host "PUSH_OK branch=$Branch"
