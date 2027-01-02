#Requires -Version 7.4
# Checks the shared field check, and the test of your own examples in Explorer, with made-up replies. No model.
$ErrorActionPreference='Stop'
Add-Type -LiteralPath "$(Split-Path $PSScriptRoot)/src/FieldCheck/FieldCheck.cs","$(Split-Path $PSScriptRoot)/examples/local-ai-explorer/FieldTable.cs" -WarningAction SilentlyContinue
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
    @('Send 2 500ml bottles.','2',5), @('Send 2 500ml bottles.','500ml',7), @('Suite 12 400 Oak Ave.','400',-1), @('On 10-12 June.','12',6), @('Order INV-48213.','48213',10), @('Order 2011 has 11 lamps.','11',15), @("  Soon.`n  Call Leo`n",'leo',5), @('Ask Ann Lee, not Lee.','Lee',8)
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
# Examples pasted from a spreadsheet.
function Read-Table([string]$Pasted) { [Desk.FieldTable]::Read($Pasted,8000) }
$table=Read-Table "text`tname`tdate`t`r`n`"Two`r`nlines, `"`"quoted`"`"`"`t Ann  Lee `t-`r`n`r`n`"Hi`" said Leo`t`t12 May`t`r`n"
Assert ($table.Fields -join '|' -ceq 'name|date' -and $table.Rows.Count -eq 2) 'columns and rows'
Assert ($table.Rows[0].Text -ceq "Two`nlines, `"quoted`"" -and $table.Rows[0].Row -eq 2 -and $table.Rows[0].Expected[0] -ceq 'Ann  Lee' -and $table.Rows[0].Expected[1] -ceq '') 'a cell with lines and quotes, and nothing expected'
Assert ($table.Rows[1].Text -ceq '"Hi" said Leo' -and $table.Rows[1].Row -eq 4 -and $null -eq $table.Rows[1].Expected[0] -and $table.Rows[1].Expected[1] -ceq '12 May') 'ordinary quotes, and a blank cell'
Assert ((Read-Table "`tname`nHello`tAnn").Rows[0].Expected[0] -ceq 'Ann') 'first name can be blank'
Assert ((Read-Table "t`ta`n`"Never closed`tx").Rows[0].Text -ceq '"Never closed') 'one quote'
Assert ((Read-Table ("t`ta" + "`nHello`tx"*20)).Rows.Count -eq 20) 'twenty texts'
Assert ((Read-Table "Original customer email`tcustomer`temail`nHello`tAnn`t-").Rows.Count -eq 1) 'a name that is part of another'
Assert ((Read-Table "text`tname`n`"Hello`tAnn`nGoodbye`tBob").Rows[0].Expected[0] -ceq 'Ann') 'a quote that never closes'
$left=Read-Table "text`tname`nHello`t`nBye`tBob"
Assert ((Read-Table "text`tname`n$('x'*9000)`t`nBye`tBob").Skipped -eq 1) 'a long text that is left out'
Assert ($left.Rows.Count -eq 1 -and $left.Skipped -eq 1 -and $left.Rows[0].Row -eq 3) 'nothing to check'
foreach ($bad in @(
    @('',  'at least two columns'), @("t`nHello",'at least two columns'), @("t`ta`t`tb`nHello`tx",'Column 3 has no name'), @("t`ta, b`nHello`tx",'cannot have commas'), @("t`ta`tA`nHello`tx",'different field names'),
    @("t`ta`tb`tc`td`te`tf`nHello`tx",'up to 5 different'), @("t`ta`n",'at least one text'), @(("t`ta" + "`nHello`tx"*21),'up to 20 texts. This has 21'), @("t`ta`nHello`tx`ty",'Row 2 has more columns'),
    @("t`ta`nHello`tx`n`ty",'Row 3 has no text'), @("t`ta`n$('x'*7990)`tx",'row 2 is too long'), @("t`ta`nHello`t ",'at least one value'), @("Ann Lee paid 5 pounds today.`tann lee`t5 pounds`nBob paid 9.`tBob`t9",'first row looks like an example'),
    @("t`ta`n`"Hello`tAnn`nGoodbye`"`tBob",'Row 2 has a cell that starts with a quotation mark'), @("t`ta`tb`nHi`tx`ty`n`"A`tB`"`tAnn",'Row 3 has a cell that starts')
)) { Assert-Refused { Read-Table $bad[0] } $bad[1] }
foreach ($pair in @('14 May','14  may',$true),@('14 May','May 14',$false),@('64.50','64.5',$false),@('',$null,$true),@('','x',$false),@('x',$null,$false),@("caf$([char]0xE9)","cafe$([char]0x301)",$true)) {
    Assert ([Desk.FieldTable]::Same($pair[0],$pair[1]) -eq $pair[2]) "same: $($pair[0]) and $($pair[1])"
}
$table=Read-Table "text`ta`tb`nRed 12.`tred`t-`nBlue 14.`tblue`t`nGreen.`tx`ty"
$tested=@(
    [Desk.TestedText]::new($table.Rows[0],[Lait.Integration.FieldCheck]::Read($table.Fields,$table.Rows[0].Text,'{"a": "Red", "b": 12}'),[NullString]::Value)
    [Desk.TestedText]::new($table.Rows[1],[Lait.Integration.FieldCheck]::Read($table.Fields,$table.Rows[1].Text,'{"a": null, "b": 14}'),[NullString]::Value)
    [Desk.TestedText]::new($table.Rows[2],[Lait.Integration.FieldValue[]]@(),'No form.')
)
Assert ([Desk.TestedText]::Score([Desk.TestedText[]]$tested) -ceq '1 of 5 values matched, 1 text failed') "score: $([Desk.TestedText]::Score([Desk.TestedText[]]$tested))"
Assert ([Desk.TestedText]::Score([Desk.TestedText[]]$tested[2,2]) -ceq '0 of 4 values matched, 2 texts failed') 'failed texts count'
Assert (@($tested[0].Different)[0].Item2.Value -ceq '12' -and @($tested[1].Different).Count -eq 1 -and @($tested[2].Different).Count -eq 0) 'differences'
Assert ([Desk.TestedText]::Details([Desk.TestedText[]]$tested) -ceq "Values found: 1 of 4`nCorrectly left empty: 0 of 1`n1 text got no usable answer, so none of its values matched.") "details: $([Desk.TestedText]::Details([Desk.TestedText[]]$tested))"
$lazy=[Desk.TestedText]::new($table.Rows[0],[Lait.Integration.FieldCheck]::Read($table.Fields,'x','{}'),[NullString]::Value)
Assert ([Desk.TestedText]::Details([Desk.TestedText[]]@($lazy)) -ceq "Values found: 0 of 1`nCorrectly left empty: 1 of 1") 'a model that fills in nothing'
"PASS: $cases field checks with made-up replies."
