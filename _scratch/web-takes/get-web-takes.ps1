<#
Downloads the takes elevenlabs-web saves to its R2 bucket (eleven-takes, takes/<sha256>.webm + .json)
into %APPDATA%\.WhisperInk\ab-corpus\web1\raw\ and converts each recording to 16 kHz mono WAV
(what WhisperInk records) as wav\w-<first 12 hex of the sha>.wav. Read-only on the bucket; only new
or changed files are fetched, so a rerun picks up takes saved since the last one.

Uses the Wrangler login already on this machine (%USERPROFILE%\.wrangler\config\default.toml) and
never prints it. Run `npx wrangler whoami` first if it has lapsed: Wrangler refreshes the token.
Needs ffmpeg on PATH. elevenlabs-web itself is never changed.

  pwsh .\get-web-takes.ps1
#>
param([string]$Web = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\web1'))
$ErrorActionPreference = 'Stop'
$raw = Join-Path $Web 'raw'; $wav = Join-Path $Web 'wav'
New-Item -ItemType Directory -Force $raw, $wav | Out-Null

$toml = Get-Content "$env:USERPROFILE\.wrangler\config\default.toml" -Raw
$tok = [regex]::Match($toml, 'oauth_token\s*=\s*"([^"]+)"').Groups[1].Value
if (-not $tok) { throw 'no Wrangler login found: run npx wrangler login' }
$h = @{ Authorization = "Bearer $tok" }
$acct = @((Invoke-RestMethod -Uri 'https://api.cloudflare.com/client/v4/accounts' -Headers $h).result)[0].id
$base = "https://api.cloudflare.com/client/v4/accounts/$acct/r2/buckets/eleven-takes/objects"

$all = @(); $cursor = $null
do {
  $u = "$base`?prefix=takes/&per_page=1000" + $(if ($cursor) { "&cursor=$cursor" } else { '' })
  $resp = Invoke-RestMethod -Uri $u -Headers $h
  $all += $resp.result
  $cursor = $resp.result_info.cursor
} while ($resp.result_info.is_truncated)
"listed $($all.Count) objects, $([Math]::Round(($all | Measure-Object size -Sum).Sum / 1MB, 1)) MB"

$todo = @($all | Where-Object { $f = Join-Path $raw (Split-Path $_.key -Leaf); -not ((Test-Path $f) -and (Get-Item $f).Length -eq $_.size) })
"to download: $($todo.Count)"
$todo | ForEach-Object -ThrottleLimit 12 -Parallel {
  $f = Join-Path $using:raw (Split-Path $_.key -Leaf)
  $u = $using:base + '/' + [Uri]::EscapeDataString($_.key)
  for ($i = 0; $i -lt 3; $i++) {
    try { Invoke-WebRequest -Uri $u -Headers $using:h -OutFile "$f.part"; Move-Item "$f.part" $f -Force; break }
    catch { Start-Sleep -Milliseconds (500 * ($i + 1)); if ($i -eq 2) { "FAILED: $(Split-Path $f -Leaf)" } }
  }
}
$bad = @($all | Where-Object { $f = Join-Path $raw (Split-Path $_.key -Leaf); -not ((Test-Path $f) -and (Get-Item $f).Length -eq $_.size) })
if ($bad.Count) { throw "$($bad.Count) objects missing or the wrong size after download" }

# The container is whatever the worker saved (webm today; mp4/ogg possible), so convert every non-JSON file
$fails = Get-ChildItem $raw -File | Where-Object Extension -ne '.json' | ForEach-Object -ThrottleLimit 12 -Parallel {
  $out = Join-Path $using:wav ('w-' + $_.BaseName.Substring(0, 12) + '.wav')
  if (-not (Test-Path $out)) { & ffmpeg -nostdin -loglevel error -y -i $_.FullName -ac 1 -ar 16000 -sample_fmt s16 $out 2>&1 | Out-Null }
  if (-not (Test-Path $out) -or (Get-Item $out).Length -lt 1000) { $_.Name }
}
"WAVs: $((Get-ChildItem $wav -Filter *.wav).Count); conversion failures: $(@($fails).Count) $fails"
