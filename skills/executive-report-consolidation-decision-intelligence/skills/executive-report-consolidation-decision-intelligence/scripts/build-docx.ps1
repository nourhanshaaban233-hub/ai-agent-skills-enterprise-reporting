# build-docx.ps1: convert the generated HTML executive report to .docx with the locally installed Word (COM).
# Usage: powershell -ExecutionPolicy Bypass -File build-docx.ps1 -Html "<path>\report.html" [-Docx "<path>\report.docx"]
# No Python or Node needed. Word must be installed (checked: Word 16.0).
# Charts: table-cell bars (class "bar") go to Word as they are. Word drops inline <svg>, so every <svg>…</svg> diagram
# is rendered to a PNG with headless Edge in a temp folder, swapped in as <img>, and embedded in the .docx.
# The HTML file itself is never changed and nothing is left next to it.
param(
  [Parameter(Mandatory = $true)][string]$Html,
  [string]$Docx
)
$Html = (Resolve-Path $Html).Path
if (-not $Docx) { $Docx = [System.IO.Path]::ChangeExtension($Html, '.docx') }
$tmp = Join-Path $env:TEMP ('erg_docx_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$src = $Html
$raw = [IO.File]::ReadAllText($Html)
if ($raw -match '<svg\b') {
  $edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
  if (-not $edge) { "WARNING: Edge not found; SVG diagrams will be missing from the .docx" }
  $script:n = 0
  $ev = [Text.RegularExpressions.MatchEvaluator]{
    param($m)
    $svg = $m.Value
    $w = 800; $h = 400
    if ($svg -match '<svg[^>]*\bwidth="(\d+)') { $w = [int]$Matches[1] }
    if ($svg -match '<svg[^>]*\bheight="(\d+)') { $h = [int]$Matches[1] }
    if ($svg -notmatch 'xmlns=') { $svg = $svg -replace '^<svg', '<svg xmlns="http://www.w3.org/2000/svg"' }
    $script:n++
    $name = "chart$($script:n)"
    $page = "<!doctype html><html><head><meta charset='utf-8'><style>html,body{margin:0;padding:0;background:#fff;font-family:Arial,sans-serif}</style></head><body>$svg</body></html>"
    [IO.File]::WriteAllText((Join-Path $tmp "$name.html"), $page, [Text.Encoding]::UTF8)
    if ($edge) {
      $url = 'file:///' + ((Join-Path $tmp "$name.html") -replace '\\', '/')
      Start-Process -FilePath $edge -ArgumentList @('--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=2', "--window-size=$w,$h", "--screenshot=$(Join-Path $tmp "$name.png")", $url) -Wait -WindowStyle Hidden
    }
    "<img src=""$name.png"" width=""$w"" height=""$h"" alt=""$name"">"
  }
  $out = [regex]::Replace($raw, '(?s)<svg\b.*?</svg>', $ev)
  $src = Join-Path $tmp 'report.html'
  [IO.File]::WriteAllText($src, $out, [Text.Encoding]::UTF8)
}
$word = $null
try {
  $word = New-Object -ComObject Word.Application
  $word.Visible = $false
  $word.DisplayAlerts = 0
  $doc = $word.Documents.Open($src, $false, $true)   # ConfirmConversions=false, ReadOnly=true
  # A4 portrait; tables fit the page width (AutoFitWindow below), SVG diagram images are scaled to the text width
  $doc.PageSetup.Orientation = 0
  $doc.PageSetup.PaperSize = 7   # wdPaperA4
  $doc.PageSetup.TopMargin = 50; $doc.PageSetup.BottomMargin = 50; $doc.PageSetup.LeftMargin = 45; $doc.PageSetup.RightMargin = 45
  $textWidth = $doc.PageSetup.PageWidth - $doc.PageSetup.LeftMargin - $doc.PageSetup.RightMargin
  foreach ($t in $doc.Tables) { if ($t.Title -ne 'bar') { $t.AutoFitBehavior(2) } }  # wdAutoFitWindow; bar charts keep their widths
  # Embed the diagram images instead of linking to the temp folder
  foreach ($s in @($doc.InlineShapes)) { if ($s.LinkFormat) { $s.LinkFormat.SavePictureWithDocument = $true; $s.LinkFormat.BreakLink() } }
  foreach ($s in @($doc.InlineShapes)) { if ($s.Width -gt $textWidth) { $s.LockAspectRatio = -1; $s.Width = $textWidth } }
  $doc.SaveAs2([ref]$Docx, [ref]16)                    # 16 = wdFormatDocumentDefault (.docx)
  $doc.Close([ref]0)
  "Saved: $Docx" + $(if ($script:n) { " ($($script:n) diagram(s) embedded)" } else { '' })
} catch {
  "ERROR: $($_.Exception.Message)"
  exit 1
} finally {
  if ($word) { $word.Quit(); [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
