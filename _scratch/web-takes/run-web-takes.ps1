<#
Runs providers over the web takes (wav\ from get-web-takes.ps1): each cloud provider in its own
corpus-cloud process at once (list on and off, one rep), and optionally local Qwen3 Q4 and Q8 on the
GPU. Results go to web1\results\ in the format score-web-takes.ps1 and _score_corpus.ps1 read.

Uploads the takes to every provider named and bills them (33 min of audio cost cents per provider
on 2026-12-06). Soniox has an organisation-wide request limit: run one Soniox variant at a time.

  pwsh .\run-web-takes.ps1                               # the 2026-12-06 roster
  pwsh .\run-web-takes.ps1 -Providers soniox-v6-both     # one provider
  pwsh .\run-web-takes.ps1 -Providers @() -Local         # local Qwen3 only
#>
param(
  [string[]]$Providers = @('elevenlabs-medical', 'elevenlabs-v3', 'elevenlabs', 'soniox-v6-both', 'google-chirp3', 'zoom-scribe', 'deepgram-medical', 'omi-medical', 'mistral-small-3'),
  [switch]$Local,
  [string]$Web = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\web1')
)
$ErrorActionPreference = 'Stop'
$repo = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$res = Join-Path $Web 'results'; New-Item -ItemType Directory -Force $res, "$res\logs" | Out-Null
$stamp = Get-Date -Format 'yyyy-MM-dd'
$procs = @()
if ($Providers.Count) {
  $cc = Join-Path $repo '_scratch\corpus-cloud'
  Push-Location $cc; dotnet build -c Release -v q | Out-Null; Pop-Location
  $dll = Get-ChildItem "$cc\bin\Release" -Recurse -Filter corpus-cloud.dll | Select-Object -First 1 -ExpandProperty FullName
  foreach ($id in $Providers) {
    $procs += Start-Process dotnet -ArgumentList @($dll, $id, '--reps', '1', '--wav', "$Web\wav", '--out', "$res\cloud-$id-$stamp.csv") `
      -WorkingDirectory $cc -NoNewWindow -PassThru -RedirectStandardOutput "$res\logs\$id.out.txt" -RedirectStandardError "$res\logs\$id.err.txt"
  }
}
if ($Local) {
  # Q4 from the model folder, Q8 from staging-models (not yet in the model folder; CLAUDE.md 10.1).
  # -Only matches by run name; the en-medical fine-tunes match it too and score-web-takes.ps1 skips them.
  $procs += Start-Process pwsh -ArgumentList @('-NoProfile', '-File', (Join-Path $repo '_scratch\biasing\_local_bias_ab.ps1'),
    '-Only', 'qwen3-asr 1.7b', '-Reps', '1', '-ModelDir', (Join-Path $env:APPDATA '.WhisperInk\staging-models'), '-Extra', "$Web\wav",
    '-Csv', "$res\local-qwen3-$stamp.csv", '-OutDir', "$res\logs", '-Label', 'web1-') `
    -WorkingDirectory (Join-Path $repo '_scratch\biasing') -NoNewWindow -PassThru `
    -RedirectStandardOutput "$res\logs\local.out.txt" -RedirectStandardError "$res\logs\local.err.txt"
}
$procs | Wait-Process
Get-ChildItem $res -Filter "*-$stamp.csv" | ForEach-Object { '{0}: {1} rows' -f $_.Name, @(Import-Csv $_.FullName).Count }
