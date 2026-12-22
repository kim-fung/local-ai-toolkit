#requires -Version 7.4
[CmdletBinding()]
param([switch]$RunLocal)
$ErrorActionPreference = 'Stop'

function Assert-Pin($Path, $Bytes, $Hash) {
    if ((Get-Item -LiteralPath $Path).Length -ne $Bytes -or
        (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Hash) {
        throw 'Pin mismatch'
    }
}

function Get-Grade($Item, $Directory, $Model) {
    # Qwen3 non-thinking assistant prefix. No system prompt or answer key.
    $prompt = "<|im_start|>user`n$($Item.Request)<|im_end|>`n<|im_start|>assistant`n<think>`n`n</think>`n`n"
    $process = [Diagnostics.Process]::new()
    $info = $process.StartInfo
    $info.FileName = Join-Path $Directory 'llama-completion.exe'
    $info.WorkingDirectory = $Directory
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $info.RedirectStandardError = $info.RedirectStandardInput = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.Environment.Clear()
    $info.Environment['SystemRoot'] = $env:SystemRoot
    foreach ($name in 'USERPROFILE','APPDATA','LOCALAPPDATA','TEMP','TMP') {
        $info.Environment[$name] = $Directory
    }
    foreach ($arg in @('--offline','-m',$Model,'-t','4','-ngl','0','-c','512','-n','64',
            '--temp','0','--no-conversation','--no-display-prompt','--no-warmup','--color','off','-p',$prompt)) {
        $info.ArgumentList.Add($arg)
    }
    try {
        if (!$process.Start()) { throw 'Start failed' }
        try {
            $process.StandardInput.Close()
            $output = $process.StandardOutput.ReadToEndAsync()
            $diagnostics = $process.StandardError.ReadToEndAsync()
            if (!$process.WaitForExit(90000)) { throw 'Timeout' }
            if ($process.ExitCode -ne 0) { throw 'Runtime error' }
            $log = $diagnostics.GetAwaiter().GetResult()
            if ($log -notmatch 'prompt eval time[^/]+/\s*(\d+) tokens' -or [int]$Matches[1] -gt 192) {
                throw 'Unexpected input size'
            }
            $text = $output.GetAwaiter().GetResult()
            # b9000 prints this suffix only on end-of-generation, not at the token cap.
            if ($text -cnotmatch ' \[end of text\](?:\r?\n)+\z') { return 'incomplete' }
            return $Item.Grade($text.Substring(0, $text.Length - $Matches[0].Length))
        } finally {
            if (!$process.HasExited) { $process.Kill($true); $process.WaitForExit() }
        }
    } finally { $process.Dispose() }
}

$stage = 'approval'
try {
    if (!$RunLocal -or !$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
        throw 'Not approved or unsupported'
    }
    $cache = Join-Path $PSScriptRoot '.local'
    $model = Join-Path $cache 'Qwen3-4B-Q4_K_M.gguf'
    $zip = Join-Path $cache 'runtime.zip'
    $stage = 'runtime pin'
    Assert-Pin $zip 15918662 '8294e287933d3212aa93a32e1ceb800722bede14d9692d405679d4ba77cf05db'
    $stage = 'model pin'
    Assert-Pin $model 2497280256 '7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5'
    $stage = 'corpus'
    $source = [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot '../generation-quality/Corpus.cs'))
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($source)) -ne
        '48D257015319DAD44616BE1B10C7AB17E03E480B34B18E636FB7C77AF0BA6012') { throw 'Corpus changed' }
    Add-Type -TypeDefinition ([Text.Encoding]::UTF8.GetString($source))
    $stage = 'extraction'
    $dir = Join-Path $cache ([guid]::NewGuid().ToString('N'))
    try {
        Expand-Archive -LiteralPath $zip -DestinationPath $dir
        $grades = [ordered]@{}
        foreach ($item in [Corpus]::Cases) {
            $stage = $item.Id
            $grades[$item.Id] = Get-Grade $item $dir $model
        }
    } finally {
        $stageBeforeCleanup = $stage
        $stage = 'cleanup'
        if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
        $stage = $stageBeforeCleanup
    }
    $passed = @($grades.Values | Where-Object { $_ -eq 'pass' }).Count
    $status = if ($passed -eq 8) { 'pass' } else { 'quality_failure' }
    @{ status=$status; passed=$passed; cases=$grades } | ConvertTo-Json -Compress
    exit [int]($passed -ne 8)
} catch {
    @{ status='blocked'; stage=$stage } | ConvertTo-Json -Compress
    exit 2
}
