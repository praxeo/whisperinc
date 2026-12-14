<#
Gathers, for every clip in the short-utterance set (ab-corpus\short1), what each model in the
line-up wrote, from runs already made on the same audio, so nothing is uploaded twice:

  - ab-corpus\arch1\results: the archive set (takes under 6 s; same clip names, a-<take id>);
  - ab-corpus\web1\results: elevenlabs-web's takes (same clip names, w-<12 hex>);
  - ab-corpus\script2\results and results\qwen3-q8-2026-11-23\ab.csv: the read-aloud session,
    which arch1 leaves out, mapped to short1 clips by source take;
  - ab-corpus\short1\extra\results: runs on short1's own clips that are in neither (takes over 6 s
    with four words or fewer): run-web-takes.ps1 -Web <short1>\extra -Local.

Writes ab-corpus\short1\results\roster.csv (Run, Bias, Clip, Text, Ms, From), which
build-short-key.ps1 and score-web-takes.ps1 -Web <short1> read. Per model, condition and clip the
first source above wins, and within a source the newest file. Then reports which clips still lack
which model.

  pwsh .\collect-short-results.ps1
#>
param(
  [string]$Corpus = (Join-Path $env:APPDATA '.WhisperInk\ab-corpus'),
  [string[]]$Roster = @('elevenlabs scribe v2 medical', 'elevenlabs scribe v3', 'elevenlabs scribe v2', 'soniox async v6 strict+general',
    'google chirp 3', 'zoom scribe pro', 'deepgram nova-3 medical', 'omi flagship', 'mistral voxtral small transcribe 3',
    'qwen3-asr 1.7b', 'qwen3-asr 1.7b q8_0'),
  [string[]]$EmptyWhenNoResult = @('soniox async v6 strict+general', 'deepgram nova-3 medical', 'google chirp 3', 'omi flagship')
)
$ErrorActionPreference = 'Stop'
$set = Join-Path $Corpus 'short1'
$clips = (Get-Content (Join-Path $set 'manifest.json') -Raw | ConvertFrom-Json).clips.PSObject.Properties.Name
$want = [System.Collections.Generic.HashSet[string]]::new([string[]]$clips)

# script2 line id -> short1 clip (a- + the take id without "take-")
$lineToClip = @{}
$s2 = (Get-Content (Join-Path $Corpus 'script2\manifest.json') -Raw | ConvertFrom-Json).clips
foreach ($it in @(if ($s2 -is [array]) { $s2 } else { $s2.PSObject.Properties.Value })) {
  $c = 'a-' + $it.sourceTake.Substring(5); if ($want.Contains($c)) { $lineToClip[[IO.Path]::GetFileNameWithoutExtension($it.file)] = $c }
}

function Files($dir, $filter = '*.csv') {
  if (-not (Test-Path $dir)) { return @() }
  @(Get-ChildItem $dir -Filter $filter | Where-Object Name -notmatch '^(scored|consensus|tally|short-tally|lists|roster)|relabeled' | Sort-Object LastWriteTime -Descending)
}
$sources = @(
  @{ name = 'arch1'; files = (Files (Join-Path $Corpus 'arch1\results')); map = $null },
  @{ name = 'web1'; files = (Files (Join-Path $Corpus 'web1\results')); map = $null },
  @{ name = 'script2'; files = (Files (Join-Path $Corpus 'script2\results')) + (Files (Join-Path $Corpus 'results\qwen3-q8-2026-11-23') 'ab.csv'); map = $lineToClip },
  @{ name = 'short1'; files = (Files (Join-Path $set 'extra\results')); map = $null }
)
$seen = @{}; $rows = [System.Collections.Generic.List[object]]::new()
foreach ($src in $sources) {
  foreach ($f in $src.files) {
    foreach ($x in Import-Csv $f.FullName) {
      if ($x.Run -notin $Roster) { continue }
      $clip = if ($src.map) { $src.map[$x.Clip] } else { $x.Clip }
      if (-not $clip -or -not $want.Contains($clip)) { continue }
      $cond = if ($x.Bias -in 'BIAS', 'hotwords') { 'BIAS' } elseif ($x.Bias -eq 'none') { 'none' } else { continue }
      $text = $x.Text; $note = ''
      if ($text -like '<error*') {
        # Soniox, Deepgram and Chirp 3 report an empty transcript as no result (CLAUDE.md 10.2), and Omi
        # refuses a take it can't hear (422 unsafe_short_transcript): for accuracy those are empty answers.
        # Checked in the 2026-12-07 logs: none of their no-result rows was an HTTP or rate-limit failure.
        # Anything else (Zoom's 502/520) is a failed request: let another source fill it, else leave it out.
        if ($x.Run -in $EmptyWhenNoResult -and $text -like '<error: no result*') { $text = ''; $note = ' (no result = nothing heard)' }
        else { continue }
      }
      $k = "$($x.Run)|$cond|$clip"; if ($seen.ContainsKey($k)) { continue }; $seen[$k] = 1
      $rows.Add([pscustomobject]@{ Run = $x.Run; Bias = $cond; Clip = $clip; Text = $text; Ms = $x.Ms; From = "$($src.name):$($f.Name)$note" })
    }
  }
}
$out = Join-Path $set 'results'; New-Item -ItemType Directory -Force $out | Out-Null
$rows | Export-Csv (Join-Path $out 'roster.csv')
"$($rows.Count) outputs for $($clips.Count) clips"
foreach ($run in $Roster) { foreach ($cond in 'BIAS', 'none') {
  $have = @($rows | Where-Object { $_.Run -eq $run -and $_.Bias -eq $cond }).Count
  if ($have -lt $clips.Count) { '   {0,-36} {1,-4}: {2} of {3}' -f $run, $cond, $have, $clips.Count }
} }
