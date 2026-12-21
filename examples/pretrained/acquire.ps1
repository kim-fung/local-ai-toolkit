#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory,
      [ValidateSet('Vision','Retrieval','Compact','Compare','All')][string]$Task='Vision',
      [ValidateRange(1,250000000)][int]$MaxBytes=250000000,
      [switch]$Download)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/assets.ps1"
$root=Resolve-AssetRoot $Directory
if ((Test-Path -LiteralPath $root) -and (Get-ChildItem -LiteralPath $root -Filter '.partial-*' -Force)) {
    throw 'Interrupted download found. Review the incomplete files and remaining allowance before retrying.'
}
$missing=@(foreach($item in Select-Assets $Task) {
    $dest=Join-Path $root $item.name
    if (Test-Path -LiteralPath $dest) {Assert-Asset $item $dest; continue}
    $item
})
$total=[long]($missing | Measure-Object bytes -Sum).Sum
"Missing payload: $total bytes across $($missing.Count) files."
foreach ($item in $missing) {"$($item.name) $($item.bytes) bytes | $($item.source) | $($item.terms)"}
if ($total -gt $MaxBytes) {throw 'Missing assets exceed the supplied per-run budget'}
if (!$missing.Count) { 'Verified existing assets. No download.'; return }
if (!$Download) { 'Preview only. Review sources, rights, storage and connectivity before -Download.'; return }
[IO.Directory]::CreateDirectory($root) | Out-Null
$handler=[Net.Http.HttpClientHandler]::new()
$handler.AllowAutoRedirect=$false
$handler.UseCookies=$false
$client=[Net.Http.HttpClient]::new($handler)
try {
    foreach($item in $missing){
        $url=[uri]$item.source
        $temp=Join-Path $root ('.partial-'+[guid]::NewGuid())
        $clock=[Threading.CancellationTokenSource]::new([timespan]::FromMinutes(3))
        $response=$stream=$file=$null
        $stage='connect'
        try {
            for($hop=0;$hop -le 4;$hop++) {
                $response=$client.GetAsync($url,[Net.Http.HttpCompletionOption]::ResponseHeadersRead,$clock.Token).GetAwaiter().GetResult()
                $stage="HTTP $([int]$response.StatusCode)"
                if ([int]$response.StatusCode -eq 200) {break}
                if ([int]$response.StatusCode -notin 301,302,303,307,308 -or $hop -eq 4 -or !$response.Headers.Location) {throw 'Request failed'}
                $url=[uri]::new($url,$response.Headers.Location)
                if ($url.Scheme -ne 'https' -or !$url.IsDefaultPort -or $url.UserInfo -or $url.Host -notmatch '\A(?:huggingface\.co|(?:[a-z0-9-]+\.)+hf\.co|cas-bridge\.xethub\.hf\.co)\z') {throw 'Redirect rejected'}
                $response.Dispose()
            }
            $stage='length'
            if ($null -ne $response.Content.Headers.ContentLength -and $response.Content.Headers.ContentLength -ne $item.bytes) {throw 'Length mismatch'}
            $stage='stream'
            $file=[IO.File]::Open($temp,'CreateNew','Write','None')
            $stream=$response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
            Copy-ExactPayload $stream $file $item.bytes $clock.Token
            $file.Dispose()
            $stage='digest'
            Assert-Asset $item $temp
            $stage='publish'
            [IO.File]::Move($temp,(Join-Path $root $item.name))
            "Verified $($item.name): $($item.bytes) bytes"
        } catch {
            # Redirect URLs can contain signed query strings. Never print request objects.
            throw "Acquisition stopped for $($item.name) during $stage. Count the attempted file against the budget. No automatic retry."
        } finally {
            if($file){$file.Dispose()}
            if($stream){$stream.Dispose()}
            if($response){$response.Dispose()}
            $clock.Dispose()
            if($file -and [IO.File]::Exists($temp)){[IO.File]::Delete($temp)}
        }
    }
} finally {$client.Dispose()}
