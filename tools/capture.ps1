# Pəncərənin real şəklini çəkir (3D səhnə ayrıca teksturadır, Flutter-in öz şəklinə düşmür).
#   powershell -ExecutionPolicy Bypass -File tools/capture.ps1 -ProcessName ValveControl -Out shot.png
param([string]$ProcessName = 'ValveControl', [int]$ProcessId = 0, [Parameter(Mandatory)][string]$Out, [switch]$Screen)
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Win {
  [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out Rect r);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out Rect r);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint flags);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint flags);
}
'@
[void][Win]::SetProcessDPIAware()
$p = if ($ProcessId) { Get-Process -Id $ProcessId } else { Get-Process -Name $ProcessName | Where-Object MainWindowHandle -ne 0 | Select-Object -First 1 }
$r = New-Object Win+Rect
if ($Screen) {
  # Pəncərənin ekrandakı əsl görünüşü: bir anlığa hamısının üstünə çıxır.
  [void][Win]::SetWindowPos($p.MainWindowHandle, [IntPtr](-1), 0, 0, 0, 0, 0x43)
  Start-Sleep -Milliseconds 500
  [void][Win]::GetWindowRect($p.MainWindowHandle, [ref]$r)
  $b = New-Object Drawing.Bitmap ($r.Right - $r.Left), ($r.Bottom - $r.Top)
  [Drawing.Graphics]::FromImage($b).CopyFromScreen($r.Left, $r.Top, 0, 0, $b.Size)
  [void][Win]::SetWindowPos($p.MainWindowHandle, [IntPtr](-2), 0, 0, 0, 0, 0x43)
  $b.Save($Out)
  exit 0
}
[void][Win]::GetClientRect($p.MainWindowHandle, [ref]$r)
$b = New-Object Drawing.Bitmap $r.Right, $r.Bottom
$g = [Drawing.Graphics]::FromImage($b)
$dc = $g.GetHdc()
# 3 = PW_CLIENTONLY | PW_RENDERFULLCONTENT
$ok = [Win]::PrintWindow($p.MainWindowHandle, $dc, 3)
$g.ReleaseHdc($dc)
$b.Save($Out)
if (-not $ok) { exit 1 }
