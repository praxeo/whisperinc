<#
Builds the short-utterance test set from the audio archive (Keep all audio, CLAUDE.md 3.5): every
delivered take whose delivered text is -MaxWords words or fewer, copied into ab-corpus\short1\wav\ as
a-<take id>.wav, with manifest.json recording each clip's source take, length, and the text and
provider it was delivered with. Then the same from elevenlabs-web's saved takes (ab-corpus\web1,
get-web-takes.ps1 first), as w-<12 hex>.wav. Incremental: clips already there are left alone, so a
later run adds only new takes. Reads the archive and web1, never changes them.

The set is the owner's real dictation through WhisperInk's own mic, so it stays under %APPDATA%,
never in the repo or OneDrive. Run the providers with run-web-takes.ps1 -Web <short1>, build the
answer key with consensus-web-takes.ps1, score with score-web-takes.ps1 (both read manifest.json).

  pwsh .\make-short-set.ps1                 # 1-4 words
  pwsh .\make-short-set.ps1 -MaxWords 2
#>
param(
  [int]$MaxWords = 4,
  [string]$Archive = (Join-Path $env:APPDATA '.WhisperInk\archive'),
  [string]$Set = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\short1'),
  [string]$Web = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\web1')
)
$ErrorActionPreference = 'Stop'
$wavDir = Join-Path $Set 'wav'; New-Item -ItemType Directory -Force $wavDir | Out-Null
$manPath = Join-Path $Set 'manifest.json'
$clips = [ordered]@{}
if (Test-Path $manPath) {
  $old = (Get-Content $manPath -Raw | ConvertFrom-Json).clips
  foreach ($p in $old.PSObject.Properties) { $clips[$p.Name] = $p.Value }
}
$added = 0
foreach ($f in Get-ChildItem $Archive -Recurse -Filter 'take-*.json' | Sort-Object Name) {
  $j = Get-Content $f.FullName -Raw | ConvertFrom-Json
  if ($j.Status -ne 'delivered' -or [string]::IsNullOrWhiteSpace($j.Text)) { continue }
  $words = @(($j.Text -split '\s+') | Where-Object { $_ }).Count
  if ($words -gt $MaxWords) { continue }
  $src = $f.FullName -replace '\.json$', '.wav'
  if (-not (Test-Path $src)) { continue }
  $clip = 'a-' + $j.Id.Substring(5)              # take-yyyyMMdd-HHmmss-fff -> a-yyyyMMdd-HHmmss-fff
  if ($clips.Contains($clip)) { continue }
  Copy-Item $src (Join-Path $wavDir "$clip.wav")
  $clips[$clip] = [ordered]@{
    source = $j.Id; recordedAt = $j.RecordedAt; recMs = [int]([double]$j.AudioSeconds * 1000)
    words = $words; deliveredText = [string]$j.Text; deliveredProvider = [string]$j.ProviderName
  }
  $added++
}
# elevenlabs-web's takes (web1, from get-web-takes.ps1): the owner's voice through the browser mic,
# not patient audio. Same rule, on the text the web app delivered.
$webAdded = 0
if (Test-Path (Join-Path $Web 'raw')) {
  foreach ($f in Get-ChildItem (Join-Path $Web 'raw') -Filter *.json | Sort-Object Name) {
    $j = Get-Content $f.FullName -Raw | ConvertFrom-Json
    if ([string]::IsNullOrWhiteSpace($j.text)) { continue }
    $words = @(([string]$j.text -split '\s+') | Where-Object { $_ }).Count
    if ($words -gt $MaxWords) { continue }
    $clip = 'w-' + $f.BaseName.Substring(0, 12)
    $src = Join-Path $Web "wav\$clip.wav"
    if ($clips.Contains($clip) -or -not (Test-Path $src)) { continue }
    Copy-Item $src (Join-Path $wavDir "$clip.wav")
    $clips[$clip] = [ordered]@{
      source = "web:$($f.BaseName)"; recordedAt = $j.saved_at; recMs = [int]$j.rec_ms
      words = $words; deliveredText = [string]$j.text; deliveredProvider = "elevenlabs-web $($j.model)"
    }
    $webAdded++
  }
}
[ordered]@{ made = (Get-Date -Format 's'); maxWords = $MaxWords; clips = $clips } | ConvertTo-Json -Depth 5 | Set-Content $manPath -Encoding utf8
"$added from the archive and $webAdded from elevenlabs-web added; $($clips.Count) clips in $Set"
