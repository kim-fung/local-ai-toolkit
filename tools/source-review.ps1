function Get-ReviewDate([string]$Text, [string]$Name, [datetime]$Today) {
    $raw = [regex]::Match($Text, '(?i)\b(?:checked|reviewed|source check:|documentation snapshot:) (?:\*\*)?(20\d\d-\d\d-\d\d)\b').Groups[1].Value
    if (!$raw) { throw "Missing labeled review date in $Name" }
    $date = [datetime]::MinValue
    if (![datetime]::TryParseExact($raw,'yyyy-MM-dd',[cultureinfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$date)) {
        throw "Invalid review date in $Name"
    }
    if ($date -gt $Today.Date) { throw "Future review date in $Name" }
    $date
}
