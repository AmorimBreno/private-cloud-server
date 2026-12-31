# Abre o app já compilado, troca de seção pelo mouse e guarda fotos e números.
param([string]$Exe, [string]$Saida, [string]$Argumentos = '', [string[]]$Cliques = @(), [int]$Segundos = 12)
New-Item -ItemType Directory -Force $Saida | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public class J {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Rr, B; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, int d, UIntPtr e);
}
"@
function Foto($nome) {
  $t = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $b = New-Object System.Drawing.Bitmap $t.Width, $t.Height
  $g = [System.Drawing.Graphics]::FromImage($b)
  $g.CopyFromScreen(0, 0, 0, 0, $b.Size)
  $b.Save("$Saida/$nome.png"); $g.Dispose(); $b.Dispose()
}
$extra = if ($Argumentos) { @{ ArgumentList = $Argumentos } } else { @{} }
$p = Start-Process $Exe -PassThru @extra -RedirectStandardError "$Saida/erros.txt" -RedirectStandardOutput "$Saida/saida.txt"
Start-Sleep $Segundos
$p.Refresh()
if ($p.HasExited) { Write-Error "O app fechou sozinho: $($p.ExitCode)"; exit 1 }
if ($p.MainWindowHandle -eq 0) { Foto 'sem-janela'; Write-Error 'O app não abriu janela'; exit 1 }
$r = New-Object J+R
[J]::GetWindowRect($p.MainWindowHandle, [ref]$r) | Out-Null
"janela: $($r.L),$($r.T) $($r.Rr - $r.L)x$($r.B - $r.T)" | Tee-Object "$Saida/numeros.txt"
[J]::SetForegroundWindow($p.MainWindowHandle) | Out-Null
Foto '0-abertura'
$cpu0 = $p.TotalProcessorTime.TotalMilliseconds; Start-Sleep 5; $p.Refresh()
"parado: cpu $([math]::Round(($p.TotalProcessorTime.TotalMilliseconds - $cpu0) / 50, 2))% de um nucleo, memoria $([math]::Round($p.PrivateMemorySize64 / 1MB)) MB privada, $([math]::Round($p.WorkingSet64 / 1MB)) MB em uso" | Tee-Object -Append "$Saida/numeros.txt"
$i = 1
# Cada clique: 'nome,x,y' a partir do canto da janela, em pixels.
foreach ($c in $Cliques) {
  $nome, $x, $y = $c -split ','
  [J]::SetCursorPos($r.L + [int]$x, $r.T + [int]$y) | Out-Null; Start-Sleep -Milliseconds 300
  [J]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); [J]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep 4; Foto "$i-$nome"; $i++
}
$p.Refresh()
if ($p.HasExited) { Write-Error 'O app fechou durante a troca de seções'; exit 1 }
"depois: memoria $([math]::Round($p.PrivateMemorySize64 / 1MB)) MB privada, $([math]::Round($p.WorkingSet64 / 1MB)) MB em uso" | Tee-Object -Append "$Saida/numeros.txt"
$p.CloseMainWindow() | Out-Null; Start-Sleep 3
if (-not $p.HasExited) { 'nao fechou em 3 s' | Tee-Object -Append "$Saida/numeros.txt"; $p.Kill() }

# As fotos também saem reduzidas no registro, para quem só tem acesso a ele.
$jpg = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq 'image/jpeg'
$q = New-Object System.Drawing.Imaging.EncoderParameters 1
$q.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality), 70L
foreach ($f in Get-ChildItem "$Saida/*.png") {
  $a = [System.Drawing.Image]::FromFile($f.FullName); $m = New-Object System.IO.MemoryStream
  $a.Save($m, $jpg, $q); $a.Dispose()
  Write-Output "FOTO $(Split-Path $Saida -Leaf)-$($f.BaseName) $([Convert]::ToBase64String($m.ToArray()))"
}
