<#
  Weekly update per project (Azure epic) for Project Hub.

  Reads the week's work in Azure DevOps (read-only) and writes, for every epic that had activity:
    - what was done (tasks closed, milestones reached), with who and the hours logged that week
    - what is in progress, what is delayed, and what is planned for next week
  Output (Documents\AzureDevOps-EA-weekly):
    weekly-update-<from>.md    preview to show the user
    weekly-update-<from>.json  the updates to post to Project Hub (one per epic that has a Project Hub project)
  Posting is a separate, approved step: scripts/dv-post-weekly-updates.js in a signed-in Project Hub (Dataverse) tab.

  powershell -ExecutionPolicy Bypass -File weekly_update.ps1 [-From 2026-12-06] [-To 2026-12-10] [-Epic 66971,71753]
  Default: the current week, Sunday to Thursday.
#>
param(
  [string]$From, [string]$To, [string]$Epic,   # -Epic "66971,71753"
  [string]$Server = 'http://your-ado-server/DefaultCollection',
  [string]$Project = 'Enterprise Architecture'
)
$ErrorActionPreference = 'Stop'
$ProjUrl = "$Server/" + [uri]::EscapeDataString($Project)
$WI = "$ProjUrl/_workitems/edit"
function Invoke-Ado([string]$Method, [string]$Url, $Body) {
  $req = @{ Uri = $Url; Method = $Method; UseDefaultCredentials = $true; TimeoutSec = 120 }
  if ($null -ne $Body) { $req.Body = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Body -Depth 8 -Compress)); $req.ContentType = 'application/json' }
  Invoke-RestMethod @req
}
function Limit($items, [int]$n, [scriptblock]$fmt) { @($items | Select-Object -First $n | ForEach-Object $fmt) + @(if (@($items).Count -gt $n) { "- ... and $(@($items).Count - $n) more" }) }
function D($v) { if ($v) { ([datetime]$v).ToLocalTime().Date } }
function Format-Hours($n) { "$([Math]::Round([double]$n, 2))" }

$today = (Get-Date).Date
$f0 = if ($From) { ([datetime]$From).Date } else { $today.AddDays(-[int]$today.DayOfWeek) }
$t0 = if ($To) { ([datetime]$To).Date } else { $f0.AddDays(4) }
$nf = $f0.AddDays(7); $nt = $t0.AddDays(7)
$map = (Get-Content (Join-Path $PSScriptRoot '..\references\hub-projects.json') -Raw -Encoding UTF8 | ConvertFrom-Json).projects

# ---- work items: tasks and milestones touched in the week, plus open tasks due next week
$fs = $f0.ToString('yyyy-MM-dd'); $ns = $nf.ToString('yyyy-MM-dd'); $ne = $nt.ToString('yyyy-MM-dd')
$q = @{ query = "Select [System.Id] From WorkItems Where [System.TeamProject] = '$Project' And [System.WorkItemType] In ('Task', 'Product Backlog Item') And [System.State] <> 'Removed' And ([System.ChangedDate] >= '$fs' Or ([Microsoft.VSTS.Scheduling.DueDate] >= '$ns' And [Microsoft.VSTS.Scheduling.DueDate] <= '$ne'))" }
$ids = @((Invoke-Ado POST "$ProjUrl/_apis/wit/wiql?api-version=5.0" $q).workItems.id)
$fields = 'System.Id', 'System.WorkItemType', 'System.Title', 'System.State', 'System.AssignedTo', 'System.Parent', 'Microsoft.VSTS.Common.ClosedDate', 'Microsoft.VSTS.Common.Activity',
  'Microsoft.VSTS.Scheduling.DueDate', 'Custom.PlannedEndDate', 'Microsoft.VSTS.Scheduling.CompletedWork', 'Microsoft.VSTS.Scheduling.OriginalEstimate', 'System.ChangedDate', 'Custom.QualityOfWork', 'Custom.DocumentationWikiLink'
$cache = @{}
function Get-Batch([int[]]$list, $flds) {
  $need = @($list | Where-Object { $_ -and -not $cache.ContainsKey([int]$_) } | Select-Object -Unique)
  for ($i = 0; $i -lt $need.Count; $i += 200) {
    $b = @{ ids = @($need[$i..([Math]::Min($i + 199, $need.Count - 1))]); fields = $flds; errorPolicy = 'omit' }
    foreach ($w in (Invoke-Ado POST "$Server/_apis/wit/workitemsbatch?api-version=5.0" $b).value) { if ($w) { $cache[[int]$w.id] = $w } }
  }
}
Get-Batch $ids $fields
# walk up to the epic (task -> milestone -> phase -> epic)
for ($lvl = 0; $lvl -lt 3; $lvl++) { Get-Batch @($cache.Values | ForEach-Object { $_.fields.'System.Parent' }) @('System.Id', 'System.WorkItemType', 'System.Title', 'System.Parent', 'System.State') }
function EpicOf($w) { $x = $w; for ($k = 0; $k -lt 4 -and $x; $k++) { if ($x.fields.'System.WorkItemType' -eq 'Epic') { return $x }; $p = $x.fields.'System.Parent'; $x = if ($p) { $cache[[int]$p] } }; $null }

# ---- hours logged in the week (Completed Work history of the tasks changed in the week)
$hrs = @{}
foreach ($id in $ids) { $w = $cache[[int]$id]; if (-not $w -or $w.fields.'System.WorkItemType' -ne 'Task' -or (D $w.fields.'System.ChangedDate') -lt $f0) { continue }
  foreach ($u in (Invoke-Ado GET "$Server/_apis/wit/workItems/$id/updates?api-version=5.0").value) {
    $cw = $u.fields.'Microsoft.VSTS.Scheduling.CompletedWork'; if (-not $cw) { continue }
    $delta = [double]$cw.newValue - [double]$cw.oldValue; if ($delta -eq 0) { continue }
    $hist = [string]$u.fields.'System.History'.newValue
    $day = if ($hist -match '\[hours-log\]\s*(\d{4}-\d{2}-\d{2})') { [datetime]$Matches[1] } else { D $u.fields.'System.ChangedDate'.newValue }
    if ($day -ge $f0 -and $day -le $t0) { $hrs[[int]$id] = [double]$hrs[[int]$id] + $delta } } }

# ---- group by epic
$rows = foreach ($w in @($ids | ForEach-Object { $cache[[int]$_] } | Where-Object { $_ })) { $e = EpicOf $w; if ($e) { [pscustomobject]@{ w = $w; f = $w.fields; e = $e } } }
if ($Epic) { $want = @($Epic -split '[,; ]+' | Where-Object { $_ } | ForEach-Object { [int]$_ }); $rows = @($rows | Where-Object { [int]$_.e.id -in $want }) }
$out = @(); $md = @("# Weekly update - $($f0.ToString('d MMM')) to $($t0.ToString('d MMM yyyy'))", '', "Built $((Get-Date).ToString('d MMM yyyy HH:mm')) from Azure DevOps. One update per project (epic). Nothing is posted until you approve.", '')
foreach ($g in ($rows | Group-Object { $_.e.id } | Sort-Object { $_.Group[0].e.fields.'System.Title' })) {
  $e = $g.Group[0].e; $eid = [string]$e.id; $hub = $map.$eid
  $tasks = @($g.Group | Where-Object { $_.f.'System.WorkItemType' -eq 'Task' })
  $done = @($tasks | Where-Object { $_.f.'System.State' -eq 'Done' -and (D $_.f.'Microsoft.VSTS.Common.ClosedDate') -ge $f0 -and (D $_.f.'Microsoft.VSTS.Common.ClosedDate') -le $t0 })
  $miles = @($g.Group | Where-Object { $_.f.'System.WorkItemType' -eq 'Product Backlog Item' -and $_.f.'System.State' -eq 'Done' -and (D $_.f.'Microsoft.VSTS.Common.ClosedDate') -ge $f0 -and (D $_.f.'Microsoft.VSTS.Common.ClosedDate') -le $t0 })
  $prog = @($tasks | Where-Object { $_.f.'System.State' -in 'In Progress', 'Committed' })
  $late = @($tasks | Where-Object { $_.f.'System.State' -ne 'Done' -and (D $_.f.'Microsoft.VSTS.Scheduling.DueDate') -and (D $_.f.'Microsoft.VSTS.Scheduling.DueDate') -le $t0 -and (D $_.f.'Microsoft.VSTS.Scheduling.DueDate') -lt $today })
  $next = @($tasks | Where-Object { $_.f.'System.State' -ne 'Done' -and (D $_.f.'Microsoft.VSTS.Scheduling.DueDate') -ge $nf -and (D $_.f.'Microsoft.VSTS.Scheduling.DueDate') -le $nt })
  $wh = @($tasks | Where-Object { $hrs[[int]$_.w.id] })
  if (-not ($done.Count + $miles.Count + $prog.Count + $wh.Count + $late.Count + $next.Count)) { continue }
  $byP = $wh | Group-Object { $_.f.'System.AssignedTo'.displayName } | ForEach-Object { "$($_.Name) $(Format-Hours (($_.Group | ForEach-Object { $hrs[[int]$_.w.id] }) | Measure-Object -Sum).Sum) h" }
  $total = ($wh | ForEach-Object { $hrs[[int]$_.w.id] } | Measure-Object -Sum).Sum
  $who = { param($x) $x.f.'System.AssignedTo'.displayName -replace '^(\S+\s+\S+).*$', '$1' }
  # Project Hub house style (as in the IT / DT project updates): status line first, then numbered sections per milestone
  # with outcomes, what is in progress and what is late; Next MVP = next steps; no hours.
  $msTitle = { param($x) $p = $x.f.'System.Parent'; if ($p -and $cache[[int]$p]) { $cache[[int]$p].fields.'System.Title' } else { 'Other work' } }
  $short = { param($x) ($x.f.'System.Title' -replace '\s*\((\d{1,2} [A-Z][a-z]{2}|daily)\)\s*$', '').Trim() }
  $join = { param($set, [int]$n) $all = @($set | ForEach-Object { & $short $_ } | Select-Object -Unique); $s = @($all | Select-Object -First $n) -join '; '; if ($all.Count -gt $n) { $s += "; and $($all.Count - $n) more" }; $s }
  $status = if ($late) { "Status: Delayed - $($late.Count) task(s) past their due date" } else { 'Status: On track' }
  $lines = @($status)
  if ($miles) { $lines += "Milestones reached: " + (& $join $miles 6) }
  $k = 0
  foreach ($mg in (@($done) + @($prog) + @($late) | Group-Object { & $msTitle $_ } | Sort-Object Count -Descending | Select-Object -First 8)) {
    $k++; $lines += ''; $lines += "$k. $($mg.Name):"
    $d = @($mg.Group | Where-Object { $_ -in $done }); $pg = @($mg.Group | Where-Object { $_ -in $prog }); $lt = @($mg.Group | Where-Object { $_ -in $late })
    $ppl = @($mg.Group | ForEach-Object { & $who $_ } | Sort-Object -Unique)
    if ($d) { $lines += "- Done: " + (& $join $d 6) + '.' }
    if ($pg) { $lines += "- In progress: " + (& $join $pg 4) + '.' }
    if ($lt) { $lines += "- Late: " + (($lt | Select-Object -First 4 | ForEach-Object { "$(& $short $_) (due $((D $_.f.'Microsoft.VSTS.Scheduling.DueDate').ToString('d MMM')))" }) -join '; ') + '.' }
    if ($ppl) { $lines += "- Team: " + ($ppl -join ', ') + '.' }
  }
  $restG = @(@($done) + @($prog) + @($late) | Group-Object { & $msTitle $_ }).Count - 8
  if ($restG -gt 0) { $lines += ''; $lines += "Also worked on $restG more milestone(s)." }
  $nx = if ($next) { $next } else { @($prog) + @($late) }
  $nextTxt = if ($nx) { $i = 0; (($nx | Group-Object { & $msTitle $_ } | Select-Object -First 6 | ForEach-Object { $i++; "$i. $($_.Name): " + (& $join $_.Group 4) + $(if ($next) { " (due by $((($_.Group | ForEach-Object { D $_.f.'Microsoft.VSTS.Scheduling.DueDate' } | Sort-Object | Select-Object -Last 1)).ToString('d MMM')))" } else { ' (continue)' }) }) -join "`n") } else { '' }
  $deadline = @($next | ForEach-Object { D $_.f.'Microsoft.VSTS.Scheduling.DueDate' } | Sort-Object | Select-Object -Last 1)
  $codeOrName = if ($hub) { $hub.code } else { $e.fields.'System.Title' }
  $title = "$codeOrName · $($e.fields.'System.Title') - Weekly update | $($f0.ToString('dd-MMM')) to $($t0.ToString('dd-MMM-yyyy'))"
  $out += [pscustomobject]@{ epic = [int]$eid; epic_title = $e.fields.'System.Title'; code = $(if ($hub) { $hub.code } else { $null }); project = $(if ($hub) { $hub.project } else { $null })
    title = $title; date = $t0.ToString('yyyy-MM-dd'); details = $(($lines -join "`n") | ForEach-Object { if ($_.Length -gt 3900) { $_.Substring(0, 3890) + "`n..." } else { $_ } }); next = $nextTxt; deadline = $(if ($deadline) { $deadline[0].ToString('yyyy-MM-dd') } else { $null })
    link = "$WI/$eid"; done = $done.Count; hours = [double](Format-Hours $total) }
  $md += "## $($e.fields.'System.Title') - $(if ($hub) { "$($hub.code)" } else { 'NOT IN PROJECT HUB (will not be posted)' })"
  $md += "Title: $title"; $md += ''; $md += $lines; if ($nextTxt) { $md += ''; $md += 'Next MVP:'; $md += $nextTxt }; $md += ''
}
$dir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'AzureDevOps-EA-weekly'; New-Item -ItemType Directory -Force $dir | Out-Null
$stem = Join-Path $dir "weekly-update-$($f0.ToString('yyyy-MM-dd'))"
$md -join "`n" | Out-File -Encoding utf8 "$stem.md"
ConvertTo-Json -InputObject @($out | Where-Object { $_.project }) -Depth 4 | Out-File -Encoding utf8 "$stem.json"
"Projects with activity: $($out.Count) ($(@($out | Where-Object project).Count) linked to Project Hub, $(@($out | Where-Object { -not $_.project }).Count) not in Project Hub)"
$out | ForEach-Object { '  {0,-48} {1,-9} done {2,3}  hours {3,6}' -f $_.epic_title.Substring(0, [Math]::Min(48, $_.epic_title.Length)), $(if ($_.code) { $_.code } else { '-' }), $_.done, $_.hours }
"Preview: $stem.md"
"To post: $stem.json (after approval)"
