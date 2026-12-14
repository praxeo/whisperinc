<#
Scores provider runs on any set of takes against its answer key (answers.json, from key-takes.ps1
and judge-takes.ps1): for each run, the takes it got exactly right under 3 s and from 3 s up, its
word error rate against the nearest right answer, and how many were wrong, empty, failed requests,
text written for a silent take, or the term list recited (which TranscriptGuard refuses); for the
web takes also the ones the owner reported; and the median time a take under 3 s took.

Like score-web-takes.ps1, but buckets by length instead of the web set's "short" label, so it also
scores ab-corpus\arch1 (WhisperInk's own archived takes). Seeded answers (the owner's checked text)
and judged ones score the same as automatic ones; -Only seeded|judged|auto scores just that kind.

A failed request counts against the run (every word wrong) but is shown apart: Soniox, Deepgram and
Chirp 3 report an empty transcript as a failed request, so on a silent take it isn't a fault.

  pwsh .\score-takes.ps1                    # ab-corpus\arch1, list on
  pwsh .\score-takes.ps1 -Topic clinical    # only takes labelled clinical in topics.tsv
  pwsh .\score-takes.ps1 -Cond none
  pwsh .\score-takes.ps1 -Misses -Run 'elevenlabs scribe v3'
#>
param(
  [string]$Set = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\arch1'),
  [ValidateSet('BIAS', 'none')][string]$Cond = 'BIAS',
  [ValidateSet('all', 'seeded', 'judged', 'auto')][string]$Only = 'all',
  [string[]]$Keys = @(Join-Path $env:APPDATA '.WhisperInk\ab-corpus\short1\answers.json'),   # other keys covering some clips

  # Score only takes of one topic, from topics.tsv in the set (clip<TAB>clinical|everyday|unclear)
  [ValidateSet('all', 'clinical', 'everyday', 'unclear')][string]$Topic = 'all',
  # Count fillers ("i mean", "like", "you know", "oh") and stutters ("no no") as words. Off by default:
  # WhisperInk asks ElevenLabs for clean text (no_verbatim), so leaving them out isn't an error
  [switch]$Verbatim,
  [string]$Run,
  [switch]$Misses,
  [string]$Out
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'norm.ps1')

function WordDist([string]$a, [string]$b) {   # word-level edit distance
  $x = @($a -split ' ' | Where-Object { $_ }); $y = @($b -split ' ' | Where-Object { $_ })
  if ($x.Count -eq 0) { return $y.Count }; if ($y.Count -eq 0) { return $x.Count }
  $prev = [int[]](0..$y.Count)
  for ($i = 1; $i -le $x.Count; $i++) {
    $cur = [int[]]::new($y.Count + 1); $cur[0] = $i
    for ($j = 1; $j -le $y.Count; $j++) {
      $cur[$j] = [Math]::Min([Math]::Min($prev[$j] + 1, $cur[$j - 1] + 1), $prev[$j - 1] + [int]($x[$i - 1] -ne $y[$j - 1]))
    }
    $prev = $cur
  }
  $prev[$y.Count]
}

# What an answer rests on. arch1's key marks seeded/judged/auto; short1's (built in _scratch\short-takes)
# names its source: script or checked (a reference made without a transcriber), judged, "web key", agreed.
function KindOf($a) {
  if ($a.seeded -or $a.source -in 'script', 'checked') { 'seeded' }
  elseif ($a.auto -or $a.source -eq 'agreed') { 'auto' }
  else { 'judged' }
}

# Defill: the transcript without fillers and stutters, applied to answers and runs alike
function Defill([string]$s) {
  if (-not $s) { return '' }
  $s = " $s " -replace ' (i mean|you know) ', ' ' -replace ' (i mean|you know) ', ' '
  $w = @($s -split ' ' | Where-Object { $_ -and $_ -notin 'like', 'oh', 'ah', 'ha', 'haha', 'er', 'mhm' })
  $o = [System.Collections.Generic.List[string]]::new()
  foreach ($x in $w) { if ($o.Count -eq 0 -or $o[$o.Count - 1] -ne $x) { $o.Add($x) } }
  $o -join ' '
}

$ans = @{}
$man = if (Test-Path (Join-Path $Set 'manifest.json')) { (Get-Content (Join-Path $Set 'manifest.json') -Raw | ConvertFrom-Json).clips } else { $null }
# The set's own key, then keys built elsewhere for some of its clips (short1's, for arch1), clip names shared
foreach ($kf in @((Join-Path $Set 'answers.json')) + @($Keys)) {
  if (-not $kf -or -not (Test-Path $kf)) { continue }
  foreach ($p in (Get-Content $kf -Raw | ConvertFrom-Json).clips.PSObject.Properties) {
    if ($ans.ContainsKey($p.Name)) { continue }
    $own = $kf -eq (Join-Path $Set 'answers.json')
    if (-not $own -and (-not $man -or -not $man.PSObject.Properties[$p.Name])) { continue }
    $a = $p.Value; $kind = KindOf $a
    if ($Only -ne 'all' -and $kind -ne $Only) { continue }
    if ($null -eq $a.sec -and $null -eq $a.recMs -and $man) { $a | Add-Member sec ([double]$man.($p.Name).sec) -Force }
    $ans[$p.Name] = $a
  }
}
function Sec($a) { if ($null -ne $a.sec) { [double]$a.sec } else { [double]$a.recMs / 1000 } }
if ($Topic -ne 'all') {
  $tf = Join-Path $Set 'topics.tsv'
  if (-not (Test-Path $tf)) { throw "no topics.tsv in $Set" }
  $topicOf = @{}; foreach ($l in Get-Content $tf) { $p = $l -split "`t"; if ($p.Count -ge 2) { $topicOf[$p[0]] = $p[1].Trim() } }
  foreach ($k in @($ans.Keys)) { if ($topicOf[$k] -ne $Topic) { $ans.Remove($k) } }
}

$rows = foreach ($f in Get-ChildItem (Join-Path $Set 'results') -Filter *.csv | Where-Object Name -notmatch 'consensus|tally|scored') {
  foreach ($x in Import-Csv $f.FullName) {
    if (-not $ans.ContainsKey($x.Clip) -or $x.Run -like '*en-medical*') { continue }
    $c = if ($x.Bias -in 'BIAS', 'hotwords') { 'BIAS' } else { $x.Bias }
    if ($c -eq $Cond) { [pscustomobject]@{ Run = $x.Run; Clip = $x.Clip; Text = $x.Text; Ms = $x.Ms } }
  }
}
if ($Cond -eq 'BIAS') {   # the web set's delivered text (elevenlabs-web's Scribe v2 Medical)
  $rows = @($rows) + @(foreach ($k in $ans.Keys) { if ($ans[$k].deliveredModel -eq 'scribe_v2_medical') {
    [pscustomobject]@{ Run = 'web: scribe medical as delivered'; Clip = $k; Text = $ans[$k].deliveredByScribeMedical; Ms = '' } } })
}

$scored = foreach ($r in $rows) {
  $a = $ans[$r.Clip]
  if ($a.ambiguous) { continue }
  [string[]]$right = @($a.right)
  $failed = $r.Text -like '<error*'
  $mine = if ($failed) { '' } else { Norm $r.Text }
  if (-not $Verbatim) { $mine = Defill $mine; $right = @($right | ForEach-Object { Defill $_ } | Sort-Object -Unique) }
  $kind = if ($mine -in $right) { 'right' }
          elseif ($a.silent -and $mine -match 'following words|ascites syncopal pleuritic') { 'list refused' }
          elseif ($a.silent) { 'text on silence' }
          elseif ($failed) { 'failed' }
          elseif ($mine -eq '') { 'empty' }
          else { 'wrong' }
  $best = @($right | Sort-Object { WordDist $mine $_ })[0]
  $words = @($best -split ' ' | Where-Object { $_ }).Count
  [pscustomobject]@{ Run = $r.Run; Clip = $r.Clip; Sec = (Sec $a); Reported = [bool]$a.PSObject.Properties['reportedAs']
    Kind = $kind; Mine = $mine; Right = $best; Errs = $(if ($kind -in 'right', 'list refused') { 0 } else { WordDist $mine $best }); Words = $words; Ms = $r.Ms }
}
if ($Run) { $scored = @($scored | Where-Object Run -like "*$Run*") }
if ($Out) { $scored | Export-Csv $Out -NoTypeInformation -WarningAction SilentlyContinue }

$anyReported = @($ans.Values | Where-Object { $_.PSObject.Properties['reportedAs'] }).Count -gt 0
$kinds = $ans.Values | Group-Object { KindOf $_ } | ForEach-Object { "$($_.Count) $($_.Name)" }
"set: $(Split-Path $Set -Leaf); condition: $Cond; topic: $Topic; answers: $($ans.Count) ($($kinds -join ', ')), $(@($ans.Values | Where-Object ambiguous).Count) waiting for the owner's ear"
$table = $scored | Group-Object Run | ForEach-Object {
  $g = $_.Group; $s = @($g | Where-Object Sec -lt 3); $l = @($g | Where-Object Sec -ge 3); $rep = @($g | Where-Object Reported)
  $ms = @($s | Where-Object { $_.Ms -match '^\d+$' } | ForEach-Object { [int]$_.Ms } | Sort-Object)
  $o = [ordered]@{
    Run = $_.Name
    'Right <3 s' = '{0}/{1}' -f @($s | Where-Object Kind -eq 'right').Count, $s.Count
    '% <3 s' = if ($s.Count) { [Math]::Round(100.0 * @($s | Where-Object Kind -eq 'right').Count / $s.Count, 1) } else { 0 }
    'Right 3 s+' = '{0}/{1}' -f @($l | Where-Object Kind -eq 'right').Count, $l.Count
    '% 3 s+' = if ($l.Count) { [Math]::Round(100.0 * @($l | Where-Object Kind -eq 'right').Count / $l.Count, 1) } else { 0 }
    'Word err %' = [Math]::Round(100.0 * ($g | Measure-Object Errs -Sum).Sum / [Math]::Max(1, ($g | Measure-Object Words -Sum).Sum), 1)
    Wrong = @($g | Where-Object Kind -eq 'wrong').Count
    Empty = @($g | Where-Object Kind -eq 'empty').Count
    Failed = @($g | Where-Object Kind -eq 'failed').Count
    'Text on silence' = @($g | Where-Object Kind -eq 'text on silence').Count
    'List refused' = @($g | Where-Object Kind -eq 'list refused').Count
  }
  if ($anyReported) { $o['Reported right'] = '{0}/{1}' -f @($rep | Where-Object Kind -eq 'right').Count, $rep.Count }
  $o['Median ms <3 s'] = if ($ms.Count) { $ms[[int]($ms.Count / 2)] } else { '' }
  [pscustomobject]$o
}
$table | Sort-Object '% <3 s' -Descending | Format-Table -AutoSize | Out-String -Width 260
if ($Misses) {
  foreach ($g in ($scored | Where-Object { $_.Kind -ne 'right' } | Group-Object Run | Sort-Object Name)) {
    "-- $($g.Name)"
    $g.Group | Sort-Object Sec | ForEach-Object { '   [{0}] "{1}" for "{2}"{3}' -f $_.Kind, $_.Mine, $_.Right, $(if ($_.Reported) { '  (reported)' } else { '' }) }
  }
}
