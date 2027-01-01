#Requires -Version 7.4
# Checks the shared summary check with made-up sentences. No model.
$ErrorActionPreference='Stop'
Add-Type -LiteralPath "$(Split-Path $PSScriptRoot)/src/SummaryCheck/SummaryCheck.cs" -WarningAction SilentlyContinue
$cases=0
function Review([string]$Text,[string]$Summary) { [Lait.Integration.SummaryCheck]::Compare($Text,$Summary) }
function Assert([bool]$Ok,[string]$What) { if (!$Ok) { throw "Failed: $What" }; $script:cases++ }

# Explorer shows this instruction in the code to copy, so the made apps must use the same one.
$root=Split-Path $PSScriptRoot
$instruction=@('examples/local-ai-explorer/Workers/Foundry/Contract.cs','templates/server/Program.cs','src/FoundryAdapter/LocalFoundry.cs' | ForEach-Object {
    [regex]::Match(([IO.File]::ReadAllText("$root/$_") -replace '" \+\s*"',''),'"Shorten this text\..*?\\nText: "').Value } | Select-Object -Unique)
Assert ($instruction.Count -eq 1 -and $instruction[0].Length -gt 200) 'one summary instruction'

# Changed meaning: original, summary.
foreach ($case in @(
    @('The hall opens on Friday unless the lift is broken.','The hall opens on Friday if the lift is broken.'),
    @('The hall opens if the lift is fixed.','The hall opens unless the lift is fixed.'),
    @('The walk goes ahead on Sunday unless it rains.','The walk goes ahead on Sunday.'),
    @('We will not sell the chairs.','We will sell the chairs.'), @('We will not sell the chairs.','Tea was served.'),
    @('If the council pays half, we replace the fence.','Council pays half. Fence replaced.'),
    @('The picnic is on Saturday, weather permitting.','The picnic is on Saturday.'),
    @('Members can park here until noon.','Members can park here.'), @('Only members can park here.','Members can park here.')
)) { Assert ((Review $case[0] $case[1]).Changed.Count -eq 1) "changed: $($case[1])" }

# The same meaning in other words.
foreach ($case in @(
    @('The walk goes ahead on Sunday unless it rains.',"Sunday's walk goes ahead unless it rains."),
    @('The walk goes ahead on Sunday unless it rains.','The Sunday walk goes ahead if it does not rain.'),
    @('Do not water the ferns.','The ferns must not be watered.'), @('The board did not approve the plan.','The board rejected the plan.')
)) {
    $r=Review $case[0] $case[1]
    Assert ($r.Changed.Count -eq 0 -and $r.New.Count -eq 0 -and $r.Others.Count -eq 1) "kept: $($case[1])"
}

# Numbers and dates that are not in the original.
foreach ($case in @(
    @('The gate opens on 14 May.','The gate opens on 15 May.'), @('The gate opens on 14 May.','The gate opens on 14 June.'),
    @('Meet at 3 pm.','Meet at 9 am.'), @('Meet at 3 pm.','Meet at 3 am.'), @('The roof costs $4,000.','The roof costs $40,000.'),
    @('Bring two chairs.','Bring three chairs.'), @('We meet on Monday.','We meet on Tuesday.')
)) { Assert ((Review $case[0] $case[1]).New.Count -eq 1) "new fact: $($case[1])" }
foreach ($case in @(
    @('The gate opens on 14 May at 3 pm.','It opens at 3pm on May 14th.'), @('The roof costs $4,000.','Roof: 4000 dollars.'),
    @('Bring two chairs at 8:30.','2 chairs at 8.30.'), @('Tom called.','Tom may call.'), @('One person came.','A person came, just one.')
)) { Assert ((Review $case[0] $case[1]).New.Count -eq 0) "same fact: $($case[1])" }
Assert ([Lait.Integration.SummaryCheck]::SentencesToCheck('A gift for Life.').Count -eq 0) 'if inside a word'
Assert ((Review '' '').Changed.Count -eq 0) 'empty text'
$lines=[Lait.Integration.SummaryCheck]::Describe("Do not sell. Bring two chairs. Wait until noon.","Sell. Bring five chairs. Wait until noon.")
Assert (($lines -join '|') -match 'changed or missing.*Do not sell.*does not have:\|  Bring five chairs.*yourself:\|  Wait until noon.*swapped names') 'printed lines'
# A known limit, so the docs stay honest.
Assert ((Review 'Ann pays Tom.' 'Tom pays Ann.').Changed.Count -eq 0) 'swapped names are missed'
"PASS: $cases summary checks with made-up sentences."
