# CS2 FPS Optimizasyon Aracı
# Tek tuşla: sistemi tarar, FPS düşüşü ve drop'a yol açan Windows / CS2 ayarlarını düzeltir.
# Her değişiklik Masaüstü\CS2_FPS\yedek.json dosyasına yedeklenir; GERI_AL.bat hepsini eski haline döndürür.
# Programları kapatmaz, sürücü kurmaz, BIOS'a dokunmaz, internetten bir şey indirmez.
param(
  [ValidateSet('tektus', 'tara', 'geri')][string]$Mod = 'tektus',
  [switch]$Deneme,   # hiçbir şeyi değiştirmez, sadece ne yapacağını yazar (test için)
  [switch]$Acma,     # raporu tarayıcıda açma
  [string]$Cikti = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'CS2_FPS')
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$Surum = '1.0'
[void](New-Item -ItemType Directory -Force -Path $Cikti)
$YedekDosya = Join-Path $Cikti 'yedek.json'
$Log = Join-Path $Cikti 'islemler.txt'
$Admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$Bulgular = New-Object System.Collections.ArrayList
$Yapilanlar = New-Object System.Collections.ArrayList
$Elle = New-Object System.Collections.ArrayList
$Sis = @{ Video = @() }
$YenidenBaslat = $false

$PlanDengeli = '381b4222-f694-41f0-9685-ff5bb260df2e'
$PlanYuksek = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$PlanNihai = 'e9a42b02-d5df-448d-aa00-03f14749eb61'
$PlanTasarruf = 'a1841308-3541-4fab-bc81-f71556f20b4a'
$PlanBizim = '3c9e2f7a-5b1d-4e8c-a6f2-cf20fe5f0001'   # bu aracın oluşturduğu "Yüksek performans" kopyası

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CS2Ekran {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
  public struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
    public short dmSpecVersion; public short dmDriverVersion; public short dmSize; public short dmDriverExtra;
    public int dmFields; public int dmPositionX; public int dmPositionY; public int dmDisplayOrientation; public int dmDisplayFixedOutput;
    public short dmColor; public short dmDuplex; public short dmYResolution; public short dmTTOption; public short dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
    public short dmLogPixels; public int dmBitsPerPel; public int dmPelsWidth; public int dmPelsHeight;
    public int dmDisplayFlags; public int dmDisplayFrequency;
    public int dmICMMethod; public int dmICMIntent; public int dmMediaType; public int dmDitherType;
    public int dmReserved1; public int dmReserved2; public int dmPanningWidth; public int dmPanningHeight;
  }
  [DllImport("user32.dll", CharSet = CharSet.Ansi)] static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
  [DllImport("user32.dll", CharSet = CharSet.Ansi)] static extern int ChangeDisplaySettings(ref DEVMODE dm, int flags);
  static DEVMODE Yeni() { DEVMODE d = new DEVMODE(); d.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE)); return d; }
  // ana ekran: genişlik, yükseklik, şimdiki Hz, bu çözünürlükte desteklenen en yüksek Hz
  public static int[] Durum() {
    DEVMODE c = Yeni(); if (!EnumDisplaySettings(null, -1, ref c)) return null;
    int enYuksek = c.dmDisplayFrequency; DEVMODE m = Yeni();
    for (int i = 0; EnumDisplaySettings(null, i, ref m); i++)
      if (m.dmPelsWidth == c.dmPelsWidth && m.dmPelsHeight == c.dmPelsHeight && m.dmBitsPerPel == c.dmBitsPerPel
          && (m.dmDisplayFlags & 2) == 0 && m.dmDisplayFrequency > enYuksek) enYuksek = m.dmDisplayFrequency;
    return new int[] { c.dmPelsWidth, c.dmPelsHeight, c.dmDisplayFrequency, enYuksek };
  }
  public static int HzAyarla(int hz) {
    DEVMODE c = Yeni(); if (!EnumDisplaySettings(null, -1, ref c)) return -99;
    c.dmDisplayFrequency = hz; c.dmFields = 0x400000;
    int t = ChangeDisplaySettings(ref c, 2); if (t != 0) return t;   // önce dene
    return ChangeDisplaySettings(ref c, 1);                           // sonra kalıcı yap
  }
}
'@

# ---------- yardımcılar ----------
function HtmlKac([object]$metin) { [System.Net.WebUtility]::HtmlEncode([string]$metin) }
function Yaz([string]$metin, [string]$renk = 'Gray') { Write-Host $metin -ForegroundColor $renk }
# seviye: 0 iyi, 1 bilgi, 2 uyarı, 3 sorun
function Bulgu([int]$seviye, [string]$baslik, [string]$detay = '', [string]$oneri = '') {
  [void]$script:Bulgular.Add([pscustomobject]@{ Seviye = $seviye; Baslik = $baslik; Detay = $detay; Oneri = $oneri })
}
function ElleEkle([string]$metin) { if ($script:Elle -notcontains $metin) { [void]$script:Elle.Add($metin) } }
function Kaydet([string]$metin) { if (-not $Deneme) { Add-Content -LiteralPath $Log -Value ('{0:dd.MM.yyyy HH:mm}  {1}' -f (Get-Date), $metin) -Encoding UTF8 } }
function Tamam([string]$metin) {
  $on = if ($Deneme) { '(deneme, değiştirilmedi) ' } else { '' }
  Yaz "  [+] $on$metin" 'Green'; [void]$script:Yapilanlar.Add("$on$metin"); Kaydet $metin
}
function Olmadi([string]$metin) { Yaz "  [!] $metin" 'Yellow'; Kaydet "YAPILAMADI: $metin" }
function Zaten([string]$metin) { Yaz "  [=] $metin" 'DarkGray' }

# --- yedek ---
$Yedek = New-Object System.Collections.ArrayList
if (Test-Path -LiteralPath $YedekDosya) {
  $j = (Get-Content -Raw -LiteralPath $YedekDosya -Encoding UTF8) | ConvertFrom-Json
  foreach ($y in $j) { [void]$Yedek.Add($y) }
}
function YedekVar([string]$anahtar) { @($script:Yedek | Where-Object { $_.Anahtar -eq $anahtar }).Count -gt 0 }
function YedekEkle([hashtable]$kayit) {
  if (YedekVar $kayit.Anahtar) { return }   # ilk (orijinal) değer korunur
  [void]$script:Yedek.Add([pscustomobject]$kayit)
  if (-not $Deneme) { ConvertTo-Json -InputObject @($script:Yedek) -Depth 4 | Set-Content -LiteralPath $YedekDosya -Encoding UTF8 }
}

# --- kayıt defteri ---
function TamYol([string]$yol) { ($yol -replace '^HKLM:\\', 'HKEY_LOCAL_MACHINE\') -replace '^HKCU:\\', 'HKEY_CURRENT_USER\' }
function RegAc([string]$yol, [bool]$yazilabilir = $false) {
  $kok = if ($yol -like 'HKLM:*') { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
  $kok.OpenSubKey(($yol -replace '^HK(CU|LM):\\', ''), $yazilabilir)
}
function RegOku([string]$yol, [string]$ad) {
  $k = RegAc $yol
  if (-not $k) { return $null }
  try {
    if ($k.GetValueNames() -notcontains $ad) { return $null }
    [pscustomobject]@{ Deger = $k.GetValue($ad, $null, 'DoNotExpandEnvironmentNames'); Tip = [string]$k.GetValueKind($ad) }
  } finally { $k.Close() }
}
# değer zaten aynıysa $false; değiştirdiyse (veya deneme modunda değiştirecekse) $true
function RegYaz([string]$yol, [string]$ad, $deger, [string]$tip) {
  $eski = RegOku $yol $ad
  if ($eski -and "$($eski.Deger)" -eq "$deger") { return $false }
  YedekEkle @{ Anahtar = "reg|$yol|$ad"; Tur = 'reg'; Yol = $yol; Ad = $ad; VarMiydi = [bool]$eski
    Deger = $(if ($eski) { $eski.Deger } else { $null }); Tip = $(if ($eski) { $eski.Tip } else { $null }) }
  if (-not $Deneme) { [Microsoft.Win32.Registry]::SetValue((TamYol $yol), $ad, $deger, [Microsoft.Win32.RegistryValueKind]$tip) }
  return $true
}

# --- dosya ---
function DosyaYaz([string]$yol, [string]$metin) {
  $anahtar = "dosya|$yol"
  if (-not (YedekVar $anahtar)) {
    if (Test-Path -LiteralPath $yol) {
      $kopya = "$yol.cs2fps-yedek"
      if (-not $Deneme) { Copy-Item -LiteralPath $yol -Destination $kopya -Force -ErrorAction Stop }
      YedekEkle @{ Anahtar = $anahtar; Tur = 'dosya'; Yol = $yol; Kopya = $kopya }
    } else { YedekEkle @{ Anahtar = $anahtar; Tur = 'yenidosya'; Yol = $yol } }
  }
  if (-not $Deneme) { [IO.File]::WriteAllText($yol, $metin, (New-Object Text.UTF8Encoding $false)) }
}

function AktifPlan {
  $eskiKod = [Console]::OutputEncoding
  try { [Console]::OutputEncoding = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage) } catch {}
  $cikis = "$(powercfg /getactivescheme)"
  try { [Console]::OutputEncoding = $eskiKod } catch {}
  if ($cikis -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})\s*\((.+)\)') {
    [pscustomobject]@{ Guid = $Matches[1].ToLower(); Ad = $Matches[2].Trim() }
  }
}
function NvSurum([string]$v) {
  $rakam = $v -replace '\D', ''
  if ($rakam.Length -ge 5) { $son = $rakam.Substring($rakam.Length - 5); '{0}.{1}' -f $son.Substring(0, 3), $son.Substring(3) } else { $v }
}
function SurucuLink([string]$ad) {
  if ($ad -match 'NVIDIA') { 'Ekran kartı sürücüsünü güncelle: https://www.nvidia.com/en-us/drivers/ (veya NVIDIA App > Sürücüler)' }
  elseif ($ad -match 'AMD|Radeon') { 'Ekran kartı sürücüsünü güncelle: https://www.amd.com/en/support/download/drivers.html (AMD Software: Adrenalin)' }
  else { 'Ekran kartı sürücüsünü güncelle: https://www.intel.com/content/www/us/en/support/detect.html (Intel Driver & Support Assistant)' }
}
function DiskBilgi([string]$yol) {
  $harf = $yol.Substring(0, 1).ToUpper()
  $bilgi = [pscustomobject]@{ Harf = $harf; Bos = [math]::Round((Get-PSDrive -Name $harf).Free / 1GB); Tur = ''; Yol = '' }
  try {
    $no = (Get-Partition -DriveLetter $harf -ErrorAction Stop).DiskNumber
    $pd = Get-PhysicalDisk | Where-Object { $_.DeviceId -eq "$no" } | Select-Object -First 1
    $bilgi.Tur = "$($pd.MediaType)"; $bilgi.Yol = "$($pd.BusType)"
  } catch {}
  $bilgi
}
function VidDeger([string]$metin, [string]$anahtar) {
  $m = [regex]::Match($metin, '"setting\.' + [regex]::Escape($anahtar) + '"\s+"([^"]*)"')
  if ($m.Success) { $m.Groups[1].Value } else { $null }
}

# ---------- tarama (sadece okur) ----------
function SteamBul {
  $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam').SteamPath
  if (-not $steam) { $steam = (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam').InstallPath }
  $steam = ([string]$steam) -replace '/', '\'
  $Sis.Steam = $steam
  if (-not $steam) { return }
  $kutuphaneler = @($steam)
  $vdf = Get-Content -Raw -LiteralPath "$steam\steamapps\libraryfolders.vdf"
  foreach ($m in [regex]::Matches([string]$vdf, '"path"\s+"([^"]+)"')) { $kutuphaneler += ($m.Groups[1].Value -replace '\\\\', '\') }
  $Sis.Cs2 = $kutuphaneler | Sort-Object -Unique | ForEach-Object { Join-Path $_ 'steamapps\common\Counter-Strike Global Offensive' } |
    Where-Object { Test-Path -LiteralPath (Join-Path $_ 'game\bin\win64\cs2.exe') } | Select-Object -First 1
  if ($Sis.Cs2) { $Sis.Cs2Exe = Join-Path $Sis.Cs2 'game\bin\win64\cs2.exe'; $Sis.Cfg = Join-Path $Sis.Cs2 'game\csgo\cfg' }
  $Sis.Video = @(Get-ChildItem "$steam\userdata\*\730\local\cfg\cs2_video.txt" | Sort-Object LastWriteTime -Descending)
}

function Tara {
  Yaz 'Sistem taranıyor (yaklaşık 15 saniye)...' 'Cyan'
  $os = Get-CimInstance Win32_OperatingSystem
  $cs = Get-CimInstance Win32_ComputerSystem
  $cpu = @(Get-CimInstance Win32_Processor)[0]
  $Sis.Win = "$($os.Caption) (derleme $($os.BuildNumber))"
  $Sis.Win11 = [int]$os.BuildNumber -ge 22000
  $Sis.Cpu = ([string]$cpu.Name).Trim()
  $Sis.CpuDetay = "$($cpu.NumberOfCores) çekirdek / $($cpu.NumberOfLogicalProcessors) iş parçacığı"

  # --- dizüstü / pil ---
  $kasa = @((Get-CimInstance Win32_SystemEnclosure).ChassisTypes)
  $pil = Get-CimInstance Win32_Battery
  $dizustuKasa = @($kasa | Where-Object { $_ -in 8, 9, 10, 14, 30, 31, 32 }).Count -gt 0
  $masaustuKasa = @($kasa | Where-Object { $_ -in 3, 4, 5, 6, 7, 13, 15, 16, 24, 35 }).Count -gt 0
  $Sis.Laptop = $dizustuKasa -or ($pil -and -not $masaustuKasa)
  if ($Sis.Laptop -and $pil -and @($pil)[0].BatteryStatus -eq 1) {
    Bulgu 3 'Dizüstü şarjda değil (pille çalışıyor)' 'Pille çalışırken işlemci ve ekran kartı kısılır: FPS yarıya düşebilir.' 'Şarj aleti takılıyken oyna.'
  }

  # --- ekran kartı ---
  $gpular = @(Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch 'Parsec|Virtual|Remote|DisplayLink|Citrix|Mirage|spacedesk|Indirect|Meta ' })
  $Sis.Gpu = ($gpular | ForEach-Object { $_.Name }) -join ' + '
  $Sis.Nvidia = [bool]($gpular | Where-Object { $_.Name -match 'NVIDIA' })
  $Sis.Amd = [bool]($gpular | Where-Object { $_.Name -match 'Radeon.*\b(RX|Pro)\b' })
  $harici = @($gpular | Where-Object { $_.Name -match 'NVIDIA|Radeon.*\b(RX|Pro)\b|Intel.*Arc' })
  if ($gpular | Where-Object { $_.Name -match 'Basic Display|Temel Görüntü' }) {
    Bulgu 3 'Ekran kartı sürücüsü YÜKLÜ DEĞİL' 'Windows "Temel Görüntü Bağdaştırıcısı" kullanıyor; oyunlar çok düşük FPS ile çalışır.' 'Ekran kartı sürücüsünü kur.'
    ElleEkle (SurucuLink $Sis.Gpu)
  }
  if (-not $harici.Count) { Bulgu 2 'Harici ekran kartı bulunamadı' "Sadece dahili grafik var: $($Sis.Gpu)" 'Dahili grafikle CS2''de düşük ayarlar ve FSR şart; yüksek FPS beklenmez.' }
  foreach ($g in $gpular) {
    if (-not $g.DriverDate -or $g.Name -match 'Basic Display|Temel Görüntü') { continue }
    $gun = [int]((Get-Date) - $g.DriverDate).TotalDays
    $surum = if ($g.Name -match 'NVIDIA') { NvSurum $g.DriverVersion } else { $g.DriverVersion }
    if ($gun -gt 180) {
      Bulgu 2 "Ekran kartı sürücüsü eski: $($g.Name)" "Sürüm $surum, tarih $($g.DriverDate.ToString('dd.MM.yyyy')) ($gun gün önce)." 'Güncel sürücüyü kur: eski sürücü CS2 güncellemelerinden sonra takılma yapar.'
      ElleEkle (SurucuLink $g.Name)
    } else { Bulgu 0 "Ekran kartı sürücüsü güncel: $($g.Name)" "Sürüm $surum, $($g.DriverDate.ToString('dd.MM.yyyy'))." }
  }

  # --- RAM ---
  $ram = @(Get-CimInstance Win32_PhysicalMemory)
  $gb = [math]::Round((($ram | Measure-Object Capacity -Sum).Sum) / 1GB)
  $hiz = [int](($ram | Measure-Object ConfiguredClockSpeed -Minimum).Minimum)
  $tip = [int](@($ram)[0].SMBIOSMemoryType)
  $tipAd = switch ($tip) { 24 { 'DDR3' } 26 { 'DDR4' } 30 { 'LPDDR4' } 34 { 'DDR5' } 35 { 'LPDDR5' } default { '' } }
  $Sis.Ram = "$gb GB $tipAd, $hiz MHz, $($ram.Count) modül"
  if ($gb -lt 8) { Bulgu 3 "RAM çok az: $gb GB" 'CS2 için en az 8, rahat oynamak için 16 GB gerekir.' 'RAM ekle; oynarken tarayıcı ve diğer programları kapat.' }
  elseif ($gb -lt 16) { Bulgu 2 "RAM az: $gb GB" 'CS2 + Discord + tarayıcı için 16 GB önerilir. RAM dolunca drop olur.' 'Oynarken tarayıcıyı kapat; mümkünse 16 GB''a çıkar.' }
  else { Bulgu 0 "RAM: $($Sis.Ram)" }
  $lehim = $tip -in 30, 35
  if (-not $Sis.Laptop -and -not $lehim -and $hiz -gt 0 -and (($tip -eq 34 -and $hiz -le 4800) -or ($tip -eq 26 -and $hiz -le 2666))) {
    Bulgu 2 "RAM $hiz MHz'de çalışıyor (XMP/EXPO kapalı olabilir)" 'RAM''in etiketinde daha yüksek hız yazıyorsa (ör. DDR4 3200/3600, DDR5 6000) BIOS''ta XMP/EXPO açık değil demektir.' 'CS2 RAM hızına çok duyarlıdır: XMP/EXPO açmak %10-25 FPS ve daha az drop demek.'
    ElleEkle 'BIOS''ta XMP/EXPO''yu aç (RAM etiketindeki hız daha yüksekse): açılışta DEL tuşu > XMP veya EXPO: Profile 1 > F10 ile kaydet.'
  }
  if ($ram.Count -eq 1 -and -not $lehim) {
    Bulgu 3 'RAM tek kanal (tek modül takılı)' 'Tek RAM ile bellek hızı yarıya iner; CS2 bundan çok etkilenir.' 'Aynı boyut ve hızda ikinci bir RAM takmak CS2''de %20-40 FPS ve belirgin drop farkı yapar.'
    ElleEkle 'İkinci bir RAM tak (aynı boyut ve hız): tek kanal RAM CS2''de büyük FPS kaybı ve drop yapar.'
  } elseif ($ram.Count -ge 2 -and -not $lehim) {
    $kanallar = @(foreach ($m in $ram) {
        $t = "$($m.BankLabel) $($m.DeviceLocator)"
        if ($t -match 'CHANNEL\s*([A-H])\b') { $Matches[1].ToUpper() } elseif ($t -match 'DIMM_?([A-H])\d') { $Matches[1].ToUpper() }
      })
    if ($kanallar.Count -eq $ram.Count -and @($kanallar | Sort-Object -Unique).Count -eq 1) {
      Bulgu 2 'RAM''ler aynı kanalda takılı olabilir' ('Yuvalar: ' + (($ram | ForEach-Object { $_.DeviceLocator }) -join ', ')) 'Anakart kitapçığındaki çift kanal yuvalarına (genelde A2 ve B2) tak.'
      ElleEkle 'RAM''leri anakart kitapçığındaki çift kanal yuvalarına tak (genelde A2 + B2).'
    }
  }
  $dolu = [math]::Round((1 - $os.FreePhysicalMemory / $os.TotalVisibleMemorySize) * 100)
  if ($dolu -ge 75) {
    $buyuk = Get-Process | Group-Object Name | ForEach-Object { [pscustomobject]@{ Ad = $_.Name; MB = [math]::Round(($_.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB) } } |
      Sort-Object MB -Descending | Select-Object -First 5 | ForEach-Object { "$($_.Ad): $($_.MB) MB" }
    Bulgu 2 "RAM şimdiden %$dolu dolu" ("En çok RAM kullananlar:`n" + ($buyuk -join "`n")) 'Oyundan önce bunları kapat; RAM dolunca Windows diske yazar ve drop olur.'
  }

  # --- sanal bellek ---
  $pfMB = (@(Get-CimInstance Win32_PageFileUsage) | Measure-Object AllocatedBaseSize -Sum).Sum
  $Sis.PagefileKotu = (-not $cs.AutomaticManagedPagefile) -and ($pfMB -lt 4096)
  if ($Sis.PagefileKotu) { Bulgu 3 "Sanal bellek (sayfa dosyası) $(if ($pfMB) { "çok küçük: $pfMB MB" } else { 'KAPALI' })" 'RAM dolduğunda oyun takılır veya kapanır.' 'Otomatik yönetime alınacak.' }

  # --- güç planı ---
  $plan = AktifPlan
  $Sis.PlanGuid = $plan.Guid; $Sis.PlanAd = $plan.Ad
  $Sis.X3dCift = $Sis.Cpu -match '(79[05]0|99[05]0)X3D'
  if ($Sis.X3dCift) {
    if ($plan.Guid -eq $PlanDengeli) { Bulgu 0 'Güç planı: Dengeli (bu X3D işlemci için doğru)' }
    else { Bulgu 2 "Güç planı: $($plan.Ad)" 'Çift CCD''li X3D işlemciler oyunu doğru çekirdeğe almak için Dengeli planı ister.' 'Denetim Masası > Güç Seçenekleri > Dengeli seç.'; ElleEkle 'Denetim Masası > Güç Seçenekleri > "Dengeli" seç (X3D işlemcin bunu ister) ve AMD yonga seti sürücüsünü güncelle.' }
  } elseif ($plan.Guid -eq $PlanTasarruf) { Bulgu 3 'Güç planı: Güç tasarrufu' 'İşlemci bilerek yavaşlatılıyor.' 'Yüksek performansa alınacak.' }
  elseif ($plan.Guid -eq $PlanDengeli) { Bulgu 2 "Güç planı: $($plan.Ad)" 'İşlemci ani yükte hızını geç artırıyor: kısa drop''lar.' 'Yüksek performansa alınacak.' }
  else { Bulgu 1 "Güç planı: $($plan.Ad)" 'Özel veya üretici planı; dokunulmayacak.' }

  # --- Windows oyun ayarları ---
  $gm = RegOku 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled'
  $Sis.OyunModu = -not ($gm -and [int]$gm.Deger -eq 0)
  if (-not $Sis.OyunModu) { Bulgu 2 'Windows Oyun Modu kapalı' 'Oyun Modu, oyun açıkken Windows Update ve arka plan işlerini geri çeker.' 'Açılacak.' }
  $dvrYol = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
  $arka = RegOku $dvrYol 'HistoricalCaptureEnabled'
  $dvr = RegOku 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled'
  if ($arka -and [int]$arka.Deger -eq 1) { Bulgu 2 'Xbox Game Bar arka planda sürekli video kaydediyor' 'Arka plan kaydı ekran kartını sürekli meşgul eder.' 'Kapatılacak.' }
  elseif (-not $dvr -or [int]$dvr.Deger -ne 0) { Bulgu 1 'Xbox Game Bar kayıt özelliği (Game DVR) açık' '' 'Kapatılacak.' }
  $hags = RegOku 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode'
  $Sis.Hags = if (-not $hags) { 'varsayılan' } elseif ([int]$hags.Deger -eq 2) { 'açık' } else { 'kapalı' }
  if ($Sis.Win11) {
    $dx = RegOku 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' 'DirectXUserGlobalSettings'
    if (-not $dx -or [string]$dx.Deger -notmatch 'SwapEffectUpgradeEnable=1') { Bulgu 1 '"Pencereli oyunlar için iyileştirmeler" kapalı' 'Tam ekran pencere modunda gecikme ve takılmayı azaltan Windows 11 ayarı.' 'Açılacak.' }
  }

  # --- monitör ---
  $ekran = [CS2Ekran]::Durum()
  if ($ekran) {
    $Sis.Hz = $ekran[2]; $Sis.HzMax = $ekran[3]
    $Sis.Ekran = "$($ekran[0])x$($ekran[1]), $($ekran[2]) Hz (destekleyen en yüksek: $($ekran[3]) Hz)"
    if ($ekran[3] -ge $ekran[2] + 5) { Bulgu 3 "Monitör $($ekran[3]) Hz destekliyor ama $($ekran[2]) Hz'de çalışıyor" 'FPS yüksek olsa bile oyun takılır gibi görünür.' "$($ekran[3]) Hz yapılacak (onaylaman istenecek)." }
    else { Bulgu 0 "Monitör: $($Sis.Ekran)" }
  }

  # --- disk ---
  $sd = DiskBilgi $env:SystemDrive
  if ($sd.Bos -lt 15) { Bulgu 2 "$($sd.Harf): diskinde az yer var ($($sd.Bos) GB)" 'Windows ve gölgelendirici önbelleği için yer gerekir.' 'En az 20-30 GB boşalt.' }

  # --- Steam / CS2 ---
  if (-not $Sis.Steam) { Bulgu 2 'Steam bulunamadı' '' 'CS2''ye özel ayarlar atlanacak.' }
  elseif (-not $Sis.Cs2) { Bulgu 2 'CS2 klasörü bulunamadı' "Steam: $($Sis.Steam)" 'CS2''ye özel ayarlar atlanacak.' }
  else {
    $cd = DiskBilgi $Sis.Cs2
    $Sis.Cs2Disk = "$($cd.Harf): $($cd.Tur) $($cd.Yol), $($cd.Bos) GB boş"
    if ($cd.Tur -eq 'HDD') {
      Bulgu 3 'CS2 eski tip sabit diskte (HDD) kurulu' $Sis.Cs2Disk 'Harita ve model yüklenirken takılma/drop yapar. CS2''yi SSD''ye taşı.'
      ElleEkle 'CS2''yi SSD''ye taşı: Steam > Ayarlar > Depolama > CS2''yi seç > ... > Taşı.'
    } elseif ($cd.Yol -eq 'USB') { Bulgu 2 'CS2 USB diskte kurulu' $Sis.Cs2Disk 'Dahili SSD''ye taşı.' }
    else { Bulgu 0 "CS2 diski: $($Sis.Cs2Disk)" }
    if ($cd.Bos -lt 15 -and $cd.Harf -ne $sd.Harf) { Bulgu 2 "CS2 diskinde az yer var ($($cd.Bos) GB)" '' 'En az 20 GB boşalt.' }
  }
  if ($Sis.Video.Count) {
    $v = [IO.File]::ReadAllText($Sis.Video[0].FullName)
    $tam = VidDeger $v 'fullscreen'; $kenarsiz = VidDeger $v 'nowindowborder'
    $mod = if ($tam -eq '1') { 'Tam ekran' } elseif ($kenarsiz -eq '1') { 'Tam ekran pencere' } else { 'Pencere' }
    $Sis.Cs2Grafik = "$(VidDeger $v 'defaultres')x$(VidDeger $v 'defaultresheight'), $mod, MSAA $(VidDeger $v 'msaa_samples'), V-Sync $(if ((VidDeger $v 'mat_vsync') -eq '1') { 'açık' } else { 'kapalı' })"
    if ($mod -eq 'Pencere') { Bulgu 2 'CS2 pencere modunda çalışıyor' 'Pencere modu FPS ve gecikmeyi kötüleştirir.' 'Oyun içi Ayarlar > Video > Görüntü modu: Tam ekran.'; ElleEkle 'CS2 > Ayarlar > Video > Görüntü modu: "Tam ekran" seç.' }
    $agir = @()
    if ((VidDeger $v 'mat_vsync') -eq '1') { $agir += 'V-Sync açık (gecikme ve FPS kilidi)' }
    if ([int](VidDeger $v 'msaa_samples') -gt 4) { $agir += 'MSAA 8x (çok ağır)' }
    if ((VidDeger $v 'shaderquality') -notin $null, '0') { $agir += 'Gölgelendirici detayı yüksek' }
    if ((VidDeger $v 'videocfg_particle_detail') -notin $null, '0') { $agir += 'Parçacık detayı yüksek (smoke/molotov''da drop)' }
    if ((VidDeger $v 'videocfg_ao_detail') -notin $null, '0') { $agir += 'Ortam aydınlatması (AO) açık' }
    if ($agir.Count) { Bulgu 2 'CS2''de FPS yiyen grafik ayarları açık' ($agir -join "`n") 'Performansa çekilecek (doku ve gölge kalitesine dokunulmaz).' }
    else { Bulgu 0 "CS2 grafik: $($Sis.Cs2Grafik)" }
  }

  # --- arka plan programları ---
  $surecler = @(Get-Process)
  $bilinen = @(
    @('^Discord$', 'Discord', 'oyun içi bindirmeyi (Ayarlar > Oyun Bindirmesi) ve donanım hızlandırmayı kapat'),
    @('^(RTSS|MSIAfterburner)$', 'MSI Afterburner / RivaTuner', 'FPS göstergesi/sınırlayıcı CS2''de takılma yapabilir; oynarken kapat'),
    @('^Overwolf', 'Overwolf', 'oyun içi eklentiler FPS yer; kapat'),
    @('^Medal', 'Medal.tv', 'arka planda video kaydeder; kapat'),
    @('^obs(64|32)?$', 'OBS', 'kayıt/yayın yapmıyorsan kapat'),
    @('^wallpaper(32|64)$', 'Wallpaper Engine', '"başka uygulama tam ekrandayken duraklat" ayarını aç'),
    @('^(iCUE|LightingService|ArmouryCrate.*|RazerCentral.*|Razer Synapse.*|lghub.*|NZXT CAM)$', 'RGB / aksesuar yazılımı', 'bazıları drop yapar; test için kapat'),
    @('^(Nahimic.*|SonicStudio.*|A-Volute.*)$', 'Nahimic / Sonic Studio', 'CS2''de takılma ve çökme yaptığı biliniyor; kapat'),
    @('^(uTorrent|qbittorrent|BitTorrent|Free Download Manager|IDMan)$', 'İndirme programı', 'internet hattını doldurur, ping ve kayıp drop''u yapar; kapat'),
    @('^(nvsphelper64|NVIDIA Share)$', 'NVIDIA bindirmesi', 'Anlık Tekrar açıksa sürekli kayıt yapar; NVIDIA App''ten kapat')
  )
  $acik = @(foreach ($b in $bilinen) { if ($surecler | Where-Object { $_.Name -match $b[0] }) { "$($b[1]): $($b[2])" } })
  $tarayiciMB = [math]::Round((($surecler | Where-Object { $_.Name -match '^(chrome|msedge|opera|firefox|brave)$' } | Measure-Object WorkingSet64 -Sum).Sum) / 1MB)
  if ($tarayiciMB -gt 1500) { $acik += "Tarayıcı: $tarayiciMB MB RAM kullanıyor; oynarken kapat" }
  if ($acik.Count) { Bulgu 2 'Arka planda FPS yiyebilecek programlar açık' ($acik -join "`n") 'Oynarken bunları kapat veya ayarlarını düzelt (araç programları kendisi kapatmaz).' }

  # --- işlemci yükü + internet (aynı anda ölçülür) ---
  $once = @{}; foreach ($p in $surecler) { if ($p.CPU) { $once[$p.Id] = $p.CPU } }
  $kronometre = [Diagnostics.Stopwatch]::StartNew()
  $ping = New-Object System.Net.NetworkInformation.Ping; $rtt = @(); $kayip = 0
  for ($i = 0; $i -lt 20; $i++) {
    try { $r = $ping.Send('1.1.1.1', 1000); if ($r.Status -eq 'Success') { $rtt += [int]$r.RoundtripTime } else { $kayip++ } } catch { $kayip++ }
    Start-Sleep -Milliseconds 100
  }
  $sn = [math]::Max(1, $kronometre.Elapsed.TotalSeconds); $cekirdek = [Environment]::ProcessorCount
  $yogun = @(@(foreach ($p in (Get-Process)) {
      if ($p.CPU -and $once.ContainsKey($p.Id) -and $p.Id -ne $PID -and $p.Name -notmatch '^(Idle|System|cs2|dwm|audiodg)$') {
        $yuzde = ($p.CPU - $once[$p.Id]) / $sn / $cekirdek * 100
        if ($yuzde -ge 8) { [pscustomobject]@{ Ad = $p.Name; Yuzde = [math]::Round($yuzde) } }
      }
    }) | Sort-Object Yuzde -Descending | Select-Object -First 5)
  if ($yogun.Count) { Bulgu 2 'Boştayken işlemciyi meşgul eden programlar var' (($yogun | ForEach-Object { "$($_.Ad): %$($_.Yuzde) işlemci" }) -join "`n") 'Oynarken bunları kapat. Tanımadığın bir program sürekli yüksekse virüs taraması yap.' }

  $ag = @(Get-NetAdapter -Physical | Where-Object { $_.Status -eq 'Up' })
  $kablosuz = @($ag | Where-Object { $_.PhysicalMediaType -match '802\.11' -or $_.InterfaceDescription -match 'Wi-?Fi|Wireless|WLAN|802\.11' })
  $Sis.Baglanti = if (-not $ag.Count) { 'bağlı değil' } elseif ($kablosuz.Count -eq $ag.Count) { 'Wi-Fi' } else { 'Kablo (Ethernet)' }
  if ($Sis.Baglanti -eq 'Wi-Fi') { Bulgu 2 'İnternete Wi-Fi ile bağlı' 'Wi-Fi ping dalgalanması ve paket kaybı (drop) yapar.' 'Mümkünse modeme kablo ile bağlan.'; ElleEkle 'Mümkünse internete kablo (Ethernet) ile bağlan: Wi-Fi ping dalgalanması ve kayıp yapar.' }
  if (-not $rtt.Count) { Bulgu 1 'Ping ölçülemedi' 'İnternet yok ya da ağ ping''i engelliyor.' }
  else {
    $ort = [math]::Round(($rtt | Measure-Object -Average).Average); $titreme = 0
    for ($i = 1; $i -lt $rtt.Count; $i++) { $titreme += [math]::Abs($rtt[$i] - $rtt[$i - 1]) }
    if ($rtt.Count -gt 1) { $titreme = [math]::Round($titreme / ($rtt.Count - 1)) }
    $Sis.Ag = "ping $ort ms, dalgalanma $titreme ms, kayıp $kayip/20"
    if ($kayip -ge 2 -or $titreme -ge 15) { Bulgu 3 'İnternet bağlantısı dengesiz' $Sis.Ag 'Oyundaki drop internetten olabilir: modemi yeniden başlat, kablo kullan, indirme/yayın varsa kapat.' }
    elseif ($kayip -eq 1 -or $titreme -ge 8) { Bulgu 2 'İnternette hafif dalgalanma var' $Sis.Ag 'Kablo kullan; aynı ağda indirme/yayın varsa kapat.' }
    else { Bulgu 0 "İnternet: $($Sis.Ag) ($($Sis.Baglanti))" }
  }

  # --- herkese genel öneriler ---
  if ($Sis.Laptop) { ElleEkle 'Dizüstü: şarj aleti takılıyken oyna; Ayarlar > Sistem > Güç > Güç modu "En iyi performans"; üretici uygulamasında (Armoury Crate, Lenovo Vantage, Omen Gaming Hub vb.) Turbo/Performans modunu seç.' }
  if ($Sis.Nvidia) { ElleEkle 'NVIDIA Denetim Masası > 3D ayarlarını yönet: "Gölgelendirici önbelleği boyutu" = 10 GB veya Sınırsız, "Güç yönetimi modu" = Maksimum performansı tercih et (küçük önbellek CS2''de takılma yapar).' }
  if ($Sis.Amd) { ElleEkle 'AMD Software > Oyun > CS2: Radeon Chill ve Radeon Boost KAPALI olsun (FPS''i dalgalandırır).' }
  ElleEkle 'Faren 2000/4000/8000 Hz ise yazılımından 1000 Hz''e düşür: CS2''de yüksek polling hızı bilinen bir drop sebebi.'
  ElleEkle 'FPS oyun ilerledikçe düşüyorsa ısınma olabilir: HWMonitor ile bak (işlemci 90, ekran kartı 85 derece üstü kötü); toz temizliği ve termal macun.'
  ElleEkle 'CS2 güncellemesinden sonraki ilk maçlarda takılma normaldir (shader derleniyor); birkaç maç sonra geçer.'
}

function Ozet {
  Yaz ''
  Yaz "İşlemci    : $($Sis.Cpu) ($($Sis.CpuDetay))" 'White'
  Yaz "Ekran kartı: $($Sis.Gpu)" 'White'
  Yaz "RAM        : $($Sis.Ram)" 'White'
  if ($Sis.Ekran) { Yaz "Monitör    : $($Sis.Ekran)" 'White' }
  if ($Sis.Cs2Grafik) { Yaz "CS2 grafik : $($Sis.Cs2Grafik)" 'White' }
  Yaz ''
  $renk = @('Green', 'Gray', 'Yellow', 'Red'); $isaret = @('[İYİ]  ', '[BİLGİ]', '[UYARI]', '[SORUN]')
  foreach ($b in ($Bulgular | Sort-Object Seviye -Descending)) {
    Yaz "$($isaret[$b.Seviye]) $($b.Baslik)" $renk[$b.Seviye]
    if ($b.Seviye -ge 2 -and $b.Detay) { foreach ($satir in ($b.Detay -split "`n")) { Yaz "         $satir" 'DarkGray' } }
  }
}

# ---------- düzeltme ----------
function Duzelt {
  Yaz ''
  Yaz '=================== DÜZELTME ===================' 'Cyan'
  if ($Deneme) { Yaz 'DENEME MODU: hiçbir ayar değiştirilmeyecek.' 'Magenta' }
  Kaydet "---- CS2 FPS Optimizer ${Surum}: düzeltme başladı ----"
  $cs2Acik = [bool](Get-Process cs2)

  # 0) geri yükleme noktası
  if (-not $Deneme) {
    Yaz '  Geri yükleme noktası oluşturuluyor (yarım dakika sürebilir)...' 'DarkGray'
    try {
      Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop
      Checkpoint-Computer -Description 'CS2 FPS Optimizer oncesi' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningAction SilentlyContinue
      Tamam 'Sistem geri yükleme noktası hazır.'
    } catch { Olmadi "Geri yükleme noktası oluşturulamadı ($($_.Exception.Message)). Sorun değil: her değişiklik ayrıca yedeklendi." }
  }

  # 1) güç planı
  try {
    if ($Sis.X3dCift) { Zaten 'Güç planına dokunulmadı (X3D işlemci Dengeli ister).' }
    elseif ($Sis.PlanGuid -notin @($PlanDengeli, $PlanTasarruf)) { Zaten "Güç planına dokunulmadı ($($Sis.PlanAd))." }
    else {
      $liste = "$(powercfg /list)"
      $hedef = if ($liste -match $PlanYuksek) { $PlanYuksek } else { $PlanBizim }
      if ($hedef -eq $PlanBizim -and $liste -notmatch $PlanBizim -and -not $Deneme) { [void](powercfg /duplicatescheme $PlanYuksek $PlanBizim) }
      YedekEkle @{ Anahtar = 'plan'; Tur = 'plan'; Guid = $Sis.PlanGuid }
      if (-not $Deneme) { [void](powercfg /setactive $hedef) }
      if ($Deneme -or (AktifPlan).Guid -eq $hedef) { Tamam "Güç planı '$($Sis.PlanAd)' -> Yüksek performans." }
      else { Olmadi 'Güç planı değiştirilemedi (bu bilgisayar izin vermiyor).'; ElleEkle 'Ayarlar > Sistem > Güç (ve pil) > Güç modu: "En iyi performans" seç.' }
    }
  } catch { Olmadi "Güç planı: $($_.Exception.Message)" }

  # 2) Oyun Modu
  try {
    $a = RegYaz 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1 'DWord'
    $b = RegYaz 'HKCU:\Software\Microsoft\GameBar' 'AllowAutoGameMode' 1 'DWord'
    if ($a -or $b) { Tamam 'Windows Oyun Modu açıldı.' } else { Zaten 'Oyun Modu zaten açık.' }
  } catch { Olmadi "Oyun Modu: $($_.Exception.Message)" }

  # 3) Game Bar arka plan kaydı
  try {
    $dvrYol = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
    $a = RegYaz 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0 'DWord'
    $b = RegYaz $dvrYol 'AppCaptureEnabled' 0 'DWord'
    $c = RegYaz $dvrYol 'HistoricalCaptureEnabled' 0 'DWord'
    if ($a -or $b -or $c) { Tamam 'Xbox Game Bar arka plan kaydı (Game DVR) kapatıldı.' } else { Zaten 'Game DVR zaten kapalı.' }
  } catch { Olmadi "Game DVR: $($_.Exception.Message)" }

  # 4) pencereli oyunlar için iyileştirmeler (Windows 11)
  if ($Sis.Win11) {
    try {
      $yol = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
      $eski = RegOku $yol 'DirectXUserGlobalSettings'
      $parca = @(([string]$(if ($eski) { $eski.Deger })) -split ';' | Where-Object { $_ -and $_ -notmatch '^SwapEffectUpgradeEnable=' })
      $yeni = ((@($parca) + 'SwapEffectUpgradeEnable=1') -join ';') + ';'
      if (RegYaz $yol 'DirectXUserGlobalSettings' $yeni 'String') { Tamam 'Pencereli oyunlar için iyileştirmeler açıldı.' } else { Zaten 'Pencereli oyun iyileştirmeleri zaten açık.' }
    } catch { Olmadi "Pencereli oyun ayarı: $($_.Exception.Message)" }
  }

  # 5) sanal bellek
  if ($Sis.PagefileKotu) {
    try {
      if (-not $Deneme) { Set-CimInstance -InputObject (Get-CimInstance Win32_ComputerSystem) -Property @{ AutomaticManagedPagefile = $true } -ErrorAction Stop }
      Tamam 'Sanal bellek (sayfa dosyası) otomatik yönetime alındı (yeniden başlatınca geçerli olur).'; $script:YenidenBaslat = $true
    } catch { Olmadi "Sanal bellek: $($_.Exception.Message)" }
  }

  # 6) CS2'ye özel
  if ($Sis.Cs2Exe) {
    try {
      if (RegYaz 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' $Sis.Cs2Exe 'GpuPreference=2;' 'String') { Tamam 'CS2 için "Yüksek performans" ekran kartı seçildi (dahili grafiğe düşmesini önler).' }
      else { Zaten 'CS2 zaten yüksek performans ekran kartında.' }
    } catch { Olmadi "CS2 ekran kartı tercihi: $($_.Exception.Message)" }
    try {
      if (RegYaz 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\cs2.exe\PerfOptions' 'CpuPriorityClass' 3 'DWord') { Tamam 'CS2 her açılışta "Yüksek" işlemci önceliğiyle çalışacak.' }
      else { Zaten 'CS2 önceliği zaten Yüksek.' }
    } catch { Olmadi "CS2 önceliği: $($_.Exception.Message)" }
    try {
      if (-not (YedekVar 'throttle')) {
        if (-not $Deneme) { [void](powercfg /powerthrottling disable /path "$($Sis.Cs2Exe)"); if ($LASTEXITCODE -ne 0) { throw "powercfg kodu $LASTEXITCODE" } }
        YedekEkle @{ Anahtar = 'throttle'; Tur = 'throttle'; Yol = $Sis.Cs2Exe }
        Tamam 'Windows''un CS2''yi güç tasarrufu için kısması kapatıldı.'
      } else { Zaten 'CS2 güç kısması zaten kapalı.' }
    } catch { Olmadi "Güç kısma: $($_.Exception.Message)" }

    if (Test-Path -LiteralPath $Sis.Cfg) {
      try {
        $cfg = @(
          '// CS2 FPS Optimizer tarafindan olusturuldu. Kaldirmak icin GERI_AL.bat.'
          'fps_max_ui 120                                 // menude gereksiz FPS ve isinma olmasin'
          'engine_low_latency_sleep_after_client_tick true // kare zamanlamasini duzgunlestirir'
          'cl_hud_telemetry_frametime_show 2              // sag ustte FPS'
          'cl_hud_telemetry_ping_show 2                   // sag ustte ping'
          'cl_hud_telemetry_net_misdelivery_show 2        // sag ustte paket kaybi'
          'echo "CS2 FPS Optimizer ayarlari yuklendi"'
        ) -join "`r`n"
        DosyaYaz (Join-Path $Sis.Cfg 'cs2fps.cfg') ($cfg + "`r`n")
        $ae = Join-Path $Sis.Cfg 'autoexec.cfg'
        $aeMetin = if (Test-Path -LiteralPath $ae) { [IO.File]::ReadAllText($ae) } else { '' }
        if ($aeMetin -notmatch '(?m)^\s*exec\s+cs2fps') { DosyaYaz $ae ($(if ($aeMetin.Trim()) { $aeMetin.TrimEnd() + "`r`n" } else { '' }) + "exec cs2fps`r`n") }
        Tamam 'CS2 ayar dosyası eklendi: sağ üstte FPS / ping / paket kaybı göstergesi, menüde FPS sınırı.'
        ElleEkle 'Steam > Kütüphane > CS2''ye sağ tıkla > Özellikler > Başlatma seçenekleri kutusuna +exec autoexec yaz (zaten yazıyorsa dokunma).'
        ElleEkle 'Oyunda sağ üstteki göstergeye bak: drop anında FPS mi düşüyor (bilgisayar), yoksa ping/kayıp mı artıyor (internet)?'
      } catch { Olmadi "CS2 ayar dosyası: $($_.Exception.Message)" }
    }

    if ($cs2Acik) { Olmadi 'CS2 açık olduğu için oyunun grafik ayarlarına dokunulmadı. Oyunu kapatıp aracı tekrar çalıştır.' }
    else {
      $hedefler = [ordered]@{ 'mat_vsync' = '0'; 'shaderquality' = '0'; 'videocfg_particle_detail' = '0'; 'videocfg_ao_detail' = '0' }
      $adlar = @{ 'mat_vsync' = 'V-Sync kapalı'; 'shaderquality' = 'gölgelendirici düşük'; 'videocfg_particle_detail' = 'parçacık düşük'; 'videocfg_ao_detail' = 'ortam aydınlatması kapalı' }
      foreach ($f in $Sis.Video) {
        try {
          $metin = [IO.File]::ReadAllText($f.FullName); $yeni = $metin; $degisen = @()
          foreach ($k in $hedefler.Keys) {
            $m = [regex]::Match($yeni, '"setting\.' + $k + '"\s+"([^"]*)"')
            if ($m.Success -and $m.Groups[1].Value -ne $hedefler[$k]) {
              $yeni = $yeni.Substring(0, $m.Groups[1].Index) + $hedefler[$k] + $yeni.Substring($m.Groups[1].Index + $m.Groups[1].Length); $degisen += $adlar[$k]
            }
          }
          $m = [regex]::Match($yeni, '"setting\.msaa_samples"\s+"(\d+)"')
          if ($m.Success -and [int]$m.Groups[1].Value -gt 4) { $yeni = $yeni.Substring(0, $m.Groups[1].Index) + '4' + $yeni.Substring($m.Groups[1].Index + $m.Groups[1].Length); $degisen += 'MSAA 8x -> 4x' }
          if ($degisen.Count) { DosyaYaz $f.FullName $yeni; Tamam "CS2 grafik ayarları performansa çekildi: $($degisen -join ', ')." }
          else { Zaten 'CS2 grafik ayarları zaten performans odaklı.' }
        } catch { Olmadi "CS2 grafik ayarları: $($_.Exception.Message)" }
      }
    }
  }

  # 7) monitör yenileme hızı (onay gelmezse 15 sn sonra geri döner)
  if ($Sis.HzMax -ge $Sis.Hz + 5) {
    if ($Deneme) { Tamam "Monitör $($Sis.Hz) Hz -> $($Sis.HzMax) Hz." }
    else {
      $sonuc = [CS2Ekran]::HzAyarla($Sis.HzMax)
      if ($sonuc -eq 0) {
        try { while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) } } catch {}
        Yaz "  Ekran $($Sis.HzMax) Hz yapıldı. Görüntü düzgünse 15 saniye içinde ENTER'a bas; basmazsan eski ayara döner." 'White'
        $onay = $false; $sure = [Diagnostics.Stopwatch]::StartNew()
        while ($sure.Elapsed.TotalSeconds -lt 15) {
          try { if ([Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'Enter') { $onay = $true; break } } catch { $onay = $true; break }
          Start-Sleep -Milliseconds 100
        }
        if ($onay) { YedekEkle @{ Anahtar = 'hz'; Tur = 'hz'; Hz = $Sis.Hz }; Tamam "Monitör yenileme hızı $($Sis.Hz) Hz -> $($Sis.HzMax) Hz." }
        else { [void][CS2Ekran]::HzAyarla($Sis.Hz); Olmadi 'Onay gelmedi, yenileme hızı eski haline döndürüldü.' }
      } else { Olmadi "Yenileme hızı değiştirilemedi (kod $sonuc)."; ElleEkle 'Ayarlar > Sistem > Ekran > Gelişmiş ekran > Yenileme hızı: en yükseğini seç.' }
    }
  }

  Kaydet '---- düzeltme bitti ----'
}

# ---------- geri alma ----------
function GeriAl {
  if (-not $Yedek.Count) { Yaz 'Geri alınacak bir şey yok (yedek bulunamadı).' 'Yellow'; return }
  if (-not $Admin -and -not $Deneme) { Yaz 'Yönetici izni yok. GERI_AL dosyasına tekrar çift tıkla ve çıkan pencerede EVET de.' 'Red'; return }
  if (Get-Process cs2) { Yaz 'Önce CS2''yi kapat, sonra tekrar çalıştır.' 'Yellow'; return }
  Yaz 'Araçla yapılan değişiklikler geri alınıyor...' 'Cyan'
  $liste = @($Yedek); [array]::Reverse($liste)
  foreach ($y in $liste) {
    try {
      switch ($y.Tur) {
        'reg' {
          if ($y.VarMiydi) {
            $deger = if ($y.Tip -eq 'DWord') { [int]$y.Deger } else { $y.Deger }
            if (-not $Deneme) { [Microsoft.Win32.Registry]::SetValue((TamYol $y.Yol), $y.Ad, $deger, [Microsoft.Win32.RegistryValueKind]$y.Tip) }
          } elseif (-not $Deneme) { $k = RegAc $y.Yol $true; if ($k) { $k.DeleteValue($y.Ad, $false); $k.Close() } }
          Tamam "Kayıt defteri eski haline döndü: $(Split-Path $y.Yol -Leaf) \ $($y.Ad)"
        }
        'plan' { if (-not $Deneme) { [void](powercfg /setactive $y.Guid) }; Tamam 'Güç planı eski haline döndü.' }
        'dosya' {
          if (-not $Deneme) { Copy-Item -LiteralPath $y.Kopya -Destination $y.Yol -Force -ErrorAction Stop; Remove-Item -LiteralPath $y.Kopya -Force }
          Tamam "Dosya eski haline döndü: $(Split-Path $y.Yol -Leaf)"
        }
        'yenidosya' { if (-not $Deneme) { Remove-Item -LiteralPath $y.Yol -Force }; Tamam "Araç dosyası silindi: $(Split-Path $y.Yol -Leaf)" }
        'throttle' { if (-not $Deneme) { [void](powercfg /powerthrottling reset /path "$($y.Yol)") }; Tamam 'CS2 güç kısma ayarı varsayılana döndü.' }
        'hz' { if (-not $Deneme) { [void][CS2Ekran]::HzAyarla([int]$y.Hz) }; Tamam "Yenileme hızı $($y.Hz) Hz yapıldı." }
      }
    } catch { Olmadi "$($y.Tur) $($y.Ad) $($y.Yol): $($_.Exception.Message)" }
  }
  if (-not $Deneme) { Rename-Item -LiteralPath $YedekDosya -NewName ('yedek_geri_alindi_{0:yyyyMMdd_HHmm}.json' -f (Get-Date)) }
  Yaz 'Sanal bellek ayarı ve geri yükleme noktası olduğu gibi bırakıldı.' 'DarkGray'
}

# ---------- rapor ----------
function Rapor {
  $dosya = Join-Path $Cikti ('CS2_FPS_Rapor_{0:yyyyMMdd_HHmm}.html' -f (Get-Date))
  $renk = @('#2e7d32', '#546e7a', '#ef6c00', '#c62828'); $etiket = @('İYİ', 'BİLGİ', 'UYARI', 'SORUN')
  $h = New-Object Text.StringBuilder
  [void]$h.Append('<!DOCTYPE html><html lang="tr"><head><meta charset="utf-8"><title>CS2 FPS Raporu</title><style>body{font-family:Segoe UI,Arial,sans-serif;background:#121212;color:#ddd;max-width:960px;margin:24px auto;padding:0 16px;line-height:1.5}h1{color:#ffb300;margin-bottom:0}h2{border-bottom:1px solid #333;padding-bottom:4px;margin-top:32px}table{border-collapse:collapse}td{padding:3px 12px 3px 0;vertical-align:top}td:first-child{color:#999}.b{display:inline-block;color:#fff;border-radius:4px;padding:0 8px;font-size:12px;font-weight:600;margin-right:8px}.k{background:#1c1c1c;border-radius:6px;padding:10px 14px;margin:8px 0}.d{color:#9e9e9e;white-space:pre-line}.o{color:#ffcc80}li{margin:6px 0}.n{color:#888}</style></head><body>')
  [void]$h.Append("<h1>CS2 FPS Raporu</h1><p class='n'>$(Get-Date -Format 'dd.MM.yyyy HH:mm') &middot; CS2 FPS Optimizer $Surum$(if ($Deneme) { ' &middot; DENEME MODU (hiçbir şey değiştirilmedi)' })</p>")
  [void]$h.Append('<h2>Bilgisayar</h2><table>')
  foreach ($satir in @(@('Windows', $Sis.Win), @('İşlemci', "$($Sis.Cpu) ($($Sis.CpuDetay))"), @('Ekran kartı', $Sis.Gpu), @('RAM', $Sis.Ram), @('Monitör', $Sis.Ekran),
      @('Güç planı', $Sis.PlanAd), @('Donanım GPU zamanlaması', $Sis.Hags), @('İnternet', "$($Sis.Baglanti), $($Sis.Ag)"), @('CS2', "$($Sis.Cs2) $(if ($Sis.Cs2Disk) { "($($Sis.Cs2Disk))" })"), @('CS2 grafik', $Sis.Cs2Grafik))) {
    if ($satir[1]) { [void]$h.Append("<tr><td>$(HtmlKac $satir[0])</td><td>$(HtmlKac $satir[1])</td></tr>") }
  }
  [void]$h.Append('</table>')
  if ($Yapilanlar.Count) {
    [void]$h.Append('<h2>Yapılan düzeltmeler</h2><ul>')
    foreach ($y in $Yapilanlar) { [void]$h.Append("<li>$(HtmlKac $y)</li>") }
    [void]$h.Append("</ul><p class='n'>Hepsini geri almak için klasördeki <b>GERI_AL.bat</b> dosyasına çift tıkla. Kayıt: $(HtmlKac $Log)</p>")
  }
  if ($Elle.Count) {
    [void]$h.Append('<h2>Senin yapman gerekenler</h2><p class="n">Bunları program yapamaz (BIOS, sürücü, donanım, oyun içi ayar):</p><ol>')
    foreach ($e in $Elle) { [void]$h.Append("<li>$(HtmlKac $e)</li>") }
    [void]$h.Append('</ol>')
  }
  [void]$h.Append('<h2>Tarama sonuçları</h2>')
  foreach ($b in ($Bulgular | Sort-Object Seviye -Descending)) {
    [void]$h.Append("<div class='k'><span class='b' style='background:$($renk[$b.Seviye])'>$($etiket[$b.Seviye])</span><b>$(HtmlKac $b.Baslik)</b>")
    if ($b.Detay) { [void]$h.Append("<div class='d'>$(HtmlKac $b.Detay)</div>") }
    if ($b.Oneri) { [void]$h.Append("<div class='o'>$(HtmlKac $b.Oneri)</div>") }
    [void]$h.Append('</div>')
  }
  [void]$h.Append('</body></html>')
  [IO.File]::WriteAllText($dosya, $h.ToString(), (New-Object Text.UTF8Encoding $true))
  if (-not $Acma) { Start-Process $dosya }
  $dosya
}

# ---------- ana akış ----------
Yaz ''
Yaz "  CS2 FPS OPTIMIZER $Surum" 'Cyan'
Yaz '  Tarar, düzeltir, her değişikliği yedekler (GERI_AL ile hepsi geri alınır).' 'DarkGray'
Yaz ''
if ($Mod -eq 'geri') { GeriAl }
else {
  SteamBul
  Tara
  Ozet
  if ($Mod -eq 'tektus') {
    if (-not $Admin -and -not $Deneme) { Yaz ''; Yaz 'Yönetici izni yok, düzeltme yapılamadı. Pencereyi kapat, CS2_FPS_OPTIMIZE dosyasına tekrar çift tıkla ve çıkan pencerede EVET de.' 'Red' }
    else {
      if (Get-Process cs2) { Yaz ''; Yaz 'CS2 açık! En iyi sonuç için önce oyunu kapat.' 'Yellow' }
      Yaz ''
      Yaz 'Düzeltmeleri uygulamak için ENTER''a bas (vazgeçmek için pencereyi kapat).' 'White'
      if (-not $Deneme) { [void](Read-Host) }
      Duzelt
    }
  }
  $rapor = Rapor
  if ($Elle.Count) {
    Yaz ''
    Yaz 'SENİN YAPMAN GEREKENLER (program bunları yapamaz):' 'Yellow'
    $i = 0; foreach ($e in $Elle) { $i++; Yaz "  $i) $e" 'Yellow' }
  }
  Yaz ''
  Yaz "Rapor: $rapor" 'Cyan'
  if ($YenidenBaslat) { Yaz 'Bilgisayarı yeniden başlat.' 'Magenta' }
  elseif ($Mod -eq 'tektus' -and $Yapilanlar.Count) { Yaz 'Bitti. CS2''yi açıp dene; en iyi sonuç için bilgisayarı bir kez yeniden başlat.' 'Green' }
}
