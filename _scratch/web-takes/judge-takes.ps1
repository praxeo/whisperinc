<#
Adds judged answers to a set's answer key: reads a judgments file ({clip: {right: [texts], ambiguous,
note}}, written by whoever judged disputes.json) and puts each clip into answers.json with its right
answers normalised (norm.ps1), marked judged. key-takes.ps1 never overwrites a judged answer, so
rebuild the automatic part at any time. A clip marked ambiguous is kept out of scoring until the
owner listens to it.

  pwsh .\judge-takes.ps1 -Judgments <file>                 # ab-corpus\arch1
  pwsh .\judge-takes.ps1 -Set <folder> -Judgments <file>
#>
param(
  [string]$Set = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\arch1'),
  [Parameter(Mandatory)][string[]]$Judgments
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'norm.ps1')
$keyFile = Join-Path $Set 'answers.json'
$doc = Get-Content $keyFile -Raw | ConvertFrom-Json
$key = [ordered]@{}; foreach ($p in $doc.clips.PSObject.Properties) { $key[$p.Name] = $p.Value }
$man = (Get-Content (Join-Path $Set 'manifest.json') -Raw | ConvertFrom-Json).clips
$n = 0; $amb = 0; $unknown = @()
foreach ($f in $Judgments) {
  foreach ($p in (Get-Content $f -Raw | ConvertFrom-Json).PSObject.Properties) {
    $clip = $p.Name; $j = $p.Value
    if (-not $man.PSObject.Properties[$clip]) { $unknown += $clip; continue }
    $right = @(@($j.right) | Where-Object { $null -ne $_ } | ForEach-Object { Norm $_ } | Sort-Object -Unique)
    $e = [ordered]@{ sec = [double]$man.$clip.sec; right = $right; judged = $true; silent = (@($right).Count -eq 1 -and $right[0] -eq '') }
    if ($j.ambiguous) { $e.ambiguous = $true; $amb++ }
    if ($j.note) { $e.note = [string]$j.note }
    $key[$clip] = $e; $n++
  }
}
[ordered]@{ made = $doc.made; strong = $doc.strong; jurors = $doc.jurors; judgedAt = (Get-Date).ToString('s'); clips = $key } | ConvertTo-Json -Depth 6 | Set-Content $keyFile -Encoding utf8
"judged answers added: $n ($amb ambiguous, waiting for the owner's ear)$(if ($unknown.Count) { "; not in the set: $($unknown -join ', ')" })"
