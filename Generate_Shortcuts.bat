@echo off
set "SELF=%~f0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$m='::#PS_'+'START#'; Invoke-Expression ((Get-Content -LiteralPath $env:SELF -Raw) -split $m, 2)[1]"
exit /b
::#PS_START#
$ErrorActionPreference = 'Stop'
$Host.UI.RawUI.WindowTitle = 'Local Shortcut Generator'

try {
    $folderPath = [System.IO.Path]::GetDirectoryName($env:SELF)
    $wscriptExe = [System.IO.Path]::Combine($env:SystemRoot, 'System32\wscript.exe')

    # Scan ONLY the folder where this .bat lives
    $vbsFiles = @([System.IO.Directory]::GetFiles($folderPath, '*.vbs'))
    if ($vbsFiles.Count -eq 0) {
        throw "No .vbs file found in '$folderPath'. Put Generate_Shortcuts.bat directly side-by-side with your .vbs file."
    }

    $icoFiles = @([System.IO.Directory]::GetFiles($folderPath, '*.ico'))
    $ws = New-Object -ComObject WScript.Shell
    $created = 0

    foreach ($vbsFull in $vbsFiles) {
        $baseName = [System.IO.Path]::GetFileNameWithoutExtension($vbsFull)
        $lnkPath = [System.IO.Path]::Combine($folderPath, "$baseName.lnk")

        $sc = $ws.CreateShortcut($lnkPath)
        $sc.TargetPath = $wscriptExe
        $sc.Arguments = "`"$vbsFull`""
        $sc.WorkingDirectory = $folderPath
        $sc.WindowStyle = 7

        # Use a local .ico if present in the folder, otherwise clean built-in Windows icons
        if ($icoFiles.Count -gt 0) {
            $sc.IconLocation = "$($icoFiles[0]),0"
        } elseif ($baseName -match 'Off_?Screen|Monitor') {
            $sc.IconLocation = "$env:SystemRoot\System32\shell32.dll,27"
        } elseif ($baseName -match 'SSD|Disk|Drive') {
            $sc.IconLocation = "$env:SystemRoot\System32\shell32.dll,8"
        }

        $sc.Save()
        $created++
        Write-Host "[OK] Created: $baseName.lnk (inside this folder)" -ForegroundColor Green
        Write-Host "     Target   : $wscriptExe `"$vbsFull`"" -ForegroundColor Gray
        Write-Host "     Start in : $folderPath" -ForegroundColor Gray
    }

    Write-Host ''
    Write-Host "Done! Cut or move the .lnk file(s) wherever you want." -ForegroundColor Cyan
    Write-Host 'Closing in 3 seconds...' -ForegroundColor DarkGray
    Start-Sleep -Seconds 3
} catch {
    Write-Host ''
    Write-Host '[ERROR] Shortcut generation failed:' -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host ''
    Read-Host 'Press Enter to close'
}