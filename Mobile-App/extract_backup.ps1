Add-Type -Assembly System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead('d:\KHIVISION\Mobile-App\lib\screens_backup.zip')

# Create temp directory for extraction
$extractPath = 'd:\KHIVISION\Mobile-App\lib\screens_backup_extracted'
if (Test-Path $extractPath) { Remove-Item $extractPath -Recurse -Force }
New-Item -ItemType Directory -Path $extractPath -Force | Out-Null

[System.IO.Compression.ZipFile]::ExtractToDirectory('d:\KHIVISION\Mobile-App\lib\screens_backup.zip', $extractPath)
$zip.Dispose()
Write-Host "Extracted to $extractPath"
