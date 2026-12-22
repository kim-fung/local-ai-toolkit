# Parse a complete whisper-cli response before releasing any text to the caller.
function ConvertFrom-SpeechSegments([string]$Text) {
    $previous = ''
    $lines = foreach ($line in ($Text -split '\r?\n')) {
        if (!$line.Trim()) { continue }
        if ($line -notmatch '^\[([0-9]{2}:[0-5][0-9]:[0-5][0-9])\.([0-9]{3}) --> ([0-9]{2}:[0-5][0-9]:[0-5][0-9]\.[0-9]{3})\]\s*(\S.*)$') {
            throw 'Malformed timestamped output'
        }
        $stamp = "$($Matches[1]).$($Matches[2])"
        if ([string]::CompareOrdinal($stamp,$previous) -lt 0 -or [string]::CompareOrdinal($stamp,$Matches[3]) -gt 0) {
            throw 'Invalid segment order'
        }
        $previous = $stamp
        "[$($Matches[1])] $($Matches[4])"
    }
    if (!$lines) { throw 'Missing timestamped output' }
    $lines
}
