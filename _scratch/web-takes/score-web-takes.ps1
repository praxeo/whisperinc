<#
Scores provider runs on the web takes against the answer key (web1\answers.json): for each run and
condition, the short takes (under 3 s) it got right, wrong, empty, text written for a silent take,
and the term list recited (which TranscriptGuard refuses); the takes the owner reported as wrong in
elevenlabs-web; and the median time a short take took. The text elevenlabs-web delivered (Scribe v2
Medical with the web's keyterms) is scored as its own run, "web: scribe medical as delivered".

The key holds every acceptable answer per take, normalised the way Norm below normalises (case,
punctuation, hyphens, British spellings, mg/ml/%): "T11" and "T eleven" both count, a misspelled
term or a different word does not. Takes marked ambiguous are skipped until the owner judges them.
Takes without an answer (longer ones, or saved after the key was made) are skipped: judge new ones
with consensus-web-takes.ps1, then add them to the key.

  pwsh .\score-web-takes.ps1                 # list on (the shipped request)
  pwsh .\score-web-takes.ps1 -Cond none      # no list
  pwsh .\score-web-takes.ps1 -Misses         # also every wrong answer, per run
#>
param(
  [string]$Web = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus\web1'),
  [ValidateSet('BIAS', 'none')][string]$Cond = 'BIAS',
  [string[]]$Csv,
  [switch]$Misses,
  [string]$Out
)
$ErrorActionPreference = 'Stop'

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

$key = (Get-Content (Join-Path $Web 'answers.json') -Raw | ConvertFrom-Json).clips
$ans = @{}; foreach ($p in $key.PSObject.Properties) { $ans[$p.Name] = $p.Value }

if (-not $Csv) { $Csv = Get-ChildItem (Join-Path $Web 'results') -Filter *.csv | Where-Object Name -notmatch 'consensus|tally|scored' | ForEach-Object FullName }
$rows = foreach ($f in $Csv) {
  foreach ($x in Import-Csv $f) {
    if (-not $ans.ContainsKey($x.Clip) -or $x.Run -like '*en-medical*') { continue }
    $c = if ($x.Bias -in 'BIAS', 'hotwords') { 'BIAS' } else { $x.Bias }
    if ($c -eq $Cond) { [pscustomobject]@{ Run = $x.Run; Clip = $x.Clip; Text = $x.Text; Ms = $x.Ms } }
  }
}
if ($Cond -eq 'BIAS') {
  $rows = @($rows) + @(foreach ($k in $ans.Keys) { if ($ans[$k].deliveredModel -eq 'scribe_v2_medical') {
    [pscustomobject]@{ Run = 'web: scribe medical as delivered'; Clip = $k; Text = $ans[$k].deliveredByScribeMedical; Ms = '' } } })
  # The short set (short-takes\build-short-key.ps1): the text WhisperInk pasted, from whichever provider was active
  $rows = @($rows) + @(foreach ($k in $ans.Keys) { if ($ans[$k].PSObject.Properties['deliveredText']) {
    [pscustomobject]@{ Run = 'app: as delivered (provider of the day)'; Clip = $k; Text = $ans[$k].deliveredText; Ms = '' } } })
}

$scored = foreach ($r in $rows) {
  $a = $ans[$r.Clip]
  if ($a.ambiguous) { continue }
  $mine = Norm $r.Text
  [string[]]$right = @($a.right)
  $kind = if ($mine -in $right) { 'right' }
          elseif ($a.silent -and $mine -match 'following words|ascites syncopal pleuritic') { 'list refused' }
          elseif ($a.silent) { 'text on silence' }
          elseif ($mine -eq '') { 'empty' }
          else { 'wrong' }
  [pscustomobject]@{ Run = $r.Run; Clip = $r.Clip; Set = $a.set; Reported = [bool]$a.PSObject.Properties['reportedAs']; Kind = $kind; Mine = $mine; Right = $right[0]; Ms = $r.Ms }
}
if ($Out) { $scored | Export-Csv $Out -NoTypeInformation -WarningAction SilentlyContinue }

"condition: $Cond; answer key: $($ans.Count) takes, $(@($ans.Values | Where-Object ambiguous).Count) waiting for the owner's ear"
$table = $scored | Group-Object Run | ForEach-Object {
  $s = @($_.Group | Where-Object Set -eq 'short'); $rep = @($_.Group | Where-Object Reported)
  $ms = @($s | Where-Object { $_.Ms -match '^\d+$' } | ForEach-Object { [int]$_.Ms } | Sort-Object)
  [pscustomobject]@{
    Run = $_.Name
    'Short right' = '{0}/{1}' -f @($s | Where-Object Kind -eq 'right').Count, $s.Count
    Pct = if ($s.Count) { [Math]::Round(100.0 * @($s | Where-Object Kind -eq 'right').Count / $s.Count, 1) } else { 0 }
    Wrong = @($s | Where-Object Kind -eq 'wrong').Count
    Empty = @($s | Where-Object Kind -eq 'empty').Count
    'Text on silence' = @($s | Where-Object Kind -eq 'text on silence').Count
    'List refused' = @($s | Where-Object Kind -eq 'list refused').Count
    'Reported right' = '{0}/{1}' -f @($rep | Where-Object Kind -eq 'right').Count, $rep.Count
    'Median ms' = if ($ms.Count) { $ms[[int]($ms.Count / 2)] } else { '' }
  }
}
$table | Sort-Object Pct -Descending | Format-Table -AutoSize | Out-String -Width 220
if ($Misses) {
  foreach ($g in ($scored | Where-Object { $_.Kind -ne 'right' } | Group-Object Run | Sort-Object Name)) {
    "-- $($g.Name)"
    $g.Group | ForEach-Object { '   [{0}] "{1}" for "{2}"{3}' -f $_.Kind, $_.Mine, $_.Right, $(if ($_.Reported) { '  (reported)' } else { '' }) }
  }
}
