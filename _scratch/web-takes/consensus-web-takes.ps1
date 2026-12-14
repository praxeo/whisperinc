<#
Judges takes that have no answer yet: scores every run against a leave-one-out consensus of the
other strong systems (the cloud providers and local Qwen3 Q8; never the delivered answer, which is
Scribe Medical again). A take has a consensus when at least -Strong of the other jurors wrote the
same normalised text. Use -Out to get the per-take rows, read the disagreements, and add the right
answers to web1\answers.json (score-web-takes.ps1 then scores against them).

Consensus is not truth: on 2026-12-06 it was wrong where several systems shared a mistake, and 21
short takes had none at all. Read the disputes before adding an answer.

  pwsh .\consensus-web-takes.ps1 -Out consensus-BIAS.csv
#>
param(
  [string]$Web = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\web1'),
  [string]$Bias = 'BIAS',          # which condition to score: BIAS (the shipped request) or none
  [double]$Strong = 0.7,           # share of the other jurors that must agree for a consensus
  [string]$Out
)
$ErrorActionPreference = 'Stop'

function Norm([string]$t) {
  if ([string]::IsNullOrWhiteSpace($t) -or $t -like '<error*') { return '' }
  $s = $t.ToLowerInvariant()
  $s = $s -replace '[‘’]', "'" -replace '[“”]', '"'
  $s = $s -replace '(?<=\w)-(?=\w)', ' '                 # hyphenated -> spaced
  $s = $s -replace "[^a-z0-9%/'\. ]", ' '                 # drop other punctuation
  $s = $s -replace '(?<!\d)\.|\.(?!\d)', ' '              # periods except decimals
  $s = $s -replace "'s\b", 's' -replace "'", ''
  $s = $s -replace '\bhaem', 'hem' -replace '\boedem', 'edem' -replace 'aemia\b', 'emia' -replace '\bcentimetre', 'centimeter'
  $s = $s -replace '\bmilligrams?\b', 'mg' -replace '\bmillilit(er|re)s?\b', 'ml' -replace '\bpercent\b', '%'
  $s = $s -replace '\s+%', '%'
  $words = @($s -split '\s+' | Where-Object { $_ -ne '' -and $_ -notin 'um','uh','uhm','mm','hmm' })
  return ($words -join ' ')
}

# Original delivered answers (elevenlabs-web, Scribe v2 Medical with the web's keyterms, webm upload)
$meta = @{}
foreach ($f in Get-ChildItem (Join-Path $Web 'raw') -Filter *.json) {
  $j = Get-Content $f.FullName -Raw | ConvertFrom-Json
  $clip = 'w-' + $f.BaseName.Substring(0, 12)
  $meta[$clip] = [pscustomobject]@{ Clip = $clip; RecMs = [int]$j.rec_ms; Model = $j.model; Text = [string]$j.text; Saved = $j.saved_at }
}

# Every run's text for the chosen condition
$texts = @{}   # run -> clip -> text
foreach ($f in Get-ChildItem (Join-Path $Web 'results') -Filter *.csv) {
  foreach ($x in Import-Csv $f.FullName) {
    if (-not $meta.ContainsKey($x.Clip)) { continue }
    if ($x.Run -like '*en-medical*') { continue }   # rejected fine-tunes the local script also ran
    $cond = if ($x.Bias -in 'BIAS', 'hotwords') { 'BIAS' } else { $x.Bias }
    if ($cond -ne $Bias) { continue }
    if (-not $texts.ContainsKey($x.Run)) { $texts[$x.Run] = @{} }
    $texts[$x.Run][$x.Clip] = [string]$x.Text
  }
}
# The delivered web answer counts as a run too (only when scoring the list-on condition)
if ($Bias -eq 'BIAS') {
  $texts['web: scribe medical as delivered'] = @{}
  foreach ($m in $meta.Values) { if ($m.Model -eq 'scribe_v2_medical') { $texts['web: scribe medical as delivered'][$m.Clip] = $m.Text } }
}
$runs = @($texts.Keys | Sort-Object)
# Jurors: the cloud systems and the better local model. The delivered answer is not a juror
# (it is Scribe Medical again), so it never votes for itself twice.
$jurors = @($runs | Where-Object { $_ -notlike 'web:*' -and $_ -notmatch 'q4|^qwen3-asr 1\.7b$' })

$rows = foreach ($clip in ($meta.Keys | Sort-Object)) {
  foreach ($run in $runs) {
    if (-not $texts[$run].ContainsKey($clip)) { continue }
    $mine = Norm $texts[$run][$clip]
    $others = @($jurors | Where-Object { $_ -ne $run -and $texts[$_].ContainsKey($clip) -and -not ($run -like 'web:*' -and $_ -like '*scribe v2 medical*') } |
                ForEach-Object { Norm $texts[$_][$clip] })
    if ($others.Count -lt 4) { continue }
    $top = $others | Group-Object | Sort-Object Count -Descending | Select-Object -First 1
    $share = $top.Count / $others.Count
    [pscustomobject]@{
      Clip = $clip; Run = $run; RecMs = $meta[$clip].RecMs
      Words = if ($top.Name) { @($top.Name -split ' ').Count } else { 0 }
      Consensus = $top.Name; Share = [Math]::Round($share, 2); Strong = ($share -ge $Strong)
      Mine = $mine; Agrees = ($mine -eq $top.Name)
    }
  }
}
if ($Out) { $rows | Export-Csv $Out -NoTypeInformation -WarningAction SilentlyContinue }

function Bucket($ms) { if ($ms -lt 3000) { 'short <3s' } elseif ($ms -lt 10000) { 'mid 3-10s' } else { 'long 10s+' } }
"condition: $Bias; jurors: $($jurors.Count); strong consensus = at least $([int]($Strong*100))% of the other jurors agree"
"takes with a strong consensus, by length: " + (($rows | Where-Object Strong | Select-Object Clip, RecMs -Unique | Group-Object { Bucket $_.RecMs } | ForEach-Object { "$($_.Name)=$($_.Count)" }) -join ', ')
$summary = $rows | Where-Object Strong | Group-Object Run | ForEach-Object {
  $g = $_.Group
  $o = [ordered]@{ Run = $_.Name }
  foreach ($b in 'short <3s', 'mid 3-10s', 'long 10s+') {
    $x = @($g | Where-Object { (Bucket $_.RecMs) -eq $b })
    $o[$b] = if ($x.Count) { '{0}/{1}' -f @($x | Where-Object Agrees).Count, $x.Count } else { '-' }
  }
  $s = @($g | Where-Object { $_.RecMs -lt 3000 })
  $o.ShortPct = if ($s.Count) { [Math]::Round(100.0 * @($s | Where-Object Agrees).Count / $s.Count, 1) } else { 0 }
  $o.ShortEmpty = @($s | Where-Object { -not $_.Agrees -and $_.Mine -eq '' }).Count
  [pscustomobject]$o
}
$summary | Sort-Object ShortPct -Descending | Format-Table -AutoSize | Out-String -Width 200

