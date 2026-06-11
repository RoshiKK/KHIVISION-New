Add-Type -Assembly System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead('d:\KHIVISION\Mobile-App\lib\screens_backup.zip')
foreach($e in $zip.Entries) { Write-Host "$($e.FullName) $($e.Length)" }
$zip.Dispose()
