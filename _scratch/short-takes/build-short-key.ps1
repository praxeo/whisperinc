<#
Builds the answer key for the short-utterance set (ab-corpus\short1\answers.json), in the form
score-web-takes.ps1 reads. Each clip's answer comes from the first of:

  1. a reference made without any transcriber: the read-aloud script line (script2\manifest.json),
     or the owner's checked text (the first corpus, ab-corpus\manifest.json), found by source take;
     then, for elevenlabs-web's takes, the web key (web1\answers.json, judged 2026-12-06);
  2. judgments.json, the hand judgments of disputed takes ({clip: {right: [...], note, ambiguous}});
  3. agreement: at least -Strong of the jurors' outputs (every cloud run and local Qwen3 Q8, with and
     without the list) say the same thing once normalised. Every output that says the same thing in
     another form (number words, "ok") is accepted too. Mostly empty outputs make the take silent.

Takes with none of these are written to disputes.txt with every answer the jurors gave, for judging.
Agreement is not truth: a mistake every model shares passes. The seeded clips measure how often.

  pwsh .\build-short-key.ps1
#>
param(
  [string]$Set = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\short1'),
  [double]$Strong = 0.7
)
$ErrorActionPreference = 'Stop'
$corpus = Split-Path $Set

function Norm([string]$t) {
  if ([string]::IsNullOrWhiteSpace($t) -or $t -like '<error*') { return '' }
  $s = $t.ToLowerInvariant()
  $s = $s -replace '[‘’]', "'" -replace '[“”]', '"'
  $s = $s -replace '(?<=\w)-(?=\w)', ' '
  $s = $s -replace "[^a-z0-9%/'\. ]", ' '
  $s = $s -replace '(?<!\d)\.|\.(?!\d)', ' '
  $s = $s -replace "'s\b", 's' -replace "'", ''
  $s = $s -replace '\bhaem', 'hem' -replace '\boedem', 'edem' -replace 'aemia\b', 'emia' -replace '\bcentimetre', 'centimeter'
  $s = $s -replace '\bmilligrams?\b', 'mg' -replace '\bmillilit(er|re)s?\b', 'ml' -replace '\bpercent\b', '%'
  $s = $s -replace '\s+%', '%'
  (@($s -split '\s+' | Where-Object { $_ -ne '' -and $_ -notin 'um', 'uh', 'uhm', 'mm', 'hmm' })) -join ' '
}
# Forms that say the same thing: number words as digits ("four hundred" = 400, "twenty%" = 20%),
# ok/okay, alright, "16 dollars" = "$16" (Norm drops the $), "mg/kg" = "mg per kilogram", and spacing ("night light" = "nightlight",
# "4 2 0" = "420", "Zoom Scribe" = "ZoomScribe"). Used to group answers and to widen each answer to
# every juror output that says it in another form; a misspelling or another word is still different.
$num = @{ zero=0; one=1; two=2; three=3; four=4; five=5; six=6; seven=7; eight=8; nine=9; ten=10; eleven=11; twelve=12
  thirteen=13; fourteen=14; fifteen=15; sixteen=16; seventeen=17; eighteen=18; nineteen=19; twenty=20; thirty=30; forty=40
  fifty=50; sixty=60; seventy=70; eighty=80; ninety=90 }
# Contractions as Norm leaves them (apostrophe dropped), only where the spelling can't be another word
# ("its", "were", "well", "lets" can, so they stay).
$contr = @{ im = 'i am'; ive = 'i have'; hes = 'he is'; shes = 'she is'; thats = 'that is'; whats = 'what is'; youre = 'you are'
  theyre = 'they are'; dont = 'do not'; doesnt = 'does not'; didnt = 'did not'; isnt = 'is not'; cant = 'cannot'; wont = 'will not' }
function Same([string]$n) {
  $t = $n -replace '%', ' %' -replace '/', ' per ' -replace '\bkilograms?\b', 'kg'
  $w = @($t -split ' ' | Where-Object { $_ -and $_ -notin 'dollar', 'dollars' } | ForEach-Object { if ($num.ContainsKey($_)) { [string]$num[$_] } elseif ($contr.ContainsKey($_)) { $contr[$_] } elseif ($_ -eq 'ok') { 'okay' } elseif ($_ -eq 'alright') { 'all right' } else { $_ } })
  $s = ($w -join ' ') -replace '\b([1-9]) hundred\b', '${1}00' -replace '\b([1-9])00 ([1-9]\d?)\b', { [string](([int]$_.Groups[1].Value) * 100 + [int]$_.Groups[2].Value) }
  $s = $s -replace '\b([2-9]0) ([1-9])\b', { [string]([int]$_.Groups[1].Value + [int]$_.Groups[2].Value) }
  $s -replace ' ', ''
}
# An answer widened to every juror output that says the same thing in another form.
function Widen([string[]]$answers, $v) {
  $keys = @($answers | ForEach-Object { Same $_ })
  @(@($answers) + @($v | Where-Object { (Same $_.N) -in $keys } | ForEach-Object N)) | Sort-Object -Unique
}

$man = (Get-Content (Join-Path $Set 'manifest.json') -Raw | ConvertFrom-Json).clips
$clips = [ordered]@{}; foreach ($p in $man.PSObject.Properties) { $clips[$p.Name] = $p.Value }
$bySource = @{}; foreach ($k in $clips.Keys) { $bySource[$clips[$k].source] = $k }

# 1. References made without a transcriber
$seed = @{}
foreach ($src in @(@{ f = 'script2\manifest.json'; kind = 'script' }, @{ f = 'manifest.json'; kind = 'checked' })) {
  $p = Join-Path $corpus $src.f; if (-not (Test-Path $p)) { continue }
  $c = (Get-Content $p -Raw | ConvertFrom-Json).clips
  $items = if ($c -is [array]) { $c } else { $c.PSObject.Properties.Value }
  foreach ($it in $items) {
    $st = if ($it.sourceTake) { $it.sourceTake } elseif ($it.source) { $it.source } else { $null }
    if ($st -and $bySource.ContainsKey($st) -and $it.reference) { $seed[$bySource[$st]] = @{ right = @(Norm $it.reference); source = $src.kind } }
  }
}
# 1b. The web takes' key (web1\answers.json): agreement and hand judgments made on 2026-12-06
$webKey = @{}
$wk = Join-Path $corpus 'web1\answers.json'
if (Test-Path $wk) { foreach ($p in (Get-Content $wk -Raw | ConvertFrom-Json).clips.PSObject.Properties) { if ($clips.Contains($p.Name)) { $webKey[$p.Name] = $p.Value } } }
# 2. Hand judgments
$judged = @{}
$jp = Join-Path $Set 'judgments.json'
if (Test-Path $jp) { $jj = Get-Content $jp -Raw | ConvertFrom-Json; foreach ($p in $jj.PSObject.Properties) { $judged[$p.Name] = $p.Value } }

# Juror outputs: every cloud run and Qwen3 Q8, both conditions
$votes = @{}   # clip -> list of @{run; cond; n}
foreach ($f in Get-ChildItem (Join-Path $Set 'results') -Filter *.csv) {
  foreach ($x in Import-Csv $f.FullName) {
    if (-not $clips.Contains($x.Clip)) { continue }
    if ($x.Run -like '*en-medical*' -or $x.Run -eq 'qwen3-asr 1.7b') { continue }
    if ($x.Text -like '<error*') { continue }
    $cond = if ($x.Bias -in 'BIAS', 'hotwords') { 'list' } else { 'none' }
    if (-not $votes.ContainsKey($x.Clip)) { $votes[$x.Clip] = [System.Collections.Generic.List[object]]::new() }
    $votes[$x.Clip].Add([pscustomobject]@{ Run = $x.Run; Cond = $cond; N = (Norm $x.Text) })
  }
}

$out = [ordered]@{}; $disputes = @(); $count = @{ script = 0; checked = 0; 'web key' = 0; judged = 0; agreed = 0; silent = 0; ambiguous = 0; dispute = 0 }
foreach ($k in $clips.Keys) {
  $c = $clips[$k]
  $e = [ordered]@{ set = 'short'; recMs = $c.recMs; deliveredText = $c.deliveredText; deliveredProvider = $c.deliveredProvider }
  $v = if ($votes.ContainsKey($k)) { @($votes[$k]) } else { @() }
  if ($seed.ContainsKey($k)) {
    $e.right = @($seed[$k].right); $e.source = $seed[$k].source; $count[$seed[$k].source]++
  } elseif ($webKey.ContainsKey($k) -and -not $judged.ContainsKey($k)) {
    $w = $webKey[$k]; $e.right = @($w.right); $e.source = 'web key'
    if ($w.silent) { $e.silent = $true }
    if ($w.ambiguous) { $e.ambiguous = $true; $count.ambiguous++ } else { $count['web key']++ }
    if ($w.PSObject.Properties['reportedAs']) { $e.reportedAs = $w.reportedAs }
  } elseif ($judged.ContainsKey($k)) {
    $j = $judged[$k]; $e.right = @($j.right | ForEach-Object { Norm $_ }); $e.source = 'judged'; if ($j.note) { $e.note = $j.note }
    if ($j.ambiguous) { $e.ambiguous = $true; $count.ambiguous++ } else { $count.judged++ }
    if (@($e.right) -contains '' -and @($e.right).Count -eq 1) { $e.silent = $true }
  } elseif ($v.Count -ge 6) {
    $top = $v | Group-Object { Same $_.N } | Sort-Object Count -Descending | Select-Object -First 1
    if ($top.Count / $v.Count -ge $Strong) {
      $e.right = @($top.Group.N | Sort-Object -Unique); $e.source = 'agreed'
      if ($top.Name -eq '') { $e.silent = $true; $e.right = @(''); $count.silent++ } else { $count.agreed++ }
    }
  }
  if (-not $e.Contains('right')) {
    $count.dispute++
    $groups = $v | Group-Object { Same $_.N } | Sort-Object Count -Descending
    $disputes += "$k  $([Math]::Round($c.recMs / 1000.0, 1)) s  delivered by $($c.deliveredProvider): `"$($c.deliveredText)`""
    foreach ($g in $groups) {
      $who = ($g.Group | ForEach-Object { '{0}{1}' -f $_.Run, $(if ($_.Cond -eq 'none') { '(-)' } else { '' }) }) -join ', '
      $disputes += '   {0,2}  "{1}"  {2}' -f $g.Count, $g.Group[0].N, $who
    }
    $disputes += ''
    continue
  }
  if (-not $e.silent -and @($e.right | Where-Object { $_ }).Count) { $e.right = @(Widen @($e.right) $v) }
  $out[$k] = $e
}
[ordered]@{ made = (Get-Date -Format 's'); strong = $Strong; clips = $out } | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $Set 'answers.json') -Encoding utf8
$disputes | Set-Content (Join-Path $Set 'disputes.txt') -Encoding utf8

# How far agreement can be trusted: on the seeded clips, would agreement have given the reference?
$check = foreach ($k in $seed.Keys) {
  $v = if ($votes.ContainsKey($k)) { @($votes[$k]) } else { @() }
  if ($v.Count -lt 6) { continue }
  $top = $v | Group-Object { Same $_.N } | Sort-Object Count -Descending | Select-Object -First 1
  if ($top.Count / $v.Count -lt $Strong) { continue }
  [pscustomobject]@{ Clip = $k; Agreed = $top.Name; Reference = (Same $seed[$k].right[0]); Ok = ((Same $seed[$k].right[0]) -eq $top.Name) }
}
"$($clips.Count) clips: from the script $($count.script), checked by the owner $($count.checked), the web key $($count['web key']), judged $($count.judged), agreed $($count.agreed), silent $($count.silent), ambiguous $($count.ambiguous); disputed $($count.dispute) (disputes.txt)"
"agreement on the clips with a reference: $(@($check | Where-Object Ok).Count) of $(@($check).Count) right"
$check | Where-Object { -not $_.Ok } | ForEach-Object { '   {0}: agreed "{1}", reference "{2}"' -f $_.Clip, $_.Agreed, $_.Reference }
