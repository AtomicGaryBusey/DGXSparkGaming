<#
Survey-PrismDialog.ps1 — prove which registry flag each option of the "Arm emulation
settings" dialog writes, by driving the real dialog and reading the registry back.

WHY THIS EXISTS
  Microsoft documents what each Prism emulation setting does, but not the registry name it
  is stored under. tools/win/Set-PrismFlags.ps1 writes those names directly, so a wrong
  name<->option mapping would silently A/B the wrong setting. On 2026-12-01 two names could not
  be told apart from their spelling alone (INTERNALSELFMODRESTRICTED / FASTSELFMODDISABLED).
  This answers the question from the dialog itself, in about two minutes, with no human clicks.
  Re-run it after every Windows update: a new build can add or rename flags.

WHAT IT DOES (and does NOT do)
  - Works ONLY on throwaway COPIES of the two exes you pass, in a folder next to this script's
    run directory (-WorkDir, default %TEMP%\prism-dialog-survey). It never touches the originals.
  - Per round: SHObjectProperties opens the copy's Properties on the Compatibility page,
    "Change emulation settings" is pressed, EXACTLY ONE option is set, then OK and OK. The
    script reads HKCU\...\AppCompatFlags\Layers for that copy and deletes the value again.
    Rounds: a no-change baseline, "Use advanced settings" alone, every checkbox, every non-default
    "Emulation settings group" item, and every multi-core item.
  - Drives the desktop with Win32 messages (BM_CLICK, CB_SETCURSEL + CBN_SELCHANGE). Windows open
    and close on screen for ~2 minutes. Do not click in them while it runs.
  - Registry access is via .NET RegistryKey, never Get-/Remove-ItemProperty, whose -Name is a
    wildcard pattern (see Set-PrismFlags.ps1).
  - Leaves nothing behind: it ends by counting the values still under the work folder (expect 0).

USAGE
  pwsh -NoProfile -STA -File tools\win\Survey-PrismDialog.ps1 -X86Exe <any 32-bit PE> -X64Exe <any 64-bit PE> > survey.tsv
  Output: TSV  arch, option, registry-after-dialog-OK, registry-after-Properties-OK
  (stderr: the dialog's checkbox ids/labels and combo items, for the record).

MEASURED 2026-12-01, Windows 11 26H1 build 28000.3620: all 15 ARM64* names map one-to-one to
  dialog options. The dialog's own OK writes nothing; only the Properties OK applies.
  evidence/2026-12-01-rtx-spark-day1/prism-dialog-survey.tsv
#>
param(
  [Parameter(Mandatory = $true)] [string]$X86Exe,
  [Parameter(Mandatory = $true)] [string]$X64Exe,
  [string]$WorkDir = (Join-Path $env:TEMP 'prism-dialog-survey')
)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class W {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("shell32.dll", CharSet=CharSet.Unicode)] public static extern bool SHObjectProperties(IntPtr hwnd, uint type, string obj, string page);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EnumProc f, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern int GetDlgCtrlID(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, uint cmd);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, StringBuilder l);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  public static string Text(IntPtr h){ var s=new StringBuilder(512); GetWindowText(h,s,512); return s.ToString(); }
  public static string Cls(IntPtr h){ var s=new StringBuilder(256); GetClassName(h,s,256); return s.ToString(); }
  public static List<IntPtr> Tops(){ var r=new List<IntPtr>(); EnumWindows((h,l)=>{ r.Add(h); return true; }, IntPtr.Zero); return r; }
  public static List<IntPtr> Kids(IntPtr p){ var r=new List<IntPtr>(); EnumChildWindows(p,(h,l)=>{ r.Add(h); return true; }, IntPtr.Zero); return r; }
}
'@
$BM_GETCHECK=0xF0; $BM_CLICK=0xF5; $WM_CLOSE=0x10; $WM_COMMAND=0x111; $GW_OWNER=4
$CB_GETCOUNT=0x146; $CB_GETLBTEXT=0x148; $CB_SETCURSEL=0x14E; $CB_GETCURSEL=0x147; $CBN_SELCHANGE=1
$sub = 'Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
function RegGet($n){ $k=[Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($sub); try { $k.GetValue($n,'') } finally { $k.Dispose() } }
function RegDel($n){ $k=[Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($sub,$true); try { $k.DeleteValue($n,$false) } finally { $k.Dispose() } }
function Log($m){ [Console]::Error.WriteLine($m) }

function Find-Top([scriptblock]$pred, [int]$ms = 15000) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($sw.ElapsedMilliseconds -lt $ms) {
    foreach ($h in [W]::Tops()) { if ([W]::IsWindowVisible($h) -and (& $pred $h)) { return $h } }
    Start-Sleep -Milliseconds 150
  }
  return [IntPtr]::Zero
}
function Ctl([IntPtr]$top, [int]$id) { [W]::Kids($top) | Where-Object { [W]::GetDlgCtrlID($_) -eq $id } | Select-Object -First 1 }
function Wait-Gone([IntPtr]$h, [int]$ms = 8000) { $sw=[Diagnostics.Stopwatch]::StartNew(); while ([W]::IsWindow($h) -and $sw.ElapsedMilliseconds -lt $ms) { Start-Sleep -Milliseconds 100 }; -not [W]::IsWindow($h) }
function Click([IntPtr]$h) { [void][W]::PostMessage($h, $BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero); Start-Sleep -Milliseconds 300 }
function Checked([IntPtr]$h) { [int][W]::SendMessage($h, $BM_GETCHECK, [IntPtr]::Zero, [IntPtr]::Zero) }
function Combo-Items([IntPtr]$cb) {
  $n = [int][W]::SendMessage($cb, $CB_GETCOUNT, [IntPtr]::Zero, [IntPtr]::Zero)
  0..($n-1) | ForEach-Object { $sb = New-Object Text.StringBuilder 256; [void][W]::SendMessage($cb, $CB_GETLBTEXT, [IntPtr]$_, $sb); $sb.ToString() }
}
function Combo-Select([IntPtr]$dlg, [IntPtr]$cb, [int]$i) {
  [void][W]::SendMessage($cb, $CB_SETCURSEL, [IntPtr]$i, [IntPtr]::Zero)
  $wp = ([int]$CBN_SELCHANGE -shl 16) -bor [W]::GetDlgCtrlID($cb)
  [void][W]::SendMessage($dlg, $WM_COMMAND, [IntPtr]$wp, $cb)   # tell the dialog, as a user pick would
  Start-Sleep -Milliseconds 300
}

# Open Properties (Compatibility page) + the emulation dialog for $exe. Returns @($props, $dlg).
function Open-Dialog([string]$exe) {
  $leaf = [IO.Path]::GetFileNameWithoutExtension($exe)
  [void][W]::SHObjectProperties([IntPtr]::Zero, 2, $exe, 'Compatibility')
  $props = Find-Top { param($h) [W]::Text($h) -eq "$leaf Properties" }
  if ($props -eq [IntPtr]::Zero) { throw "Properties for $leaf did not appear" }
  Start-Sleep -Milliseconds 400
  Click (Ctl $props 5017)
  $dlg = Find-Top { param($h) [W]::GetWindow($h, $GW_OWNER) -eq $props -and [W]::Text($h) -like 'Arm emulation settings*' }
  if ($dlg -eq [IntPtr]::Zero) { [void][W]::PostMessage($props,$WM_CLOSE,[IntPtr]::Zero,[IntPtr]::Zero); throw 'emulation dialog did not appear' }
  return @($props, $dlg)
}
# OK the dialog (5029), then OK the Properties sheet (1) so the page applies. Returns registry data.
function Commit([IntPtr]$props, [IntPtr]$dlg, [string]$exe) {
  Click (Ctl $dlg 5029)
  if (-not (Wait-Gone $dlg)) { throw 'emulation dialog did not close on OK' }
  $afterDlg = RegGet $exe
  Click (Ctl $props 1)
  if (-not (Wait-Gone $props)) { throw 'Properties did not close on OK' }
  Start-Sleep -Milliseconds 300
  return @($afterDlg, (RegGet $exe))
}
function Abort([IntPtr]$props, [IntPtr]$dlg) {
  if ([W]::IsWindow($dlg)) { Click (Ctl $dlg 5030); [void](Wait-Gone $dlg) }
  if ([W]::IsWindow($props)) { Click (Ctl $props 2); [void](Wait-Gone $props) }
}

if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') { throw 'run with pwsh -STA (the Properties sheet needs an STA thread)' }
foreach ($f in $X86Exe, $X64Exe) { if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw "no such file: $f" } }
$d = $WorkDir; New-Item -ItemType Directory -Force $d | Out-Null
$copies = [ordered]@{
  'x86' = @{ Src = $X86Exe; Exe = (Join-Path $d 'surveyx86.exe') }
  'x64' = @{ Src = $X64Exe; Exe = (Join-Path $d 'surveyx64.exe') }
}
"arch`toption`tafter_dialog_ok`tafter_properties_ok"
foreach ($arch in $copies.Keys) {
  $exe = $copies[$arch].Exe; Copy-Item $copies[$arch].Src $exe -Force; RegDel $exe

  # Discover this arch's rounds from the live dialog: every visible enabled-or-advanced checkbox
  # (except the group toggles) and every combo item except the default (index 0).
  $p, $g = Open-Dialog $exe
  $boxes = [W]::Kids($g) | Where-Object { [W]::Cls($_) -eq 'Button' -and [W]::IsWindowVisible($_) } |
    ForEach-Object { [pscustomobject]@{ Id = [W]::GetDlgCtrlID($_); Label = [W]::Text($_) } } |
    Where-Object { $_.Id -notin 5020, 5026, 5027, 5029, 5030 }
  $groupItems = Combo-Items (Ctl $g 5019)
  Click (Ctl $g 5020)   # enable advanced so the multi-core combo can be read
  $mcItems = Combo-Items (Ctl $g 5021)
  Abort $p $g
  Log "[$arch] checkboxes: $(($boxes | ForEach-Object { "$($_.Id)=$($_.Label)" }) -join '; ')"
  Log "[$arch] group combo: $($groupItems -join ' | ')"
  Log "[$arch] multi-core combo: $($mcItems -join ' | ')"
  if ((RegGet $exe) -ne '') { throw "discovery pass wrote to the registry: '$(RegGet $exe)'" }

  # Baseline: open + OK + OK with nothing changed.
  $p, $g = Open-Dialog $exe; $r = Commit $p $g $exe
  "$arch`t(nothing changed)`t$($r[0])`t$($r[1])"; RegDel $exe

  # "Use advanced settings" on its own.
  $p, $g = Open-Dialog $exe; Click (Ctl $g 5020); $r = Commit $p $g $exe
  "$arch`t[advanced on, nothing else]`t$($r[0])`t$($r[1])"; RegDel $exe

  foreach ($b in $boxes) {
    $p, $g = Open-Dialog $exe
    $h = Ctl $g $b.Id
    if (-not [W]::IsWindowEnabled($h)) { Click (Ctl $g 5020) }      # advanced-only option
    if (-not [W]::IsWindowEnabled($h)) { Abort $p $g; "$arch`t$($b.Label)`tDISABLED`t"; continue }
    Click $h
    if ((Checked $h) -ne 1) { Abort $p $g; "$arch`t$($b.Label)`tDID-NOT-CHECK`t"; continue }
    $r = Commit $p $g $exe
    "$arch`t$($b.Label)`t$($r[0])`t$($r[1])"; RegDel $exe
  }
  for ($i = 1; $i -lt $groupItems.Count; $i++) {
    $p, $g = Open-Dialog $exe; Combo-Select $g (Ctl $g 5019) $i; $r = Commit $p $g $exe
    "$arch`tgroup = $($groupItems[$i])`t$($r[0])`t$($r[1])"; RegDel $exe
  }
  for ($i = 0; $i -lt $mcItems.Count; $i++) {
    $p, $g = Open-Dialog $exe; Click (Ctl $g 5020); Combo-Select $g (Ctl $g 5021) $i; $r = Commit $p $g $exe
    "$arch`tadvanced + multi-core = $($mcItems[$i])`t$($r[0])`t$($r[1])"; RegDel $exe
  }
  RegDel $exe
}
Log "leftover survey values: $((([Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($sub)).GetValueNames() | Where-Object { $_ -like "$d\*" }).Count)"
