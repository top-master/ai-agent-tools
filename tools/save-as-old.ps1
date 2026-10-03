
# Check if a file path is provided as a command-line argument
if ($args.Count -eq 0) {
    Write-Host "Usage: .\save-as-old.cmd <file_path>"
    Exit
}

# Get the file path from the first command-line argument
$file = $args[0]

# Check if the file exists
if (-not (Test-Path $file)) {
    Write-Host "File not found: $file"
    Exit
}

# Define the new modified date and time
$newModifiedDate = Get-Date "2001-01-01 01:00:00 AM"

# Set the modified date of the file
(Get-Item $file).LastWriteTime = $newModifiedDate

# Optionally, you can display a message indicating that the operation was successful
Write-Host "File modified date has been successfully updated for file: $file"
