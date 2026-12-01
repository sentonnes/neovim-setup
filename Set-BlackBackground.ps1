# Set-BlackBackground.ps1
# Sets the desktop background to a solid black fill for the current user.
# Run: powershell -ExecutionPolicy Bypass -File .\Set-BlackBackground.ps1

Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Native {
    [DllImport("user32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    public static extern bool SystemParametersInfo(uint uiAction, uint uiParam, string pvParam, uint fWinIni);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SetSysColors(int cElements, int[] lpaElements, int[] lpaRgbValues);
}
"@

$SPI_SETDESKWALLPAPER = 0x0014
$SPIF_UPDATEINIFILE   = 0x01
$SPIF_SENDCHANGE      = 0x02
$COLOR_DESKTOP        = 1

# Persist solid color = black (R G B)
Set-ItemProperty -Path 'HKCU:\Control Panel\Colors' -Name 'Background' -Value '0 0 0'

# Clear wallpaper image so only the solid color shows
[Native]::SystemParametersInfo($SPI_SETDESKWALLPAPER, 0, '', $SPIF_UPDATEINIFILE -bor $SPIF_SENDCHANGE) | Out-Null

# Apply the color to the live session immediately
[Native]::SetSysColors(1, @($COLOR_DESKTOP), @(0x000000)) | Out-Null

Write-Host 'Desktop background set to solid black.'
