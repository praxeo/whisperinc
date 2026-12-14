# Text normalisation shared by the take-scoring scripts (dot-source it).
# Norm: what counts as the same transcript: case, punctuation, hyphens, British spellings, mg/ml/%,
#   fillers. A misspelled term or a different word still differs.
# Loose: Norm, then number words as digits, "okay"/"ok" and "alright"/"all right" folded, and the
#   spaces removed, so formatting choices ("T eleven"/"T11", "non specific"/"nonspecific") match.
#   Used to group what systems wrote, never to accept a different word.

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

$script:NumWords = @{ zero = 0; one = 1; two = 2; three = 3; four = 4; five = 5; six = 6; seven = 7; eight = 8; nine = 9; ten = 10
  eleven = 11; twelve = 12; thirteen = 13; fourteen = 14; fifteen = 15; sixteen = 16; seventeen = 17; eighteen = 18; nineteen = 19
  twenty = 20; thirty = 30; forty = 40; fifty = 50; sixty = 60; seventy = 70; eighty = 80; ninety = 90 }
function Loose([string]$t) {
  $s = Norm $t
  if ($s -eq '') { return '' }
  $s = [regex]::Replace($s, '\b(twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety) (one|two|three|four|five|six|seven|eight|nine)\b',
    { param($m) [string]($script:NumWords[$m.Groups[1].Value] + $script:NumWords[$m.Groups[2].Value]) })
  $s = [regex]::Replace($s, '\b(' + (($script:NumWords.Keys) -join '|') + ')\b', { param($m) [string]$script:NumWords[$m.Groups[1].Value] })
  $s = $s -replace '(\d) point (\d)', '$1.$2' -replace '\bok\b', 'okay' -replace '\ball right\b', 'alright'
  $s -replace ' ', ''
}
