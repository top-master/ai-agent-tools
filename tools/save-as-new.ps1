
# Check if at least one file path is provided as a command-line argument
if ($args.Count -eq 0) {
    Write-Host "Usage: .\save-as-new.cmd <file_path> [more_files...]"
    Exit
}

# Define the new modified date and time: now + 1 second, so make sees each file
# as newer than its already-built object and rebuilds only it.
$newModifiedDate = (Get-Date).AddSeconds(1)

# Set the modified date of every given file
foreach ($file in $args) {
    if (-not (Test-Path $file)) {
        Write-Host "File not found: $file"
        continue
    }
    (Get-Item $file).LastWriteTime = $newModifiedDate
    Write-Host "File modified date has been successfully updated for file: $file"
}
