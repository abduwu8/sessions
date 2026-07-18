# Node-RED Docker setup (optional path)
# Requires GITHUB_TOKEN in .env or environment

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

Import-DotEnv (Join-Path $ScriptDir ".env")

$ContainerName = "nodered-session-flow"
$ImageName     = "nodered-custom:latest"
$HostDocsPath  = if ($env:SESSION_BASE_DIR) { $env:SESSION_BASE_DIR } else { Join-Path $env:USERPROFILE "Documents" }
$Port          = if ($env:PORT) { $env:PORT } else { "1880" }
$GithubToken   = if ($env:GITHUB_TOKEN) { $env:GITHUB_TOKEN } elseif ($env:GIT_TOKEN) { $env:GIT_TOKEN } else { "" }
$GitRepoUrl    = if ($env:GIT_REPO_URL) { $env:GIT_REPO_URL } else { "https://github.com/your-org/your-repo.git" }
$CommitMessage = if ($env:COMMIT_MESSAGE) { $env:COMMIT_MESSAGE } else { "chore: sync session workspace snapshot" }
$GitAuthorName = if ($env:GIT_AUTHOR_NAME) { $env:GIT_AUTHOR_NAME } else { "Session Automation" }
$GitAuthorEmail = if ($env:GIT_AUTHOR_EMAIL) { $env:GIT_AUTHOR_EMAIL } else { "automation@local" }

if (-not $GithubToken) {
    Write-Host "Error: GITHUB_TOKEN is not set." -ForegroundColor Red
    Write-Host "Copy .env.example to .env and add your token, then run this script again."
    exit 1
}

$dockerfile = @"
FROM nodered/node-red:latest

USER root
RUN apk add --no-cache git zip unzip
USER node-red
"@

Set-Content -Path (Join-Path $ScriptDir "Dockerfile.nodered-custom") -Value $dockerfile -Encoding ascii

Write-Host "Building custom image..."
docker build -t $ImageName -f (Join-Path $ScriptDir "Dockerfile.nodered-custom") $ScriptDir

$existing = docker ps -a --filter "name=^/$ContainerName$" --format "{{.Names}}"
if ($existing -eq $ContainerName) {
    Write-Host "Removing old container: $ContainerName"
    docker rm -f $ContainerName
}

Write-Host "Starting new container..."
docker run -d `
  --name $ContainerName `
  -p "${Port}:1880" `
  -e "GITHUB_TOKEN=$GithubToken" `
  -e "GIT_REPO_URL=$GitRepoUrl" `
  -e "COMMIT_MESSAGE=$CommitMessage" `
  -e "GIT_AUTHOR_NAME=$GitAuthorName" `
  -e "GIT_AUTHOR_EMAIL=$GitAuthorEmail" `
  -v "${HostDocsPath}:/data/documents" `
  -v "node_red_data:/data" `
  $ImageName

Write-Host ""
Write-Host "Done. Open: http://localhost:$Port"
Write-Host "Import flows-fixed.json in the Node-RED editor, then Deploy."
