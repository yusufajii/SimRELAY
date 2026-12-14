param([string]$docx, [string]$pdf)
$w = New-Object -ComObject Word.Application
$w.Visible = $false
$w.DisplayAlerts = 0
$d = $w.Documents.Open($docx)
foreach ($t in $d.TablesOfContents) { $t.Update() }
$d.Fields.Update() | Out-Null
$d.Save()
$d.ExportAsFixedFormat($pdf, 17)
$n = $d.ComputeStatistics(2)
$d.Close()
$w.Quit()
Write-Output "pages $n"
