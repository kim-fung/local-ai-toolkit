#Requires -Version 7.4
# Checks the shared field check with made-up replies. No model.
$ErrorActionPreference='Stop'
Add-Type -LiteralPath "$(Split-Path $PSScriptRoot)/src/FieldCheck/FieldCheck.cs" -WarningAction SilentlyContinue
$cases=0
$text="Garden club, Tuesday. The plant sale is on 14 May at the town hall. It came to 64.50 euros in 2011.`nCall Leo on 555 0142."
function Assert([bool]$Ok,[string]$What) { if (!$Ok) { throw "Failed: $What" }; $script:cases++ }
function Read-Form([string[]]$Names,[string]$Reply) { [Lait.Integration.FieldCheck]::Read($Names,$text,$Reply) }
function Assert-Refused([scriptblock]$Action,[string]$Pattern) {
    try { $null=& $Action } catch { $e=$_.Exception.InnerException ?? $_.Exception; Assert ($e.Message -match $Pattern) "$Pattern, got $($e.Message)"; return }
    throw "Accepted: $Pattern"
}

# Each value: as the model wrote it, and the sentence it is in. Empty means it is not in the text.
foreach ($case in @(
    @('"14 May"','The plant sale is on 14 May at the town hall.'), @('"Tuesday"','Garden club, Tuesday.'), @('"Town  Hall"','The plant sale is on 14 May at the town hall.'),
    @('64.50','It came to 64.50 euros in 2011.'), @('"555 0142"','Call Leo on 555 0142.'),
    @('64',''), @('50',''), @('11',''), @('"15 May"',''), @('"hal"',''), @('"Priya"','')
)) {
    $one=@(Read-Form @('a') "{`"a`": $($case[0])}")[0]
    Assert ($one.Value -and "$($one.Source)" -ceq $case[1]) "source of $($case[0]): $($one.Source)"
}
# Part of a number is another number. The position is where the value is in its sentence.
foreach ($case in @(
    @('Balance: -42.50 today.','42.50',-1), @('Balance: -42.50 today.','-42.50',9), @("Paid $([char]0x2212)$([char]0x20AC)7.10.",'7.10',-1), @("Paid -$([char]0x20AC) 7.10.",'7.10',-1),
    @("Balance: $([char]0x2212) 42.50.",'42.50',-1), @('Total - 42.50.','42.50',8), @("Total - $([char]0x20AC)42.50.",'42.50',9), @("Soon:`n- 12 May",'12 May',2),
    @("Paid $([char]0x20AC)64.50.",'64.50',6), @('We ate 1 200 eggs.','200',-1), @('We ate 1 200 eggs.','1',-1), @('We ate 1 200 eggs.','1 200',7),
    @("We ate 1'200 eggs.",'200',-1), @('Order 48213 200 pens.','200',12), @('Take .5 mg.','5',-1), @('Take .5 mg.','.5',5), @("Balance: $([char]0x2212).50.",'.50',-1), @('Balance: -.50.','.50',-1), @('Open 10:30 to 12.','30',-1), @('Open 10:30 to 12.','10:30',5),
    @('On 10-12 June.','12',6), @('Order INV-48213.','48213',10), @('Order 2011 has 11 lamps.','11',15), @("  Soon.`n  Call Leo`n",'leo',5), @('Ask Ann Lee, not Lee.','Lee',8)
)) {
    $one=[Lait.Integration.FieldCheck]::Read([string[]]@('a'),$case[0],(@{a=$case[1]} | ConvertTo-Json))[0]
    Assert ($(if ($case[2] -lt 0) { $null -eq $one.Source } else { $one.Start -eq $case[2] -and $one.Source.Substring($one.Start,$one.Length) -eq $case[1] })) "$($case[1]) in $($case[0]): $($one.Source) at $($one.Start)"
}
foreach ($empty in '{"a": null}','{"a": "  "}','{}') { $one=@(Read-Form @('a') $empty)[0]; Assert ($null -eq $one.Value -and $null -eq $one.Source) "empty: $empty" }
$form=@(Read-Form @('Order number','Place') "``````json`n{`"place`": `"town hall`", `"order_number`": null}`n``````")
Assert ($form[0].Name -ceq 'Order number' -and $null -eq $form[0].Value -and $form[1].Value -ceq 'town hall') 'names in the order asked, and a fenced reply'

Assert-Refused { Read-Form @('a') '{"a": {"b": 1}}' } 'one plain value for a'
Assert-Refused { Read-Form @('a') '{"a": true}' } 'one plain value for a'
Assert-Refused { Read-Form @('a') '{"a": "x", "A": "y"}' } 'a twice'
Assert-Refused { Read-Form @('a') '{"a": "x", "b": "y"}' } 'did not ask for: b'
foreach ($reply in 'I cannot do that.','Sure! {"a": 1}','{"a":','["a"]') { Assert-Refused { Read-Form @('a') $reply } 'did not reply with a form' }
Assert-Refused { Read-Form @('a') '{"a": 1,}' } 'not valid JSON'
Assert-Refused { Read-Form @('a') '{"a": "\ud800"}' } 'not valid JSON'

foreach ($names in @('a','A'),@('a','b','c','d','e','f'),@('!'),@('x'*41),@("a`nb")) {
    Assert (![Lait.Integration.FieldCheck]::Accepts([string[]]$names)) "names: $names"
    Assert-Refused { [Lait.Integration.FieldCheck]::Ask([string[]]$names,'x') } 'different field names'
}
# Two Hindi words that differ only in a vowel sign, and one letter written in two ways.
Assert ([Lait.Integration.FieldCheck]::Accepts([string[]]@("$([char]0x926)$([char]0x93F)$([char]0x928)","$([char]0x926)$([char]0x940)$([char]0x928)"))) 'vowel signs'
Assert (![Lait.Integration.FieldCheck]::Accepts([string[]]@("caf$([char]0xE9)","cafe$([char]0x301)"))) 'one letter, two spellings'
$message=[Lait.Integration.FieldCheck]::Ask([string[]]@('order "x"',"Stra$([char]0xDF)e"),' Hello ')
Assert ($message.StartsWith("Text: Hello`n`nFill in this form") -and $message.EndsWith("`n{`"order \`"x\`"`": null, `"Stra$([char]0xDF)e`": null}")) "message: $message"
"PASS: $cases field checks with made-up replies."
