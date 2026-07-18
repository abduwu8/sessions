# Quick session test helper
# Usage:
#   .\test-session.ps1                          # POST with defaults
#   .\test-session.ps1 -Quick                   # GET /session/test (browser-style)
#   .\test-session.ps1 -Username abdul -SessionId demo1

param(
    [string]$Username = "abdul",
    [string]$SessionId = "",
    [string]$Url = "http://localhost:1880",
    [switch]$Quick
)

if ($Quick) {
    $query = "username=$([uri]::EscapeDataString($Username))"
    if ($SessionId) {
        $query += "&sessionId=$([uri]::EscapeDataString($SessionId))"
    }
    $target = "$Url/session/test?$query"
    Write-Host "GET $target"
    Invoke-RestMethod -Uri $target -Method GET | ConvertTo-Json -Depth 5
    exit 0
}

if (-not $SessionId) {
    $SessionId = "sess-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
}

$body = @{
    username  = $Username
    sessionId = $SessionId
    files     = @(
        @{
            path    = "README.md"
            content = "hello from test-session.ps1 at $(Get-Date -Format o)"
        }
    )
} | ConvertTo-Json -Depth 5

Write-Host "POST $Url/session/create"
Write-Host "Body: $body"
Write-Host ""

Invoke-RestMethod -Uri "$Url/session/create" -Method POST -Body $body -ContentType "application/json" | ConvertTo-Json -Depth 5
