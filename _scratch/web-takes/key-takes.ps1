<#
Builds the answer key for a set of takes from what the systems wrote, so a big set can be scored
without hand-checking every take. Works on any set folder with manifest.json (clips with their
length in seconds) and results\*.csv (corpus-cloud and _local_bias_ab.ps1 output), such as
ab-corpus\arch1 (WhisperInk's own archived takes).

For each take, the jurors (every cloud run and local Qwen3 Q8, list on) vote with their text. When at
least -Strong of the jurors who answered wrote the same thing (compared loosely: spacing, number
words and hyphens folded, as "T eleven" = "T11" and "non specific" = "nonspecific"), that text and
its formatting variants become the take's answer. Everything else goes to disputes.json with every
candidate and who wrote it, list on and off, for judging. A juror's request that failed doesn't vote.

Consensus is not truth: systems can share a mistake. checks.json lists the automatic answers that a
real minority (two jurors or more) wrote differently, worth a second look.

Takes already in answers.json keep their answer (a judged answer is never overwritten). Judged
answers go in with judge-takes.ps1.

  pwsh .\key-takes.ps1                              # ab-corpus\arch1
  pwsh .\key-takes.ps1 -Set <folder> -Strong 0.8
#>
param(
  [string]$Set = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\arch1'),
  [double]$Strong = 0.7,
  [int]$MinJurors = 6,
  # Sets keyed elsewhere: clips in these manifests are left out (short1's key, built in _scratch\short-takes)
  [string[]]$Skip = @(Join-Path $env:APPDATA '.WhisperInk\ab-corpus\short1\manifest.json')
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'norm.ps1')

$man = (Get-Content (Join-Path $Set 'manifest.json') -Raw | ConvertFrom-Json).clips
$skipIds = @{}
foreach ($f in $Skip) { if ($f -and (Test-Path $f)) { foreach ($p in (Get-Content $f -Raw | ConvertFrom-Json).clips.PSObject.Properties) { $skipIds[$p.Name] = $true } } }
$sec = @{}; foreach ($p in $man.PSObject.Properties) { if (-not $skipIds.ContainsKey($p.Name)) { $sec[$p.Name] = [double]$p.Value.sec } }
"clips keyed here: $($sec.Count) (left to another key: $(@($man.PSObject.Properties.Name | Where-Object { $skipIds.ContainsKey($_) }).Count))"

$texts = @{ BIAS = @{}; none = @{} }   # cond -> run -> clip -> raw text
foreach ($f in Get-ChildItem (Join-Path $Set 'results') -Filter *.csv | Where-Object Name -notmatch 'consensus|tally|scored') {
  foreach ($x in Import-Csv $f.FullName) {
    if (-not $sec.ContainsKey($x.Clip) -or $x.Run -like '*en-medical*') { continue }
    $c = if ($x.Bias -in 'BIAS', 'hotwords') { 'BIAS' } else { $x.Bias }
    if (-not $texts.ContainsKey($c)) { continue }
    if (-not $texts[$c].ContainsKey($x.Run)) { $texts[$c][$x.Run] = @{} }
    $texts[$c][$x.Run][$x.Clip] = [string]$x.Text
  }
}
# Jurors: the cloud runs and Qwen3 Q8; the Q4 the app ships is scored, not a juror
$jurors = @($texts.BIAS.Keys | Where-Object { $_ -notmatch '^qwen3-asr 1\.7b$' } | Sort-Object)
"jurors ($($jurors.Count)): $($jurors -join '; ')"

$keyFile = Join-Path $Set 'answers.json'
$key = [ordered]@{}
if (Test-Path $keyFile) {
  foreach ($p in (Get-Content $keyFile -Raw | ConvertFrom-Json).clips.PSObject.Properties) { $key[$p.Name] = $p.Value }
}
# Seeds: the owner's checked text for takes in the first corpus (ab-corpus\manifest.json), matched by
# source take. They're the answer whatever the jurors say, and they show how often consensus is right.
$seed = @{}
$ref1 = Join-Path (Split-Path $Set) 'manifest.json'
if (Test-Path $ref1) {
  foreach ($c in @((Get-Content $ref1 -Raw | ConvertFrom-Json).clips)) {
    if ($c.sourceTake -and $c.reference) { $id = 'a-' + $c.sourceTake.Substring(5); if ($sec.ContainsKey($id)) { $seed[$id] = $c.reference } }
  }
}
$disputes = [ordered]@{}; $checks = [ordered]@{}; $auto = 0; $kept = 0; $seedLog = @()
foreach ($clip in ($sec.Keys | Sort-Object)) {
  if ($key.Contains($clip) -and -not $key[$clip].auto -and -not $seed.ContainsKey($clip)) { $kept++; continue }   # judged by hand: keep
  $votes = @(foreach ($j in $jurors) {
    $t = $texts.BIAS[$j][$clip]
    if ($null -eq $t -or $t -like '<error*') { continue }
    [pscustomobject]@{ Juror = $j; Norm = (Norm $t); Loose = (Loose $t) }
  })
  if ($votes.Count -lt $MinJurors) { continue }
  $groups = @($votes | Group-Object Loose | Sort-Object Count -Descending)
  $top = $groups[0]; $share = $top.Count / $votes.Count
  if ($seed.ContainsKey($clip)) {
    $r = Norm $seed[$clip]
    $key[$clip] = [ordered]@{ sec = $sec[$clip]; right = @(@($r) + @($votes | Where-Object { $_.Loose -eq (Loose $r) } | ForEach-Object Norm) | Sort-Object -Unique); seeded = $true }
    $seedLog += [pscustomobject]@{ Clip = $clip; Consensus = $(if ($share -ge $Strong) { if ($top.Name -eq (Loose $r)) { 'right' } else { 'WRONG' } } else { 'none' }); Share = [Math]::Round($share, 2) }
    continue
  }
  if ($share -ge $Strong) {
    $right = @($top.Group.Norm | Sort-Object -Unique)
    $key[$clip] = [ordered]@{ sec = $sec[$clip]; right = $right; auto = $true; share = [Math]::Round($share, 2); silent = ($top.Name -eq '') }
    $auto++
    $minor = @($groups | Select-Object -Skip 1 | Where-Object Count -ge 2)
    if ($minor.Count) {
      $checks[$clip] = [ordered]@{ sec = $sec[$clip]; answer = $right[0]; share = [Math]::Round($share, 2)
        minority = @($minor | ForEach-Object { [ordered]@{ text = $_.Group[0].Norm; by = @($_.Group.Juror) } }) }
    }
  } else {
    if ($key.Contains($clip)) { $key.Remove($clip) }   # an automatic answer that no longer holds
    $cands = @{}
    foreach ($c in 'BIAS', 'none') { foreach ($run in $texts[$c].Keys) {
      $t = $texts[$c][$run][$clip]; if ($null -eq $t -or $t -like '<error*') { continue }
      $n = Norm $t; if (-not $cands.ContainsKey($n)) { $cands[$n] = [System.Collections.Generic.List[string]]::new() }
      $cands[$n].Add($(if ($c -eq 'BIAS') { $run } else { "$run (no list)" }))
    } }
    $disputes[$clip] = [ordered]@{ sec = $sec[$clip]
      candidates = @($cands.Keys | Sort-Object { -$cands[$_].Count } | ForEach-Object { [ordered]@{ text = $_; by = @($cands[$_]) } }) }
  }
}
[ordered]@{ made = (Get-Date).ToString('s'); strong = $Strong; jurors = $jurors; clips = $key } | ConvertTo-Json -Depth 6 | Set-Content $keyFile -Encoding utf8
$disputes | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $Set 'disputes.json') -Encoding utf8
$checks | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $Set 'checks.json') -Encoding utf8
"takes: $($sec.Count); answered automatically: $auto (with a minority of 2+: $($checks.Count)); judged earlier and kept: $kept; disputed: $($disputes.Count)"
if ($seedLog.Count) { "seeded from the owner's checked text: $($seedLog.Count); consensus on them: " + (($seedLog | Group-Object Consensus | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', ') }
foreach ($b in @(@(0, 3), @(3, 6), @(6, 1e9))) {
  $in = @($sec.Keys | Where-Object { $sec[$_] -ge $b[0] -and $sec[$_] -lt $b[1] })
  if ($in.Count) { '  {0}-{1} s: {2} takes, {3} answered, {4} disputed' -f $b[0], $(if ($b[1] -gt 1e8) { 'up' } else { $b[1] }), $in.Count, @($in | Where-Object { $key.Contains($_) }).Count, @($in | Where-Object { $disputes.Contains($_) }).Count }
}
