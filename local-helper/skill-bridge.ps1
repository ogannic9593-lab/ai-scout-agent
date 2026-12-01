$ErrorActionPreference = "Stop"

# Ensure Git and Node are available in PATH
$env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")

$port = 47821
$prefix = "http://127.0.0.1:$port/"

$geminiSkillsDir = Join-Path $env:USERPROFILE ".gemini\config\skills"
$agentsSkillsDir = Join-Path $env:USERPROFILE ".agents\skills"

function Get-InstalledSkills {
    $names = New-Object System.Collections.Generic.HashSet[string]
    foreach ($dir in @($geminiSkillsDir, $agentsSkillsDir)) {
        if (Test-Path $dir) {
            Get-ChildItem -Path $dir -Directory | ForEach-Object {
                [void]$names.Add($_.Name)
            }
        }
    }
    return @($names | Sort-Object)
}

function Send-JsonResponse($response, [int]$statusCode, $obj) {
    $json = $obj | ConvertTo-Json -Depth 5 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $response.StatusCode = $statusCode
    $response.ContentType = "application/json; charset=utf-8"
    $response.Headers.Add("Access-Control-Allow-Origin", "*")
    $response.Headers.Add("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
    $response.Headers.Add("Access-Control-Allow-Headers", "Content-Type")
    $response.Headers.Add("Access-Control-Allow-Private-Network", "true")
    $response.ContentLength64 = $bytes.Length
    $response.OutputStream.Write($bytes, 0, $bytes.Length)
    $response.Close()
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add($prefix)
$listener.Start()

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host " AI Scout Local Skill Bridge is RUNNING" -ForegroundColor Green
Write-Host " Listening on: $prefix" -ForegroundColor White
Write-Host " Target Global Dir: $geminiSkillsDir" -ForegroundColor Gray
Write-Host " Keep this window open while installing skills from Web App." -ForegroundColor Yellow
Write-Host "==============================================" -ForegroundColor Cyan

try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $req = $context.Request
        $res = $context.Response
        $path = $req.Url.AbsolutePath

        if ($req.HttpMethod -eq "OPTIONS") {
            Send-JsonResponse $res 200 @{ ok = $true }
            continue
        }

        if ($req.HttpMethod -eq "GET" -and $path -eq "/health") {
            $installed = Get-InstalledSkills
            Send-JsonResponse $res 200 @{
                ok = $true
                installedCount = $installed.Count
                globalPaths = @($geminiSkillsDir, $agentsSkillsDir)
            }
            continue
        }

        if ($req.HttpMethod -eq "GET" -and $path -eq "/installed") {
            $installed = Get-InstalledSkills
            Send-JsonResponse $res 200 @{
                ok = $true
                skills = $installed
            }
            continue
        }

        if ($req.HttpMethod -eq "POST" -and $path -eq "/install") {
            $reader = New-Object System.IO.StreamReader($req.InputStream, [System.Text.Encoding]::UTF8)
            $bodyRaw = $reader.ReadToEnd()
            $reader.Close()

            try {
                $body = $bodyRaw | ConvertFrom-Json
                $cmd = [string]$body.installCommand
                $repoUrl = [string]$body.repoUrl

                $repoSlug = ""
                $skillName = ""

                # Strictly validate either npx command or GitHub URL (no arbitrary shell injection)
                if ($cmd -match "^npx skills add ([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)(?:\s+--skill\s+([A-Za-z0-9_.-]+))?") {
                    $repoSlug = $Matches[1]
                    if ($Matches[2]) { $skillName = $Matches[2] }
                } elseif ($repoUrl -match "^https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)") {
                    $repoSlug = $Matches[1] -replace "\.git$", ""
                }

                if (-not $repoSlug) {
                    Send-JsonResponse $res 400 @{ ok = $false; error = "Invalid skill source or repository format." }
                    continue
                }

                Write-Host "[Install] Installing from $repoSlug ($skillName)..." -ForegroundColor Cyan
                if ($skillName) {
                    $out = & npx.cmd skills add $repoSlug --skill $skillName -g -y 2>&1 | Out-String
                } else {
                    $out = & npx.cmd skills add $repoSlug --all -g -y 2>&1 | Out-String
                }

                if ($LASTEXITCODE -eq 0) {
                    Write-Host "[Done] Installed $repoSlug" -ForegroundColor Green
                    Send-JsonResponse $res 200 @{
                        ok = $true
                        targetPath = $geminiSkillsDir
                        output = $out
                    }
                } else {
                    Write-Host "[Error] Install failed: $out" -ForegroundColor Red
                    Send-JsonResponse $res 500 @{
                        ok = $false
                        error = "npx skills failed: $out"
                    }
                }
            } catch {
                Send-JsonResponse $res 500 @{ ok = $false; error = $_.Exception.Message }
            }
            continue
        }

        Send-JsonResponse $res 404 @{ ok = $false; error = "Not found" }
    }
} finally {
    $listener.Stop()
}
