<#
  Enterprise Architecture (Azure DevOps Server) - add, update, delete, list and report work items.

  powershell -ExecutionPolicy Bypass -File ado.ps1 <command> [options] [-Apply]

  Commands: whoami | list | report | add | update | delete
  Changing commands (add, update, delete) only PREVIEW unless -Apply is given. The preview is a server-side
  validation (validateOnly), so it catches missing fields and wrong values without saving anything.
  Signs in with the Windows account running the script. Every applied change is appended to
  Documents\AzureDevOps-EA-changes.csv.
#>
param(
  [Parameter(Position = 0, Mandatory = $true)][ValidateSet('whoami', 'list', 'report', 'add', 'update', 'delete', 'bulk', 'undo', 'compliance', 'check')][string]$Command,
  [int[]]$Id,
  [string]$Type,
  [string]$Title,
  [int]$Parent,
  [string]$State,
  [string]$AssignedTo,
  [string]$Description,
  [string]$Start,
  [string]$Due,
  [double]$Hours = -1,
  [double]$Estimate = -1,
  [string]$Activity,
  [string]$Sprint,
  [int]$Weight = -1,
  [int]$Priority = -1,
  [string]$Tag,
  [string]$Person,
  [string]$From,
  [string]$To,
  [string]$Out,
  [string]$File,          # bulk: CSV with an Action column
  [string]$Month,         # compliance: yyyy-MM (default: this month)
  [string]$Since,         # undo: undo your changes made since this time (yyyy-MM-ddTHH:mm)
  [switch]$Markdown,      # compliance: also print a Markdown table (for the dashboard)
  [switch]$WithToday,     # compliance: count today too (e.g. at the end of Thursday, when the week closes)
  [switch]$AllowCustom,   # add Feature: allow a title that is not one of the 8 phases (needs a senior)
  [double]$Log = -1,      # update Task: hours worked (added to Completed Work, logged with -LogDate)
  [string]$LogDate,       # the day the logged hours were worked (default today)
  [double]$Remaining = -1,
  [string]$Comment,       # added to the item's Discussion
  [string]$Link,          # URL added as a hyperlink (deliverable, document, Teams post...)
  [string]$LinkName,
  [string]$Set,           # optional fields: "ProductLink=https://..; RequestedBy=Name; Acceptance=..; Wiki=..; Quality=8; Blocked=Yes; Effort=5"
  [switch]$Apply,
  [string]$Server = 'http://your-ado-server/DefaultCollection',
  [string]$Project = 'Enterprise Architecture',
  [string]$TeamName = 'Enterprise Architecture'
)
$ErrorActionPreference = 'Stop'
trap { Write-Host ('ERROR: ' + $_.Exception.Message) -ForegroundColor Red; exit 1 }
$ProjUrl = "$Server/" + [uri]::EscapeDataString($Project)
$TeamUrl = "$ProjUrl/" + [uri]::EscapeDataString($TeamName)
$ChangeLog = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'AzureDevOps-EA-changes.csv'

# ---------------- helpers ----------------
function Invoke-Ado([string]$Method, [string]$Url, $Body, [string]$ContentType = 'application/json') {
  $req = @{ Uri = $Url; Method = $Method; UseDefaultCredentials = $true; TimeoutSec = 120 }
  if ($null -ne $Body) {
    $json = if ($Body -is [string]) { $Body } else { ConvertTo-Json -InputObject $Body -Depth 8 -Compress }
    $req.Body = [Text.Encoding]::UTF8.GetBytes($json); $req.ContentType = $ContentType
  }
  for ($attempt = 1; $attempt -le 3; $attempt++) {
    try { return Invoke-RestMethod @req }
    catch {
      $detail = $_.ErrorDetails.Message
      if (-not $detail -and $attempt -lt 3 -and $_.Exception.Message -match 'Unable to connect|timed out') { Start-Sleep 5; continue }
      $msg = $_.Exception.Message
      if ($detail) {
        try {
          $j = $detail | ConvertFrom-Json
          $msg = $j.message
          $rules = $j.customProperties.RuleValidationErrors | ForEach-Object { $_.fieldReferenceName + ' (' + $_.errorMessage + ')' }
          if ($rules) { $msg += "`n   " + ($rules -join "`n   ") }
        } catch { $msg = $detail }
      }
      throw "$Method $Url`n   $msg"
    }
  }
}
function Write-Change($action, $wid, $type, $title, $fields, $old = $null) {
  [pscustomobject]@{ Time = (Get-Date).ToString('s'); User = $script:Me; Action = $action; Id = $wid; Type = $type; Title = $title; Fields = $fields
    Url = "$ProjUrl/_workitems/edit/$wid" } | Export-Csv -Path $ChangeLog -Append -NoTypeInformation -Encoding UTF8
  # undo journal: one JSON line per change with the old field values
  $j = [ordered]@{ time = (Get-Date).ToString('s'); user = $script:Me; action = $action; id = $wid; old = $old }
  Add-Content -Path $UndoLog -Value ($j | ConvertTo-Json -Depth 5 -Compress) -Encoding UTF8
}
$UndoLog = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'AzureDevOps-EA-undo.jsonl'

# ---------------- team rules (references/team.json) ----------------
$script:TeamCfg = Get-Content (Join-Path $PSScriptRoot '..\references\team.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$script:Phases = @($script:TeamCfg.phases)
function Get-PersonInfo([string]$who) {   # account or display name -> roster entry (or $null)
  if (-not $who) { return $null }
  $w = ($who -replace '\s*<.*>$', '').Trim()
  $script:TeamCfg.people | Where-Object { $_.account -eq $w -or $_.name -eq $w -or $who -like "*<$($_.account)>*" } | Select-Object -First 1
}
function Get-SeniorFor($info) { if ($info -and $info.group) { $script:TeamCfg.groups.($info.group).senior } }
function Test-ParentOwner($info) { $info -and $info.level -in 'Junior', 'Mid' }
# juniors and mid-levels own Tasks only; Epic / Feature / Backlog item go to their group senior
function Resolve-OwnerForType([string]$wit, [string]$acct) {
  if ($wit -eq 'Task' -or -not $acct) { return $acct }
  $info = Get-PersonInfo $acct
  if (Test-ParentOwner $info) {
    $sen = Get-SeniorFor $info
    Write-Host "Rule: $($info.name) is $($info.level); a $wit is owned by the group senior -> $sen" -ForegroundColor Yellow
    return $sen
  }
  $acct
}
# what the signed-in person may change: Manager/Senior anything; Junior/Mid only Tasks assigned to them
function Assert-MayChange($f) {
  $me = Get-PersonInfo $script:MeUnique; if (-not $me) { $me = Get-PersonInfo $script:Me }
  if (-not $me -or $me.level -in 'Manager', 'Senior') { return $true }
  $wit = $f.'System.WorkItemType'; $owner = Get-PersonInfo (Owner $f)
  if ($wit -eq 'Task' -and $owner -and $owner.account -eq $me.account) { return $true }
  Write-Host ("Not allowed for a $($me.level): #$($f.'System.Id') is a $wit" + $(if ($wit -eq 'Task') { " owned by $(Owner $f)" } else { '' }) + ". Ask your senior ($(Get-SeniorFor $me)).") -ForegroundColor Red
  return $false
}
# optional fields: friendly name -> field per type (fill them when known; the script lists the empty ones after a change)
$script:OptionalFields = @{
  'Epic'                 = [ordered]@{ Start = 'Microsoft.VSTS.Scheduling.StartDate'; Target = 'Microsoft.VSTS.Scheduling.TargetDate'; Acceptance = 'Microsoft.VSTS.Common.AcceptanceCriteria'; BusinessValue = 'Microsoft.VSTS.Common.BusinessValue'; Effort = 'Microsoft.VSTS.Scheduling.Effort'; Description = 'System.Description' }
  'Feature'              = [ordered]@{ Start = 'Microsoft.VSTS.Scheduling.StartDate'; Target = 'Microsoft.VSTS.Scheduling.TargetDate'; ProductLink = 'Custom.Product_Link'; TeamsPost = 'Custom.00000000-0000-0000-0000-000000000000'; Acceptance = 'Microsoft.VSTS.Common.AcceptanceCriteria'; Description = 'System.Description' }
  'Product Backlog Item' = [ordered]@{ Description = 'System.Description'; Acceptance = 'Microsoft.VSTS.Common.AcceptanceCriteria'; ProductLink = 'Custom.ProductLink'; TeamsPost = 'Custom.TeamsPostLink'; RequestedBy = 'Custom.RequestedBy'; Effort = 'Microsoft.VSTS.Scheduling.Effort'; BusinessValue = 'Microsoft.VSTS.Common.BusinessValue' }
  'Task'                 = [ordered]@{ Estimate = 'Microsoft.VSTS.Scheduling.OriginalEstimate'; Remaining = 'Microsoft.VSTS.Scheduling.RemainingWork'; Description = 'System.Description'; Wiki = 'Custom.DocumentationWikiLink'; Quality = 'Custom.QualityOfWork'; Blocked = 'Microsoft.VSTS.CMMI.Blocked' }
}
function Get-SetOps([string]$wit, [string]$spec) {
  $ops = @(); $txt = @()
  if (-not $spec) { return @{ ops = $ops; txt = $txt } }
  foreach ($pair in ($spec -split ';')) {
    if ($pair -notmatch '^\s*([^=]+?)\s*=\s*(.*?)\s*$') { continue }
    $k = $Matches[1]; $v = $Matches[2]; $map = $script:OptionalFields[$wit]
    $field = $map.Keys | Where-Object { $_ -eq $k } | ForEach-Object { $map[$_] } | Select-Object -First 1
    if (-not $field) { throw "'$k' is not an optional field of a $wit. Use: $($map.Keys -join ', ')" }
    if ($field -eq 'Custom.RequestedBy') { $v = Resolve-Person $v }
    if ($field -like '*Date') { $v = if ($v) { Iso $v } else { '' } }   # "Target=" clears the date (the server rejects null)
    $ops += Op $field $v; $txt += "$k -> $v"
  }
  @{ ops = $ops; txt = $txt }
}
function Show-OptionalHints([string]$wit, $fields, $setOps) {
  $map = $script:OptionalFields[$wit]; if (-not $map) { return }
  $setPaths = @($setOps | Where-Object { $_ -and $_.path } | ForEach-Object { ([string]$_.path).Replace('/fields/', '') })
  $empty = @($map.Keys | Where-Object { $f = $map[$_]; $f -notin $setPaths -and (-not $fields -or -not $fields.$f) })
  if ($empty) { Write-Host ("You can also fill (optional): " + ($empty -join ', ') + "  -> -Set `"Name=value; ...`", plus -Comment and -Link for notes and links.") -ForegroundColor DarkCyan }
  if ($wit -eq 'Task' -and 'Estimate' -in $empty) { Write-Host 'Tip: Original Estimate = the total hours the task should take; log daily progress with -Log <hours>.' -ForegroundColor DarkCyan }
}
function Merge-History($ops) {   # Azure accepts one System.History write per save: join hours-log note and comment
  $h = @($ops | Where-Object { $_.path -eq '/fields/System.History' })
  if ($h.Count -le 1) { return , $ops }
  $rest = @($ops | Where-Object { $_.path -ne '/fields/System.History' })
  , ($rest + @(Op 'System.History' (($h | ForEach-Object { $_.value }) -join '<br>')))
}
function Get-ExtraOps($wit) {   # comment + hyperlink
  $ops = @(); $txt = @()
  if ($Comment) { $ops += Op 'System.History' ([Net.WebUtility]::HtmlEncode($Comment)); $txt += 'Comment added' }
  if ($Link) { $ops += @{ op = 'add'; path = '/relations/-'; value = @{ rel = 'Hyperlink'; url = $Link; attributes = @{ comment = $(if ($LinkName) { $LinkName } else { 'Link' }) } } }; $txt += "Link -> $Link" }
  @{ ops = $ops; txt = $txt }
}

# ---- evidence and quality of work (rules from 7 Dec 2026; earlier tasks are not judged)
$script:RuleStart = '2026-12-07'
function Test-Evidence($item, $setOps) {   # a Done task needs an evidence link: -Link, Wiki (documentation link) or a hyperlink already on the task
  if ($Link) { return $true }
  if (@($setOps | Where-Object { $_ -and $_.path -eq '/fields/Custom.DocumentationWikiLink' -and $_.value }).Count) { return $true }
  if ($item) { if ($item.fields.'Custom.DocumentationWikiLink') { return $true }; if (@($item.relations | Where-Object { $_.rel -eq 'Hyperlink' }).Count) { return $true } }
  $false
}
$script:EvidenceMsg = 'A task needs evidence before it is Done: add a link to the deliverable (document, wiki, Teams post, screenshot, file) with -Link "https://..." -LinkName "..." or -Set "Wiki=https://...".'
function Show-QualityAlert([switch]$Quiet) {   # seniors / manager: closed tasks in their group with no Quality of Work score
  $me = Get-PersonInfo $script:MeUnique; if (-not $me) { $me = Get-PersonInfo $script:Me }
  if (-not $me -or $me.level -notin 'Senior', 'Manager') { return }
  $q = @{ query = "Select [System.Id] From WorkItems Where [System.TeamProject] = '$Project' And [System.WorkItemType] = 'Task' And [System.State] = 'Done' And [Microsoft.VSTS.Common.ClosedDate] >= '$($script:RuleStart)'" }
  $ids = @((Invoke-Ado POST "$ProjUrl/_apis/wit/wiql?api-version=5.0" $q).workItems.id); if (-not $ids.Count) { return }
  $miss = @(Get-Items $ids | Where-Object { $f = $_.fields; $who = Get-PersonInfo $f.'System.AssignedTo'.uniqueName
      ($null -eq $f.'Custom.QualityOfWork' -or "$($f.'Custom.QualityOfWork')" -eq '') -and "$($f.'Microsoft.VSTS.Common.Activity')" -notlike 'Leave*' -and
      ($me.level -eq 'Manager' -or ($who -and $who.group -eq $me.group)) })
  if (-not $miss.Count) { if (-not $Quiet) { Write-Host 'Quality of Work: every closed task in your group has a score.' -ForegroundColor Green }; return }
  Write-Host "ALERT - Quality of Work missing on $($miss.Count) closed task(s) $(if ($me.level -eq 'Manager') { 'in the team' } else { "in group $($me.group)" }) (since $($script:RuleStart)). Rate each 0-10:" -ForegroundColor Yellow
  foreach ($x in ($miss | Select-Object -First 15)) { Write-Host ("   #{0}  {1}  ({2})   -> update -Id {0} -Set `"Quality=8`"" -f $x.id, $x.fields.'System.Title', $x.fields.'System.AssignedTo'.displayName) -ForegroundColor Yellow }
  if ($miss.Count -gt 15) { Write-Host "   ... and $($miss.Count - 15) more (ado.ps1 check lists them all)." -ForegroundColor Yellow }
}

# title style hints (not blocking)
$script:ImperativeStart = '^(Add|Create|Update|Build|Fix|Review|Design|Analy[sz]e|Export|Hide|Remove|Migrate|Prepare|Validate|Test|Connect|Move|Upload|Publish|Check|Clean|Rename|Delete|Define|Configure|Enable|Integrate|Implement|Deploy|Enter|Restore|Replace|Generate|Automate|Enhance|Improve|Set)\b'
function Get-TitleHints([string]$wit, [string]$title, [string]$parentTitle) {
  $h = @()
  if ($wit -eq 'Product Backlog Item' -and $title -match $script:ImperativeStart) { $h += "Backlog item = milestone: phrase it as a deliverable or result (e.g. 'MCP server added'), not an instruction." }
  if ($wit -eq 'Task' -and $parentTitle -and $title.Trim() -eq $parentTitle.Trim()) { $h += 'Task = action: give the task its own action title, different from its backlog item (e.g. start with a verb).' }
  if ($title -match '&(amp|quot|lt|gt);') { $h += 'Title contains HTML codes (&amp; &quot;): type the plain characters.' }
  $h
}
function Get-TypeName([string]$t) {
  switch -Regex ($t) {
    '^(task|t)$' { 'Task' }
    '^(pbi|backlog.*|product backlog item|story|user story)$' { 'Product Backlog Item' }
    '^(feature|f)$' { 'Feature' }
    '^(epic|e)$' { 'Epic' }
    default { throw "Unknown type '$t'. Use Epic, Feature, PBI or Task." }
  }
}
$script:Members = $null
function Get-Members {
  if (-not $script:Members) { $script:Members = (Invoke-Ado GET "$Server/_apis/projects/$([uri]::EscapeDataString($Project))/teams/$([uri]::EscapeDataString($TeamName))/members?api-version=5.0").value.identity }
  $script:Members
}
function Resolve-Person([string]$who) {
  if (-not $who) { return $null }
  if ($who -match '^(none|nobody|unassigned)$') { return '' }
  if ($who -eq 'me') { return $script:MeUnique }
  if ($who -match '\\|@') { return $who }
  $hits = @(Get-Members | Where-Object { $_.displayName -like "*$who*" -or $_.uniqueName -like "*$who*" })
  if ($hits.Count -eq 0) {   # all words, any order ("Mohamed [name]" -> "Team Member 10")
    $words = @($who -split '\s+' | Where-Object { $_ })
    $hits = @(Get-Members | Where-Object { $m = $_; @($words | Where-Object { $m.displayName -notmatch "\b$([regex]::Escape($_))\b" -and $m.uniqueName -notlike "*$_*" }).Count -eq 0 })
  }
  if ($hits.Count -eq 1) { return $hits[0].uniqueName }
  if ($hits.Count -eq 0) { throw "No team member matches '$who'. Team: " + ((Get-Members | ForEach-Object displayName) -join ', ') }
  throw "'$who' matches several people: " + (($hits | ForEach-Object { $_.displayName + ' <' + $_.uniqueName + '>' }) -join '; ') + '. Be more specific.'
}
function Resolve-Activity([string]$a) {
  if (-not $a) { return $null }
  $all = 'Analysis', 'Data Preparation', 'Deployment', 'Design', 'Development & Documentation', 'Implementation', 'Leave Permession', 'Meeting', 'Requirements', 'Support', 'Testing', 'Validation'
  $exact = $all | Where-Object { $_ -eq $a }; if ($exact) { return $exact }
  $short = @{ 'dev' = 'Development & Documentation'; 'development' = 'Development & Documentation'; 'docs' = 'Development & Documentation'; 'documentation' = 'Development & Documentation'
              'data' = 'Data Preparation'; 'test' = 'Testing'; 'qa' = 'Testing'; 'leave' = 'Leave Permession'; 'permission' = 'Leave Permession'; 'deploy' = 'Deployment'; 'req' = 'Requirements' }
  if ($short.ContainsKey($a.ToLower())) { return $short[$a.ToLower()] }
  $part = @($all | Where-Object { $_ -like "*$a*" }); if ($part.Count -eq 1) { return $part[0] }
  throw "Activity '$a' is not allowed. Use one of: " + ($all -join ', ')
}
$script:Sprints = $null
function Get-Sprints {
  if (-not $script:Sprints) { $script:Sprints = (Invoke-Ado GET "$TeamUrl/_apis/work/teamsettings/iterations?api-version=5.0").value }
  $script:Sprints
}
function Resolve-SprintPath([string]$name, [string]$dueDate) {
  if ($name -eq 'none') { return $null }
  if ($name -and $name -ne 'auto') {
    if ($name -eq 'current') { $s = Get-Sprints | Where-Object { $_.attributes.timeFrame -eq 'current' } | Select-Object -First 1 }
    else { $s = Get-Sprints | Where-Object { $_.name -eq $name } | Select-Object -First 1 }
    if (-not $s) { throw "Sprint '$name' not found. Sprints: " + ((Get-Sprints | ForEach-Object name) -join ', ') }
    return $s.path
  }
  if (-not $dueDate) { return $null }
  $d = ([datetime]$dueDate).Date
  foreach ($back in 0, 1, 2) {       # Friday / Saturday belong to that week's sprint (Sunday-Thursday)
    $day = $d.AddDays(-$back)
    $s = Get-Sprints | Where-Object { $_.attributes.startDate -and ([datetime]$_.attributes.startDate).Date -le $day -and ([datetime]$_.attributes.finishDate).Date -ge $day } | Select-Object -First 1
    if ($s) { return $s.path }
  }
  return $null
}
function Format-Description([string]$text) {
  if (-not $text) { return $null }
  $out = @(); $inList = $false
  foreach ($line in ($text -split "`r?`n|\\n")) {
    $l = $line.Trim(); if (-not $l) { continue }
    if ($l -match '^[•\-\*]\s*(.*)$') { if (-not $inList) { $out += '<ul>'; $inList = $true }; $out += '<li>' + [Net.WebUtility]::HtmlEncode($Matches[1]) + '</li>'; continue }
    if ($inList) { $out += '</ul>'; $inList = $false }
    if ($l -match '^(Objective|Delivered|Result):\s*(.*)$') { $out += '<div><b>' + $Matches[1] + ':</b> ' + [Net.WebUtility]::HtmlEncode($Matches[2]) + '</div>' }
    else { $out += '<div>' + [Net.WebUtility]::HtmlEncode($l) + '</div>' }
  }
  if ($inList) { $out += '</ul>' }
  $out -join ''
}
function Iso([string]$d) { if ($d) { ([datetime]$d).ToString('yyyy-MM-dd') + 'T00:00:00Z' } }
function Op($field, $value) { @{ op = 'add'; path = "/fields/$field"; value = $value } }
function Get-Items([int[]]$ids) {
  $all = @()
  for ($i = 0; $i -lt $ids.Count; $i += 200) {
    $chunk = ($ids[$i..([Math]::Min($i + 199, $ids.Count - 1))]) -join ','
    $all += (Invoke-Ado GET "$Server/_apis/wit/workitems?ids=$chunk&`$expand=relations&api-version=5.0").value
  }
  $all
}
function DueOf($f) {
  $v = $f.'Microsoft.VSTS.Scheduling.DueDate'; if (-not $v) { $v = $f.'Custom.PlannedEndDate' }; if (-not $v) { $v = $f.'Microsoft.VSTS.Scheduling.TargetDate' }
  if ($v) { ([datetime]$v).ToString('yyyy-MM-dd') }
}
function Owner($f) { if ($f.'System.AssignedTo') { if ($f.'System.AssignedTo'.displayName) { $f.'System.AssignedTo'.displayName } else { [string]$f.'System.AssignedTo' } } else { '(unassigned)' } }
function ShortSprint($f) { $p = $f.'System.IterationPath'; if ($p -and $p -ne $Project) { $p.Split('\')[-1] } else { '-' } }

# ---------------- who am I ----------------
$cd = Invoke-Ado GET "$Server/_apis/connectionData"
$script:Me = $cd.authenticatedUser.providerDisplayName
$script:MeUnique = $cd.authenticatedUser.properties.Account.'$value'
if (-not $script:MeUnique) { $script:MeUnique = $script:Me }
if ($script:MeUnique -notmatch '\\') {   # connectionData gives the account without the domain
  $r = $script:TeamCfg.people | Where-Object { $_.name -eq $script:Me -or $_.account -like "*\$($script:MeUnique)" } | Select-Object -First 1
  $script:MeUnique = if ($r) { $r.account } else { "CONTOSO\$($script:MeUnique)" }
}
$mode = if ($Apply) { 'APPLY' } else { 'PREVIEW (nothing is saved; add -Apply to make the change)' }

switch ($Command) {
  # ================================================================== WHOAMI
  'whoami' {
    "Signed in as : $($script:Me) ($($script:MeUnique))"
    "Project      : $Project  ($ProjUrl)"
    "Change log   : $ChangeLog"
    "Sprints      :"
    Get-Sprints | Where-Object { $_.attributes.startDate } | ForEach-Object {
      '   {0,-14} {1:dd MMM yyyy} - {2:dd MMM yyyy}  {3}' -f $_.name, [datetime]$_.attributes.startDate, [datetime]$_.attributes.finishDate, $_.attributes.timeFrame }
    $undated = @(Get-Sprints | Where-Object { -not $_.attributes.startDate } | ForEach-Object name)
    if ($undated) { '   (no dates: ' + ($undated -join ', ') + ')' }
    Show-QualityAlert
  }

  # ================================================================== ADD
  'add' {
    if (-not $Type -or -not $Title) { throw 'add needs -Type and -Title.' }
    $wit = Get-TypeName $Type
    # ---- v2 rules ----
    $meInfo = Get-PersonInfo $script:MeUnique; if (-not $meInfo) { $meInfo = Get-PersonInfo $script:Me }
    if ($wit -ne 'Task' -and $meInfo -and $meInfo.level -in 'Junior', 'Mid') { throw "A $($meInfo.level) adds Tasks only. Ask your senior ($(Get-SeniorFor $meInfo)) to add the $wit." }
    if ($wit -eq 'Feature' -and $Title -notin $script:Phases) {
      if (-not $AllowCustom) { throw "A Feature is a phase. Use one of: $($script:Phases -join ' | ') (or -AllowCustom for a senior-approved exception)." }
    }
    $parentItem = $null
    if ($Parent) {
      $parentItem = (Get-Items @($Parent))[0]
      $pt = $parentItem.fields.'System.WorkItemType'
      $expected = @{ 'Feature' = 'Epic'; 'Product Backlog Item' = 'Feature'; 'Task' = 'Product Backlog Item' }[$wit]
      if ($expected -and $pt -ne $expected) { throw "A $wit goes under a $expected (project > phase > milestone > task); #$Parent is a $pt." }
      if ($wit -eq 'Product Backlog Item' -and $parentItem.fields.'System.Title' -notin $script:Phases) { Write-Host "Note: #$Parent '$($parentItem.fields.'System.Title')' is not one of the 8 phases." -ForegroundColor Yellow }
    } elseif ($wit -ne 'Epic') { Write-Host "Note: no -Parent given; a $wit should sit under its parent (project > phase > milestone > task)." -ForegroundColor Yellow }
    foreach ($h in (Get-TitleHints $wit $Title $(if ($parentItem) { $parentItem.fields.'System.Title' }))) { Write-Host "Title: $h" -ForegroundColor Yellow }
    if (-not $AssignedTo -and $wit -ne 'Task' -and $meInfo) { $AssignedTo = if ($meInfo.level -in 'Senior', 'Manager') { $meInfo.account } else { Get-SeniorFor $meInfo } }
    $ops = @(Op 'System.Title' $Title); if ($Tag) { $ops += Op 'System.Tags' $Tag }
    $prio = if ($Priority -gt 0) { $Priority } else { 2 }
    $finalState = $State
    switch ($wit) {
      'Epic' { $ops += Op 'Microsoft.VSTS.Common.Priority' $prio; $ops += Op 'Microsoft.VSTS.Common.ValueArea' 'Business'; $createState = 'New'
               if ($Start) { $ops += Op 'Microsoft.VSTS.Scheduling.StartDate' (Iso $Start) }; if ($Due) { $ops += Op 'Microsoft.VSTS.Scheduling.TargetDate' (Iso $Due) } }
      'Feature' { $ops += Op 'Microsoft.VSTS.Common.Priority' $prio; $ops += Op 'Microsoft.VSTS.Common.ValueArea' 'Business'; $createState = if ($State) { $State } else { 'New' }
                  if ($Start) { $ops += Op 'Microsoft.VSTS.Scheduling.StartDate' (Iso $Start) }; if ($Due) { $ops += Op 'Microsoft.VSTS.Scheduling.TargetDate' (Iso $Due) } }
      'Product Backlog Item' {
        if (-not $Due) { throw 'A backlog item needs -Due (Planned End Date); -Start defaults to the same day.' }
        $ops += Op 'Microsoft.VSTS.Common.Priority' $prio; $ops += Op 'Microsoft.VSTS.Common.ValueArea' 'Business'
        $ops += Op 'Custom.Standaredweight' ([string]$(if ($Weight -ge 0) { $Weight } else { 1 }))
        $ops += Op 'Custom.PlannedStartDate' (Iso $(if ($Start) { $Start } else { $Due })); $ops += Op 'Custom.PlannedEndDate' (Iso $Due)
        $createState = if ($State) { $State } else { 'New' } }
      'Task' {
        $act = Resolve-Activity $Activity; if (-not $act) { throw 'A Task needs -Activity (for example Development, Meeting, Testing, Support).' }
        $ops += Op 'Microsoft.VSTS.Common.Activity' $act; $ops += Op 'Microsoft.VSTS.Common.Priority' $prio
        if ($Due) { $ops += Op 'Microsoft.VSTS.Scheduling.DueDate' (Iso $Due) }
        if ($Hours -ge 0) { $ops += Op 'Microsoft.VSTS.Scheduling.CompletedWork' $Hours }
        $est = if ($Estimate -ge 0) { $Estimate } elseif ($Hours -ge 0 -and $State -eq 'Done') { $Hours } else { -1 }
        if ($est -ge 0) { $ops += Op 'Microsoft.VSTS.Scheduling.OriginalEstimate' $est }
        if ($State -eq 'Done' -and (-not $Due -or $Hours -lt 0)) { throw 'A Done task needs -Due and -Hours (Completed Work); Original Estimate defaults to the hours.' }
        if ($State -eq 'Done' -and -not (Test-Evidence $null (Get-SetOps 'Task' $Set).ops)) { throw $script:EvidenceMsg }
        $createState = 'To Do' }
    }
    $ops += Op 'System.State' $createState
    if ($AssignedTo) { $acct = Resolve-OwnerForType $wit (Resolve-Person $AssignedTo); if ($acct) { $ops += Op 'System.AssignedTo' $acct } }
    if ($Description) { $ops += Op 'System.Description' (Format-Description $Description) }
    $setr = Get-SetOps $wit $Set; $ops += $setr.ops
    if ($wit -eq 'Task') {
      if ($Remaining -ge 0) { $ops += Op 'Microsoft.VSTS.Scheduling.RemainingWork' $Remaining }
      elseif ($Estimate -ge 0) { $ops += Op 'Microsoft.VSTS.Scheduling.RemainingWork' ([Math]::Max(0, $Estimate - [Math]::Max(0, $Hours))) }
      if ($Hours -gt 0) { $ld = if ($LogDate) { $LogDate } elseif ($Due -and ([datetime]$Due).Date -le (Get-Date).Date) { $Due } else { (Get-Date).ToString('yyyy-MM-dd') }
        if (([datetime]$ld).Date -gt (Get-Date).Date) { throw "LogDate $ld is in the future: hours are logged on the day they were worked (today or earlier)." }
        $ops += Op 'System.History' "[hours-log] $(([datetime]$ld).ToString('yyyy-MM-dd')) +$Hours h (completed $Hours$(if ($Estimate -ge 0) { " of $Estimate" }) h)" }
    }
    $extra = Get-ExtraOps $wit; $ops += $extra.ops; $ops = Merge-History $ops
    $sprintPath = if ($wit -in 'Task', 'Product Backlog Item') { Resolve-SprintPath $Sprint $Due } elseif ($Sprint -and $Sprint -ne 'none') { Resolve-SprintPath $Sprint $null }
    if ($sprintPath) { $ops += Op 'System.IterationPath' $sprintPath }
    if ($Parent) { $ops += @{ op = 'add'; path = '/relations/-'; value = @{ rel = 'System.LinkTypes.Hierarchy-Reverse'; url = "$Server/_apis/wit/workItems/$Parent" } } }

    $url = "$ProjUrl/_apis/wit/workitems/`$$([uri]::EscapeDataString($wit))?api-version=5.0"
    "Mode: $mode"
    "$wit '$Title'" + $(if ($Parent) { " under #$Parent" } else { '' }) + " | owner: " + $(if ($acct) { $acct } else { '(none - a Task gets the creator)' }) +
      " | sprint: " + $(if ($sprintPath) { $sprintPath.Split('\')[-1] } else { '-' }) + " | state: $createState" + $(if ($finalState -and $finalState -ne $createState) { " then $finalState" } else { '' })
    if ($setr.txt -or $extra.txt) { '   also: ' + (@($setr.txt) + @($extra.txt) -join '; ') }
    Show-OptionalHints $wit $null ($ops | Where-Object { $_.path -like '/fields/*' })
    if (-not $Apply) {
      Invoke-Ado POST ($url -replace '\?', '?validateOnly=true&') $ops 'application/json-patch+json' | Out-Null
      'Valid: the server accepts this item. Run the same command with -Apply to create it.'
      if ($finalState -and $finalState -ne $createState) { "(The move to '$finalState' is checked when applying.)" }
      return
    }
    $new = Invoke-Ado POST $url $ops 'application/json-patch+json'
    $wid = $new.id
    if ($finalState -and $finalState -ne $createState) { Invoke-Ado PATCH "$Server/_apis/wit/workitems/$($wid)?api-version=5.0" @(Op 'System.State' $finalState) 'application/json-patch+json' | Out-Null }
    if ($wit -eq 'Task' -and $AssignedTo -match '^(none|nobody|unassigned)$') { Invoke-Ado PATCH "$Server/_apis/wit/workitems/$($wid)?api-version=5.0" @(Op 'System.AssignedTo' '') 'application/json-patch+json' | Out-Null }
    Write-Change 'add' $wid $wit $Title (($ops | Where-Object { $_.path -like '/fields/*' } | ForEach-Object { $_.path.Replace('/fields/', '') }) -join ',') @{ created = $true }
    "Created #$wid  $ProjUrl/_workitems/edit/$wid"
  }

  # ================================================================== UPDATE
  'update' {
    if (-not $Id) { throw 'update needs -Id (one or more, comma separated).' }
    "Mode: $mode"
    foreach ($item in (Get-Items $Id)) {
      $f = $item.fields; $wit = $f.'System.WorkItemType'; $ops = @(); $changes = @()
      if (-not (Assert-MayChange $f)) { continue }
      if ($Title) { $ops += Op 'System.Title' $Title; $changes += "Title -> $Title"; foreach ($h in (Get-TitleHints $wit $Title $null)) { Write-Host "Title: $h" -ForegroundColor Yellow } }
      if ($PSBoundParameters.ContainsKey('AssignedTo')) { $acct = Resolve-OwnerForType $wit (Resolve-Person $AssignedTo); $ops += Op 'System.AssignedTo' $acct; $changes += "Owner: $(Owner $f) -> $(if ($acct) { $acct } else { '(none)' })" }
      if ($Parent -and [int]$f.'System.Parent' -eq $Parent) { Write-Host "#$($item.id) is already under #$Parent." -ForegroundColor Yellow }
      elseif ($Parent) {
        $np = (Get-Items @($Parent))[0]; $npt = $np.fields.'System.WorkItemType'
        $expected = @{ 'Feature' = 'Epic'; 'Product Backlog Item' = 'Feature'; 'Task' = 'Product Backlog Item' }[$wit]
        if ($expected -and $npt -ne $expected) { Write-Host "#$($item.id): a $wit goes under a $expected; #$Parent is a $npt. Skipped." -ForegroundColor Red; continue }
        $idx = -1; for ($k = 0; $k -lt @($item.relations).Count; $k++) { if ($item.relations[$k].rel -eq 'System.LinkTypes.Hierarchy-Reverse') { $idx = $k } }
        if ($idx -ge 0) { $ops += @{ op = 'remove'; path = "/relations/$idx" } }
        $ops += @{ op = 'add'; path = '/relations/-'; value = @{ rel = 'System.LinkTypes.Hierarchy-Reverse'; url = "$Server/_apis/wit/workItems/$Parent" } }
        $changes += "Parent #$($f.'System.Parent') -> #$Parent ($($np.fields.'System.Title'))" }
      if ($Description) { $ops += Op 'System.Description' (Format-Description $Description); $changes += 'Description replaced' }
      if ($Priority -gt 0) { $ops += Op 'Microsoft.VSTS.Common.Priority' $Priority; $changes += "Priority -> $Priority" }
      if ($Activity) { $ops += Op 'Microsoft.VSTS.Common.Activity' (Resolve-Activity $Activity); $changes += "Activity -> $(Resolve-Activity $Activity)" }
      if ($Weight -ge 0) { $ops += Op 'Custom.Standaredweight' ([string]$Weight); $changes += "Standared weight -> $Weight" }
      if ($Due) {
        $field = switch ($wit) { 'Task' { 'Microsoft.VSTS.Scheduling.DueDate' } 'Product Backlog Item' { 'Custom.PlannedEndDate' } default { 'Microsoft.VSTS.Scheduling.TargetDate' } }
        $ops += Op $field (Iso $Due); $changes += "Due $(DueOf $f) -> $Due" }
      if ($Start) {
        $field = if ($wit -eq 'Product Backlog Item') { 'Custom.PlannedStartDate' } else { 'Microsoft.VSTS.Scheduling.StartDate' }
        if ($wit -ne 'Task') { $ops += Op $field (Iso $Start); $changes += "Start -> $Start" } }
      $cw0 = [double]$f.'Microsoft.VSTS.Scheduling.CompletedWork'; $oe0 = $f.'Microsoft.VSTS.Scheduling.OriginalEstimate'
      $oe = if ($Estimate -ge 0) { $Estimate } elseif ($null -ne $oe0) { [double]$oe0 } else { $null }
      $newCw = $null
      if ($Log -gt 0) {
        if ($wit -ne 'Task') { Write-Host "#$($item.id): hours are logged on Tasks only." -ForegroundColor Red; continue }
        $newCw = $cw0 + $Log
        $ld = ([datetime]$(if ($LogDate) { $LogDate } else { Get-Date })).ToString('yyyy-MM-dd')
        if (([datetime]$ld).Date -gt (Get-Date).Date) { Write-Host "#$($item.id): LogDate $ld is in the future; hours are logged on the day they were worked (today or earlier). Skipped." -ForegroundColor Red; continue }
        $ops += Op 'Microsoft.VSTS.Scheduling.CompletedWork' $newCw
        $ops += Op 'System.History' "[hours-log] $ld +$Log h (completed $newCw$(if ($null -ne $oe) { " of $oe" }) h)"
        $changes += "Logged +$Log h for $ld (Completed Work $cw0 -> $newCw$(if ($null -ne $oe) { " of $oe estimated" }))"
        if (-not $State -and $f.'System.State' -eq 'To Do') { $ops += Op 'System.State' 'In Progress'; $changes += 'State To Do -> In Progress (work started)' }
        if ($null -ne $oe -and $newCw -gt $oe) { Write-Host "#$($item.id): completed ($newCw h) is above the estimate ($oe h). Raise the estimate with -Estimate if the task really needs more." -ForegroundColor Yellow }
        if ($null -eq $oe) { Write-Host "#$($item.id): no Original Estimate yet - add the planned total with -Estimate <hours>." -ForegroundColor Yellow }
      }
      elseif ($Hours -ge 0) {   # correction of the total
        $newCw = $Hours; $ops += Op 'Microsoft.VSTS.Scheduling.CompletedWork' $Hours; $changes += "Completed Work $cw0 -> $Hours (correction)"
        if ($wit -eq 'Task' -and $Hours -ne $cw0) { $ld = ([datetime]$(if ($LogDate) { $LogDate } else { Get-Date })).ToString('yyyy-MM-dd')
          if (([datetime]$ld).Date -gt (Get-Date).Date) { Write-Host "#$($item.id): LogDate $ld is in the future; a correction is dated today or earlier. Skipped." -ForegroundColor Red; continue }
          $ops += Op 'System.History' "[hours-log] $ld $(if ($Hours -gt $cw0) { '+' })$($Hours - $cw0) h (corrected total $Hours h)" }
      }
      if ($Estimate -ge 0) { $ops += Op 'Microsoft.VSTS.Scheduling.OriginalEstimate' $Estimate; $changes += "Original Estimate -> $Estimate" }
      $isDone = ($(if ($State) { $State } else { $f.'System.State' }) -eq 'Done')   # the server requires Remaining Work empty on a Done task
      if ($wit -eq 'Task' -and -not $isDone) {
        if ($Remaining -ge 0) { $ops += Op 'Microsoft.VSTS.Scheduling.RemainingWork' $Remaining; $changes += "Remaining -> $Remaining" }
        elseif ($null -ne $oe -and ($null -ne $newCw -or $Estimate -ge 0)) { $rw = [Math]::Max(0, $oe - $(if ($null -ne $newCw) { $newCw } else { $cw0 })); $ops += Op 'Microsoft.VSTS.Scheduling.RemainingWork' $rw; $changes += "Remaining -> $rw" }
      }
      $setr = Get-SetOps $wit $Set; $ops += $setr.ops; $changes += $setr.txt
      $extra = Get-ExtraOps $wit; $ops += $extra.ops; $changes += $extra.txt; $ops = Merge-History $ops
      if ($State -and $State -ne $f.'System.State') {
        if ($wit -eq 'Task' -and $State -eq 'Done') {
          $cw = if ($null -ne $newCw) { $newCw } elseif ($Hours -ge 0) { $Hours } else { $f.'Microsoft.VSTS.Scheduling.CompletedWork' }
          $oe = if ($Estimate -ge 0) { $Estimate } else { $f.'Microsoft.VSTS.Scheduling.OriginalEstimate' }
          $dd = if ($Due) { $Due } else { $f.'Microsoft.VSTS.Scheduling.DueDate' }
          if ($null -eq $cw -or -not $dd) { Write-Host "#$($item.id): a Done task needs Completed Work and Due Date. Give -Hours and/or -Due." -ForegroundColor Yellow; continue }
          if (-not (Test-Evidence $item $setr.ops)) { Write-Host "#$($item.id): $($script:EvidenceMsg)" -ForegroundColor Red; continue }
          if ($null -eq $oe) { $ops += Op 'Microsoft.VSTS.Scheduling.OriginalEstimate' $cw; $changes += "Original Estimate -> $cw (= hours)" }
        }
        $ops += Op 'System.State' $State; $changes += "State $($f.'System.State') -> $State" }
      if ($Sprint) {
        $sp = Resolve-SprintPath $Sprint $(if ($Due) { $Due } else { DueOf $f })
        if ($Sprint -eq 'none') { $sp = $Project }
        if ($sp -and $sp -eq $f.'System.IterationPath') { }
        elseif ($sp) { $ops += Op 'System.IterationPath' $sp; $changes += "Sprint $(ShortSprint $f) -> $($sp.Split('\')[-1])" }
        else { Write-Host "#$($item.id): no sprint covers its due date; sprint unchanged." -ForegroundColor Yellow } }
      if (-not $ops) { "#$($item.id): nothing to change."; continue }
      "#$($item.id) $wit '$($f.'System.Title')' [$(Owner $f)]: " + ($changes -join '; ')
      Show-OptionalHints $wit $f ($ops | Where-Object { $_.path -like '/fields/*' })
      $u = "$Server/_apis/wit/workitems/$($item.id)?api-version=5.0"
      if (-not $Apply) { Invoke-Ado PATCH ($u -replace '\?', '?validateOnly=true&') $ops 'application/json-patch+json' | Out-Null; '   valid' }
      else {
        $old = @{}; foreach ($o in $ops) { if ($o.path -like '/fields/*' -and $o.path -ne '/fields/System.History') { $fn = $o.path.Replace('/fields/', ''); $v = $f.$fn; if ($v -and $v.uniqueName) { $v = $v.uniqueName }; $old[$fn] = $v } }
        if ($Parent) { $old['__parent'] = $f.'System.Parent' }
        Invoke-Ado PATCH $u $ops 'application/json-patch+json' | Out-Null; Write-Change 'update' $item.id $wit $f.'System.Title' ($changes -join '; ') $old; '   updated' }
    }
    if (-not $Apply) { 'Run the same command with -Apply to save these changes.' }
    elseif ($State -eq 'Done') { Show-QualityAlert -Quiet }
  }

  # ================================================================== DELETE
  'delete' {
    if (-not $Id) { throw 'delete needs -Id.' }
    "Mode: $mode"
    $items = @(Get-Items $Id | Where-Object { Assert-MayChange $_.fields })
    if (-not $items) { 'Nothing you may delete.'; return }
    foreach ($item in $items) {
      $f = $item.fields
      $kids = @($item.relations | Where-Object rel -eq 'System.LinkTypes.Hierarchy-Forward').Count
      "#$($item.id) $($f.'System.WorkItemType') | $($f.'System.State') | $(Owner $f) | $($f.'System.Title')" + $(if ($kids) { "  (has $kids child items - they are NOT deleted)" } else { '' })
    }
    if (-not $Apply) { 'These items would go to the Recycle Bin (restorable). Run the same command with -Apply to delete them.'; return }
    foreach ($item in $items) {
      Invoke-Ado DELETE "$Server/_apis/wit/workitems/$($item.id)?api-version=5.0" $null | Out-Null
      Write-Change 'delete' $item.id $item.fields.'System.WorkItemType' $item.fields.'System.Title' 'moved to Recycle Bin' @{ deleted = $true }
      "   deleted #$($item.id)"
    }
  }

  # ================================================================== LIST / REPORT
  { $_ -in 'list', 'report' } {
    $where = @("[System.TeamProject] = '$($Project.Replace("'", "''"))'", "[System.State] <> 'Removed'")
    if ($Type) { $where += "[System.WorkItemType] = '$(Get-TypeName $Type)'" }
    if ($State) { $where += "[System.State] = '$State'" }
    if ($Tag) { $where += "[System.Tags] Contains '$($Tag.Replace("'", "''"))'" }
    if ($Person) {
      if ($Person -eq 'me') { $where += '[System.AssignedTo] = @Me' }
      elseif ($Person -match '^(none|unassigned)$') { $where += "[System.AssignedTo] = ''" }
      else { $acct = Resolve-Person $Person; $m = Get-Members | Where-Object uniqueName -eq $acct; $where += "[System.AssignedTo] = '$(if ($m) { $m.displayName } else { $acct })'" }
    }
    if ($Sprint) { $where += "[System.IterationPath] = '$((Resolve-SprintPath $Sprint $null).Replace("'", "''"))'" }
    $wiql = @{ query = "Select [System.Id] From WorkItems Where " + ($where -join ' And ') + " Order By [System.Id]" }
    $ids = @((Invoke-Ado POST "$ProjUrl/_apis/wit/wiql?api-version=5.0" $wiql).workItems.id)
    $items = if ($ids) { Get-Items $ids } else { @() }
    $rows = foreach ($it in $items) {
      $f = $it.fields
      [pscustomobject]@{ Id = $it.id; Type = $f.'System.WorkItemType'.Replace('Product Backlog Item', 'PBI'); State = $f.'System.State'; Owner = Owner $f
        Sprint = ShortSprint $f; Due = DueOf $f; Hours = $f.'Microsoft.VSTS.Scheduling.CompletedWork'; Title = $f.'System.Title'
        Parent = (($it.relations | Where-Object rel -eq 'System.LinkTypes.Hierarchy-Reverse').url -replace '.*/', '') }
    }
    if ($From) { $rows = $rows | Where-Object { $_.Due -and $_.Due -ge ([datetime]$From).ToString('yyyy-MM-dd') } }
    if ($To) { $rows = $rows | Where-Object { $_.Due -and $_.Due -le ([datetime]$To).ToString('yyyy-MM-dd') } }
    $rows = @($rows)
    if ($Out) { $rows | Export-Csv $Out -NoTypeInformation -Encoding UTF8; "Saved $($rows.Count) rows to $Out" }
    if ($Command -eq 'list') {
      "$($rows.Count) items"
      $rows | Format-Table Id, Type, State, Owner, Sprint, Due, @{ n = 'Title'; e = { if ($_.Title.Length -gt 60) { $_.Title.Substring(0, 57) + '...' } else { $_.Title } } } -AutoSize | Out-String -Width 220
    } else {
      $today = (Get-Date).ToString('yyyy-MM-dd')
      "Items: $($rows.Count)"
      ''
      'By person and state:'
      $rows | Group-Object Owner | Sort-Object Name | ForEach-Object { '  {0,-38} {1,4}  {2}' -f $_.Name, $_.Count, (($_.Group | Group-Object State | Sort-Object Name | ForEach-Object { $_.Name + ' ' + $_.Count }) -join ', ') }
      ''
      'By sprint:'
      $rows | Group-Object Sprint | Sort-Object Name | ForEach-Object { '  {0,-14} {1,4}  {2}' -f $_.Name, $_.Count, (($_.Group | Group-Object State | Sort-Object Name | ForEach-Object { $_.Name + ' ' + $_.Count }) -join ', ') }
      ''
      $overdue = @($rows | Where-Object { $_.Due -and $_.Due -lt $today -and $_.State -notin 'Done', 'Removed' })
      "Overdue (due date passed, not Done): $($overdue.Count)"
      $overdue | Select-Object -First 25 | ForEach-Object { '  #{0} {1} | {2} | due {3} | {4}' -f $_.Id, $_.Type, $_.Owner, $_.Due, $_.Title }
      $un = @($rows | Where-Object { $_.Owner -eq '(unassigned)' -and $_.Type -in 'PBI', 'Task' })
      "Unassigned backlog items / tasks: $($un.Count)"
      $un | Select-Object -First 25 | ForEach-Object { '  #{0} {1} | {2} | {3}' -f $_.Id, $_.Type, $_.State, $_.Title }
      $nohours = @($rows | Where-Object { $_.Type -eq 'Task' -and $_.State -eq 'Done' -and -not $_.Hours })
      "Done tasks without hours: $($nohours.Count)"
    }
  }

  # ================================================================== BULK (one row = one change)
  'bulk' {
    if (-not $File -or -not (Test-Path $File)) { throw 'bulk needs -File <changes.csv> (save the Excel template as CSV UTF-8, or let Claude convert it).' }
    $rows = @(Import-Csv $File -Encoding UTF8 | Where-Object { $_.Action })
    "Mode: $mode   rows: $($rows.Count)"
    $map = @{ add = 'add'; update = 'update'; delete = 'delete'; move = 'update'; reassign = 'update'; loghours = 'update'; state = 'update'; close = 'update' }
    $n = 0; $ok = 0; $bad = 0
    foreach ($r in $rows) {
      $n++; $act = ($r.Action -replace '\s', '').ToLower(); $cmd = $map[$act]
      if (-not $cmd) { Write-Host "Row ${n}: unknown Action '$($r.Action)' (use Add, Update, Delete, Move, Reassign, LogHours, State, Close)" -ForegroundColor Red; $bad++; continue }
      $a = @{}
      foreach ($k in 'Type', 'Title', 'State', 'AssignedTo', 'Description', 'Start', 'Due', 'Activity', 'Sprint', 'Tag', 'LogDate', 'Comment', 'Link', 'LinkName', 'Set') { if ($r.$k) { $a[$k] = $r.$k } }
      foreach ($k in 'Hours', 'Estimate', 'Remaining') { if ($r.$k -ne $null -and $r.$k -ne '') { $a[$k] = [double]$r.$k } }
      foreach ($k in 'Weight', 'Priority') { if ($r.$k) { $a[$k] = [int]$r.$k } }
      if ($r.Parent -match '^\s*\d+\s*$') { $a['Parent'] = [int]$r.Parent }
      elseif ($r.Parent) {   # parent given by title: the item one level up (Task -> milestone, milestone -> phase under ParentProject)
        $ptype = switch -Regex ($r.Type) { '^(task|t)$' { 'Product Backlog Item' } '^(pbi|backlog.*|product backlog item)$' { 'Feature' } '^(feature|f)$' { 'Epic' } default { 'Product Backlog Item' } }
        $pq = @{ query = "Select [System.Id] From WorkItems Where [System.TeamProject] = '$Project' And [System.WorkItemType] = '$ptype' And [System.State] <> 'Removed' And [System.Title] = '$($r.Parent.Trim().Replace("'", "''"))'" }
        $hits = @((Invoke-Ado POST "$ProjUrl/_apis/wit/wiql?api-version=5.0" $pq).workItems | Where-Object { $_ } | ForEach-Object { $_.id })   # no match -> empty (PS 5.1: @($null).Count is 1)
        if ($hits.Count -gt 1 -and $r.ParentProject) {   # same phase name in several projects: pick the one under the named project
          $hits = @(Get-Items $hits | Where-Object { $e = (Get-Items @([int]$_.fields.'System.Parent'))[0]; $e.fields.'System.Title' -eq $r.ParentProject.Trim() } | ForEach-Object { $_.id }) }
        if ($hits.Count -eq 1) { $a['Parent'] = [int]$hits[0] }
        else { Write-Host "Row ${n}: parent '$($r.Parent)' matched $($hits.Count) items$(if ($hits.Count -gt 1) { ' - add ParentProject or use the Id' } else { ' - create it first or check the title' })" -ForegroundColor Red; $bad++; continue }
      }
      if ($act -in 'loghours', 'close' -and $cmd -eq 'update' -and $a.ContainsKey('Hours')) { $a['Log'] = $a['Hours']; $a.Remove('Hours') }   # daily progress adds to Completed Work
      if ($act -eq 'close' -and -not $a.State) { $a.State = 'Done' }
      if ($cmd -ne 'add') { if (-not $r.Id) { Write-Host "Row ${n}: $($r.Action) needs Id" -ForegroundColor Red; $bad++; continue }; $a.Id = @($r.Id -split '[,; ]+' | Where-Object { $_ } | ForEach-Object { [int]$_ }) }
      if ($Apply) { $a.Apply = $true }
      $argStr = ($a.GetEnumerator() | ForEach-Object {
          if ($_.Value -is [bool]) { "-$($_.Key)" }
          elseif ($_.Value -is [array]) { "-$($_.Key) " + ($_.Value -join ',') }
          elseif ($_.Value -is [int] -or $_.Value -is [double]) { "-$($_.Key) $($_.Value)" }
          else { "-$($_.Key) '" + ($_.Value -replace "'", "''") + "'" } }) -join ' '
      Write-Host "--- row $n : $($r.Action) $(if ($r.Id) { "#$($r.Id)" } else { $r.Title })" -ForegroundColor Cyan
      & powershell -NoProfile -ExecutionPolicy Bypass -Command "& '$PSCommandPath' $cmd $argStr; exit `$LASTEXITCODE"
      if ($LASTEXITCODE -eq 0) { $ok++ } else { $bad++ }
    }
    "Bulk done: $ok ok, $bad with errors" + $(if (-not $Apply) { ' (preview - run again with -Apply)' } else { '' })
  }

  # ================================================================== UNDO (from the undo journal)
  'undo' {
    if (-not (Test-Path $UndoLog)) { 'No undo journal yet.'; return }
    $entries = @(Get-Content $UndoLog -Encoding UTF8 | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.user -eq $script:Me })
    if ($Id) { $entries = @($entries | Where-Object { [int]$_.id -in $Id }) }
    elseif ($Since) { $entries = @($entries | Where-Object { [datetime]$_.time -ge [datetime]$Since }) }
    else { throw 'undo needs -Id <ids> or -Since <yyyy-MM-ddTHH:mm>.' }
    "Mode: $mode   changes to undo (newest first): $($entries.Count)"
    [array]::Reverse($entries)
    foreach ($e in $entries) {
      $u = "$Server/_apis/wit/workitems/$($e.id)?api-version=5.0"
      if ($e.old.created) { "#$($e.id): created at $($e.time) -> delete (Recycle Bin)"; if ($Apply) { Invoke-Ado DELETE $u $null | Out-Null; Write-Change 'undo-add' $e.id '' '' 'deleted' @{ deleted = $true } }; continue }
      if ($e.old.deleted) { "#$($e.id): deleted at $($e.time) -> restore from Recycle Bin"; if ($Apply) { Invoke-Ado PATCH "$ProjUrl/_apis/wit/recyclebin/$($e.id)?api-version=5.0" @{ IsDeleted = $false } | Out-Null }; continue }
      $ops = @(); $txt = @()
      foreach ($p in $e.old.PSObject.Properties) {
        if ($p.Name -eq '__parent') { continue }
        $ops += Op $p.Name $(if ($null -eq $p.Value) { '' } else { $p.Value }); $txt += "$($p.Name) -> $($p.Value)" }
      if ($e.old.__parent) {
        $cur = (Get-Items @([int]$e.id))[0]; $idx = -1
        for ($k = 0; $k -lt @($cur.relations).Count; $k++) { if ($cur.relations[$k].rel -eq 'System.LinkTypes.Hierarchy-Reverse') { $idx = $k } }
        if ($idx -ge 0) { $ops += @{ op = 'remove'; path = "/relations/$idx" } }
        $ops += @{ op = 'add'; path = '/relations/-'; value = @{ rel = 'System.LinkTypes.Hierarchy-Reverse'; url = "$Server/_apis/wit/workItems/$($e.old.__parent)" } }; $txt += "parent -> #$($e.old.__parent)" }
      if (-not $ops) { continue }
      "#$($e.id): back to " + ($txt -join '; ')
      if ($Apply) { Invoke-Ado PATCH $u $ops 'application/json-patch+json' | Out-Null; Write-Change 'undo' $e.id '' '' ($txt -join '; ') }
      else { Invoke-Ado PATCH ($u -replace '\?', '?validateOnly=true&') $ops 'application/json-patch+json' | Out-Null; '   valid' }
    }
  }

  # ================================================================== COMPLIANCE (Repetitive Non-Compliance Policy)
  'compliance' {
    $cfg = $script:TeamCfg.compliance
    $m0 = if ($Month) { [datetime]"$Month-01" } else { Get-Date -Day 1 }; $m0 = $m0.Date
    $today = (Get-Date).Date
    function WorkDays($first, [switch]$IncludeExempt, [switch]$ToYesterday) {
      # weekly submission: a day is judged only after its week (Sunday-Thursday sprint) has closed
      $closed = if ($WithToday) { $today } else { $today.AddDays(-1) }; if (-not $ToYesterday) { while ($closed.DayOfWeek -ne [DayOfWeek]::Thursday) { $closed = $closed.AddDays(-1) } }
      $last = $first.AddMonths(1).AddDays(-1); if ($last -gt $closed) { $last = $closed }
      $d = $first; $out = @()
      while ($d -le $last) {
        $ds = $d.ToString('yyyy-MM-dd')
        $exempt = @($cfg.exemptPeriods | Where-Object { $ds -ge $_.from -and $ds -le $_.to }).Count -gt 0   # not measured (see exemptPeriods)
        $monitored = -not $cfg.monitorFrom -or $ds -ge $cfg.monitorFrom   # nothing before monitorFrom (start of NOV Sprint 4) is shown or counted
        if ($monitored -and $d.DayOfWeek.ToString() -in $cfg.workingDays -and $ds -notin $cfg.holidays -and ($IncludeExempt -or -not $exempt)) { $out += $ds }
        $d = $d.AddDays(1) }
      $out
    }
    # Hours per person per day from the Completed Work history of each task:
    #  - every increase of Completed Work counts on the date in its "[hours-log] yyyy-MM-dd" note (written by -Log / -Hours),
    #    otherwise on the day the change was saved;
    #  - hours entered when the task was created (old imports) count on the [hours-log] date or the task's Due Date.
    $script:HourCache = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'AzureDevOps-EA-hours-cache.json'
    function Get-AllHours($from) {
      $cache = @{}; if (Test-Path $script:HourCache) { (Get-Content $script:HourCache -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $cache[$_.Name] = $_.Value } }
      $fd = $from.ToString('yyyy-MM-dd')
      $q = @{ query = "Select [System.Id] From WorkItems Where [System.TeamProject] = '$Project' And [System.WorkItemType] = 'Task' And [System.State] <> 'Removed' And ([System.ChangedDate] >= '$fd' Or [Microsoft.VSTS.Scheduling.DueDate] >= '$fd')" }
      $ids = @((Invoke-Ado POST "$ProjUrl/_apis/wit/wiql?api-version=5.0" $q).workItems.id)
      $h = @{}; $fetched = 0
      foreach ($it in $(if ($ids) { Get-Items $ids } else { @() })) {
        $f = $it.fields
        if (-not $cfg.countLeaveAsHours -and $f.'Microsoft.VSTS.Common.Activity' -eq 'Leave Permession') { continue }
        $who = Get-PersonInfo (Owner $f); if (-not $who) { continue }
        $c = $cache["$($it.id)"]
        $rev = if ($it.rev) { [int]$it.rev } else { [int]$f.'System.Rev' }
        if (-not $c -or [int]$c.rev -ne $rev -or $rev -eq 0) {
          $fetched++; $entries = @()
          $ups = (Invoke-Ado GET "$Server/_apis/wit/workItems/$($it.id)/updates?api-version=5.0").value
          foreach ($u in $ups) {
            $cwc = $u.fields.'Microsoft.VSTS.Scheduling.CompletedWork'; if (-not $cwc) { continue }
            $delta = [double]$cwc.newValue - [double]$cwc.oldValue; if ($delta -eq 0) { continue }
            $hist = [string]$u.fields.'System.History'.newValue
            # local (Cairo) date: due dates typed in the web UI are stored as local midnight (21:00/22:00 UTC the day before); imports are 00:00 UTC
            $dueD = if ($f.'Microsoft.VSTS.Scheduling.DueDate') { ([datetime]$f.'Microsoft.VSTS.Scheduling.DueDate').ToLocalTime().ToString('yyyy-MM-dd') }
            $chg = if ($u.fields.'System.ChangedDate'.newValue) { ([datetime]$u.fields.'System.ChangedDate'.newValue).ToLocalTime().ToString('yyyy-MM-dd') } else { ([datetime]$u.revisedDate).ToLocalTime().ToString('yyyy-MM-dd') }
            $stateThen = if ($u.fields.'System.State') { $u.fields.'System.State'.newValue } else { $null }
            $wasDone = ($stateThen -eq 'Done') -or ($null -eq $stateThen -and $f.'System.State' -eq 'Done' -and $f.'Microsoft.VSTS.Common.ClosedDate' -and ([datetime]$f.'Microsoft.VSTS.Common.ClosedDate').ToLocalTime().ToString('yyyy-MM-dd') -le $chg)
            $d = if ($hist -match '\[hours-log\]\s*(\d{4}-\d{2}-\d{2})') { if ($delta -lt 0 -and $Matches[1] -gt $chg) { $chg } else { $Matches[1] } }   # dated by -Log / -Hours (hours removed with a later date count on the change day; leave logged ahead keeps its date)
                 elseif ($null -eq $cwc.oldValue -and $dueD -and [int]$u.rev -le 1) { $dueD }                      # hours entered at creation (imports)
                 elseif ($wasDone -and $dueD -and $dueD -lt $chg) { $dueD }                                        # hours added later to finished work: its due date
                 else { $chg }                                                                                      # progress saved in the web UI: that day
            $entries += , @($d, $delta)
          }
          $c = [pscustomobject]@{ rev = $rev; entries = $entries }; $cache["$($it.id)"] = $c
        }
        foreach ($e in @($c.entries)) { if ($e[0] -ge $fd) { $k = "$($who.account)|$($e[0])"; $h[$k] = [double]$h[$k] + [double]$e[1] } }
      }
      $cache | ConvertTo-Json -Depth 5 -Compress | Set-Content -Path $script:HourCache -Encoding UTF8
      Write-Host "(hours read from task history; $fetched tasks refreshed, others from cache)" -ForegroundColor DarkGray
      $h
    }
    # Days off (full-day leave) are set in the team's sprint capacity, not logged as tasks: a day off is not a working day
    # for that person (no 4 h minimum, no 8 h baseline). Saved to Documents\AzureDevOps-EA-daysoff.json for the dashboards.
    function Get-DaysOff {
      $off = @{}; $list = @()
      $file = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'AzureDevOps-EA-daysoff.json'
      try {
        foreach ($it in @((Invoke-Ado GET "$TeamUrl/_apis/work/teamsettings/iterations?api-version=5.0").value)) {
          foreach ($m in @((Invoke-Ado GET "$TeamUrl/_apis/work/teamsettings/iterations/$($it.id)/capacities?api-version=5.0").value)) {
            $acct = "$($m.teamMember.uniqueName)"
            foreach ($r in @($m.daysOff)) {
              $d = ([datetime]$r.start).ToUniversalTime().Date; $e = ([datetime]$r.end).ToUniversalTime().Date
              while ($d -le $e) { $ds = $d.ToString('yyyy-MM-dd'); if (-not $off["$($acct.ToLower())|$ds"]) { $off["$($acct.ToLower())|$ds"] = $true; $list += [pscustomobject]@{ account = $acct; date = $ds; sprint = $it.name } }; $d = $d.AddDays(1) }
            }
          }
        }
        ConvertTo-Json -InputObject @($list) -Compress | Set-Content -Path $file -Encoding UTF8
      } catch { Write-Host "(days off could not be read: $($_.Exception.Message))" -ForegroundColor Yellow }
      $off
    }
    $script:DaysOff = Get-DaysOff
    function IsOff($acct, $ds) { [bool]$script:DaysOff["$("$acct".ToLower())|$ds"] }
    $script:AllHours = $null
    function HoursByDay($first) { if (-not $script:AllHours) { $script:AllHours = Get-AllHours ($m0.AddMonths(-2)) }; $script:AllHours }
    $people = @($script:TeamCfg.people | Where-Object { $_.level -notin $cfg.excludeLevels })
    if ($Person) { $acct = if ($Person -eq 'me') { $script:MeUnique } else { Resolve-Person $Person }; $people = @($people | Where-Object account -eq $acct) }
    $months = @($m0, $m0.AddMonths(-1), $m0.AddMonths(-2))
    $below = @{}   # month index -> account -> list of days below the minimum
    for ($mi = 0; $mi -lt 3; $mi++) {
      $wd = WorkDays $months[$mi]; $hb = HoursByDay $months[$mi]; $below[$mi] = @{}
      foreach ($p in $people) { $below[$mi][$p.account] = @($wd | Where-Object { -not (IsOff $p.account $_) -and [double]$hb["$($p.account)|$_"] -lt $cfg.minHoursPerDay } | ForEach-Object { "$_ ($([double]$hb["$($p.account)|$_"]) h)" }) }
      if ($mi -eq 0) { $hours0 = $hb; $wd0 = $wd }
    }
    $wdOpen = @(WorkDays $m0 -ToYesterday)   # measured days up to yesterday, the open week included (monitored now, judged Thursday)
    $rows = foreach ($p in $people) {
      $n = @($below[0][$p.account]).Count
      $myOpen = @($wdOpen | Where-Object { -not (IsOff $p.account $_) })
      $openBelow = @($myOpen | Where-Object { $_ -notin $wd0 -and [double]$hours0["$($p.account)|$_"] -lt $cfg.minHoursPerDay })
      $lastExempt = ($cfg.exemptPeriods | ForEach-Object { $_.to } | Sort-Object | Select-Object -Last 1)
      $pending = @(WorkDays $m0 -ToYesterday | Where-Object { -not $lastExempt -or $_ -gt $lastExempt }).Count -gt 0
      $action = if (@($wd0).Count -eq 0 -and -not $pending) { if ($lastExempt -and $m0.ToString('yyyy-MM-dd') -gt $lastExempt) { 'Not judged yet (no closed day this month)' } else { 'Not measured (imported history)' } }
                elseif ($n -eq 0) { if (@($wd0).Count) { 'Compliant' } else { 'On track' } }
                else { $ma = $cfg.monthlyActions | Where-Object { $_.day -eq [Math]::Min($n, 4) }; $ma.action + $(if ($n -ge 4) { " (x$($n - 3))" } else { '' }) }
      if ($openBelow.Count) {
        $note = "This week: $($openBelow.Count) day(s) below $($cfg.minHoursPerDay) h (can still be updated until Thursday)"
        $action = if ($n -eq 0) { $note } else { "$action; $note" } }
      $esc = ''
      if ($n -in 2, 3) {
        $k = 1; while ($k -lt 3 -and @($below[$k][$p.account]).Count -eq $n) { $k++ }
        $rule = $cfg.repeated | Where-Object { $_.days -eq $n -and $_.months -eq [Math]::Min($k, 3) }
        if ($k -ge 2 -and $rule) { $esc = "$($rule.action) ($k consecutive months with $n days)" }
      }
      # monitoring view: every working day of the month up to yesterday, exempt days included
      $allWd = @(WorkDays $m0 -IncludeExempt -ToYesterday | Where-Object { -not (IsOff $p.account $_) })   # days off are not working days for this person
      $total = ($allWd | ForEach-Object { [double]$hours0["$($p.account)|$_"] } | Measure-Object -Sum).Sum
      $allBelow = @($allWd | Where-Object { [double]$hours0["$($p.account)|$_"] -lt $cfg.minHoursPerDay })
      [pscustomobject]@{ Person = $p.name; Level = $p.level; Group = $p.group; WorkDays = $allWd.Count; HoursLogged = $total
        AvgPerDay = $(if ($allWd.Count) { [Math]::Round($total / $allWd.Count, 1) } else { 0 }); DaysBelowAll = $allBelow.Count
        DaysOff = @(WorkDays $m0 -IncludeExempt -ToYesterday | Where-Object { IsOff $p.account $_ }).Count
        MeasuredDays = $myOpen.Count; DaysBelow = $n + $openBelow.Count; PolicyLevel = $action; Escalation = $esc; Days = (@($below[0][$p.account]) -join ', ') }
    }
    $rows = @($rows | Sort-Object DaysBelowAll -Descending)
    "Policy compliance $($m0.ToString('MMMM yyyy'))$(if ($cfg.monitorFrom -and $cfg.monitorFrom -gt $m0.ToString('yyyy-MM-dd')) { ' from ' + ([datetime]$cfg.monitorFrom).ToString('d MMM') + ' (NOV Sprint 4)' }) - minimum $($cfg.minHoursPerDay) h per working day ($($cfg.workingDays -join '-')); a week is judged after it closes (Thursday), the current week can still be updated"
    'Shows the policy level reached only; HR decides any action.'
    foreach ($e in $cfg.exemptPeriods) { if ($e.to -ge $m0.AddMonths(-2).ToString('yyyy-MM-dd') -and $e.from -le $m0.AddMonths(1).AddDays(-1).ToString('yyyy-MM-dd')) { "Not measured $($e.from) to $($e.to): $($e.reason)" } }
    'Monitoring columns (WorkDays, HoursLogged, AvgPerDay, DaysBelowAll) cover every working day of the month up to yesterday, including days that are not measured.'
    $rows | Format-Table Person, Level, Group, WorkDays, HoursLogged, AvgPerDay, DaysBelowAll, MeasuredDays, DaysBelow, PolicyLevel, Escalation -AutoSize | Out-String -Width 250
    if ($Out) { $rows | Export-Csv $Out -NoTypeInformation -Encoding UTF8; "Saved to $Out" }
    if ($Markdown) {
      ''
      "| Person | Group | Working days | Hours logged | Avg h / day | Days below $($cfg.minHoursPerDay) h (all days) | Measured days | Days below $($cfg.minHoursPerDay) h (measured) | Policy level (measured days) |"
      '|---|---|---|---|---|---|---|---|---|'
      foreach ($r in $rows) { "| $($r.Person) | $($r.Group) | $($r.WorkDays) | $($r.HoursLogged) | $($r.AvgPerDay) | $($r.DaysBelowAll) | $($r.MeasuredDays) | $(if ($r.DaysBelow -ge 3) { "**$($r.DaysBelow)**" } else { $r.DaysBelow }) | $($r.PolicyLevel) |" }
      # hours per person per day: the last 10 monitored working days (bold = below the minimum)
      $dd = @(@(WorkDays $m0.AddMonths(-1) -IncludeExempt -ToYesterday) + @(WorkDays $m0 -IncludeExempt -ToYesterday) | Select-Object -Last 10)   # spans the month change (a sprint can cross it)
      if ($dd) {
        ''
        'DAILY-HOURS'
        '| Person | Group | ' + (($dd | ForEach-Object { ([datetime]$_).ToString('ddd dd MMM') }) -join ' | ') + ' | Total |'
        '|---|---|' + ('---|' * ($dd.Count + 1))
        foreach ($p in ($people | Sort-Object group, name)) {
          $vals = $dd | ForEach-Object { [double]$hours0["$($p.account)|$_"] }
          $cells = for ($j = 0; $j -lt $dd.Count; $j++) { $v = $vals[$j]; if (IsOff $p.account $dd[$j]) { if ($v) { "off ($v)" } else { 'off' } } elseif ($v -lt $cfg.minHoursPerDay) { "**$v**" } else { "$v" } }
          "| $($p.name) | $($p.group) | " + ($cells -join ' | ') + " | $(($vals | Measure-Object -Sum).Sum) |"
        }
      }
    }
  }

  # ================================================================== CHECK (data quality against the agreed rules, read-only)
  'check' {
    $q = @{ query = "Select [System.Id] From WorkItems Where [System.TeamProject] = '$Project' And [System.State] <> 'Removed'" }
    $ids = @((Invoke-Ado POST "$ProjUrl/_apis/wit/wiql?api-version=5.0" $q).workItems.id)
    $items = Get-Items $ids; $by = @{}; foreach ($i in $items) { $by[[int]$i.id] = $i }
    $today = (Get-Date).ToString('yyyy-MM-dd'); $issues = @()
    foreach ($i in $items) {
      $f = $i.fields; $wit = $f.'System.WorkItemType'; $p = $f.'System.Parent'; $pi = if ($p) { $by[[int]$p] }
      $own = Get-PersonInfo (Owner $f)
      if ($wit -ne 'Task' -and (Test-ParentOwner $own)) { $issues += [pscustomobject]@{ Rule = 'Junior/Mid owns a parent item'; Id = $i.id; Type = $wit; Owner = Owner $f; Title = $f.'System.Title' } }
      if ($wit -eq 'Feature' -and $f.'System.Title' -notin $script:Phases) { $issues += [pscustomobject]@{ Rule = 'Feature is not one of the 8 phases'; Id = $i.id; Type = $wit; Owner = Owner $f; Title = $f.'System.Title' } }
      if ($wit -eq 'Task' -and $pi -and $f.'System.Title'.Trim() -eq $pi.fields.'System.Title'.Trim()) { $issues += [pscustomobject]@{ Rule = 'Task title same as its backlog item'; Id = $i.id; Type = $wit; Owner = Owner $f; Title = $f.'System.Title' } }
      if ($wit -eq 'Task' -and $f.'System.State' -eq 'Done' -and -not $f.'Microsoft.VSTS.Scheduling.CompletedWork' -and $f.'System.Tags' -notmatch 'hours-in-daily-tasks') { $issues += [pscustomobject]@{ Rule = 'Done task without hours'; Id = $i.id; Type = $wit; Owner = Owner $f; Title = $f.'System.Title' } }
      if ($wit -in 'Task', 'Product Backlog Item' -and $f.'System.State' -notin 'Done', 'Removed' -and (DueOf $f) -and (DueOf $f) -lt $today) { $issues += [pscustomobject]@{ Rule = 'Open and past its due date'; Id = $i.id; Type = $wit; Owner = Owner $f; Title = $f.'System.Title' } }
      $closed = if ($f.'Microsoft.VSTS.Common.ClosedDate') { ([datetime]$f.'Microsoft.VSTS.Common.ClosedDate').ToLocalTime().ToString('yyyy-MM-dd') }
      if ($wit -eq 'Task' -and $f.'System.State' -eq 'Done' -and $closed -ge $script:RuleStart -and "$($f.'Microsoft.VSTS.Common.Activity')" -notlike 'Leave*') {
        if (-not (Test-Evidence $i $null)) { $issues += [pscustomobject]@{ Rule = 'Done task without evidence link'; Id = $i.id; Type = $wit; Owner = Owner $f; Title = $f.'System.Title' } }
        if ($null -eq $f.'Custom.QualityOfWork' -or "$($f.'Custom.QualityOfWork')" -eq '') { $issues += [pscustomobject]@{ Rule = 'Done task without Quality of Work (senior)'; Id = $i.id; Type = $wit; Owner = Owner $f; Title = $f.'System.Title' } } }
      if ($wit -in 'Feature', 'Product Backlog Item', 'Task' -and -not $p) { $issues += [pscustomobject]@{ Rule = 'No parent'; Id = $i.id; Type = $wit; Owner = Owner $f; Title = $f.'System.Title' } }
    }
    if ($Person) { $acct = if ($Person -eq 'me') { $script:Me } else { (Get-PersonInfo (Resolve-Person $Person)).name }; $issues = @($issues | Where-Object { $_.Owner -like "*$acct*" }) }
    "Rule checks on $($items.Count) items:"
    $issues | Group-Object Rule | Sort-Object Count -Descending | ForEach-Object { '  {0,-40} {1,5}' -f $_.Name, $_.Count }
    if ($Out) { $issues | Export-Csv $Out -NoTypeInformation -Encoding UTF8; "Details saved to $Out" }
  }
}
