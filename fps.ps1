# CS2 FPS Optimizasyon Aracı
# Tek tuşla: sistemi tarar, FPS düşüşü ve drop'a yol açan Windows / CS2 ayarlarını düzeltir.
# Her değişiklik Masaüstü\CS2_FPS\yedek.json dosyasına yedeklenir; GERI_AL.bat hepsini eski haline döndürür.
# Programları kapatmaz, sürücü kurmaz, BIOS'a dokunmaz, internetten bir şey indirmez.
param(
  [ValidateSet('tektus', 'tara', 'geri', 'drop', 'ping')][string]$Mod = 'tektus',
  [switch]$Deneme,   # hiçbir şeyi değiştirmez, sadece ne yapacağını yazar (test için)
  [int]$IzleSn = 0,  # test için: CS2'yi beklemeden bu kadar saniye oyun içi ölçüm yapar
  [switch]$Acma,     # raporu tarayıcıda açma
  [string]$Cikti = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'CS2_FPS')
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$Surum = '1.2'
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
          if ($script:Tampon) { 'cl_net_buffer_ticks 1                          // ping sicramasi / paket kaybinda takilmayi yumusatir' }
          if ($script:EnIyiRole) { "mm_dedicated_search_maxping $([math]::Max(80, [math]::Ceiling(($script:EnIyiRole.Ping + 40) / 10) * 10))                 // uzak, yuksek pingli sunuculara dusme" }
          'echo "CS2 FPS Optimizer ayarlari yuklendi"'
        ) -join "`r`n"
        DosyaYaz (Join-Path $Sis.Cfg 'cs2fps.cfg') ($cfg + "`r`n")
        $ae = Join-Path $Sis.Cfg 'autoexec.cfg'
        $aeMetin = if (Test-Path -LiteralPath $ae) { [IO.File]::ReadAllText($ae) } else { '' }
        if ($aeMetin -notmatch '(?m)^\s*exec\s+cs2fps') { DosyaYaz $ae ($(if ($aeMetin.Trim()) { $aeMetin.TrimEnd() + "`r`n" } else { '' }) + "exec cs2fps`r`n") }
        Tamam "CS2 ayar dosyası eklendi: sağ üstte FPS / ping / paket kaybı göstergesi, menüde FPS sınırı$(if ($script:Tampon) { ', paket kaybı arabelleği 1 (cl_net_buffer_ticks)' })."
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

# ---------- drop: FPS sayacı düşmeden gelen anlık takılma ----------
# FPS sayacı ortalama gösterir: ağdaki sıçrama/kayıp ve sürücü kaynaklı kısa kilitlenmeler onu kırmızıya çevirmez.
$GucUsb = @('2a737441-1930-4402-8d77-b2bebba308a3', '48e6b7a6-50f5-4782-a5d4-53bb8f07e226')    # USB seçmeli askıya alma
$GucPcie = @('501a4d13-42af-4429-9fd1-a8218c268e20', 'ee12f906-d277-404b-b6da-e5fa1a576df5')   # PCI Express bağlantı durumu güç yönetimi
$GucWifi = @('19cbb8fa-5279-450e-9fac-8a3d5fedd0c1', '12bbebe6-58d6-4636-95bb-3217ef867c1a')   # kablosuz bağdaştırıcı güç tasarrufu
$NicSinif = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
# ağ kartı güç tasarrufu (Realtek, Intel, Killer, USB): hepsinde 0 = kapalı
$NicTasarruf = @('*EEE', 'AdvancedEEE', 'EEELinkAdvertisement', 'EnableGreenEthernet', 'GreenEthernet', 'GigaLite', 'PowerSavingMode', 'ULPMode', '*SelectiveSuspend')

function PingAt($p, [string]$hedef, [int]$ms) { try { $r = $p.Send($hedef, $ms); if ($r.Status -eq 'Success') { [int]$r.RoundtripTime } else { -1 } } catch { -1 } }
function Ortanca($d) { $s = @($d | Sort-Object); if (-not $s.Count) { return 0 }; $s[[int][math]::Floor($s.Count / 2)] }
# DPC + kesme yüzdesi (dil bağımsız sayaç); -1 = okunamadı
function PerfOrnek { $p = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'"; if ($p) { [int]$p.PercentDPCTime + [int]$p.PercentInterruptTime } else { -1 } }
function KablosuzMu($k) { $k.PhysicalMediaType -match '802\.11' -or $k.InterfaceDescription -match 'Wi-?Fi|Wireless|WLAN|802\.11' }
function DropKartlar { @(Get-NetAdapter -Physical | Where-Object { $_.Status -eq 'Up' }) }
function TusVar { try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq 'Enter') { return $true } } } catch {}; $false }

function GucOku([string]$alt, [string]$ayar) {
  $h = @([regex]::Matches((@(powercfg /q SCHEME_CURRENT $alt $ayar) -join "`n"), '0x([0-9a-fA-F]{8})') | ForEach-Object { [Convert]::ToInt32($_.Groups[1].Value, 16) })
  if ($h.Count -ge 2) { [pscustomobject]@{ AC = $h[$h.Count - 2]; DC = $h[$h.Count - 1] } }   # son iki değer: prizde, pilde
}
function GucAyarla([string[]]$g, [int]$hedef, [string]$mesaj, [string]$zaten) {
  $simdi = GucOku $g[0] $g[1]
  if (-not $simdi) { return $false }
  if ($simdi.AC -eq $hedef -and $simdi.DC -eq $hedef) { Zaten $zaten; return $false }
  $plan = (AktifPlan).Guid
  YedekEkle @{ Anahtar = "guc|$plan|$($g[1])"; Tur = 'guc'; Plan = $plan; Alt = $g[0]; Ayar = $g[1]; AC = $simdi.AC; DC = $simdi.DC }
  if (-not $Deneme) { [void](powercfg /setacvalueindex $plan $g[0] $g[1] $hedef); [void](powercfg /setdcvalueindex $plan $g[0] $g[1] $hedef) }
  Tamam $mesaj; $true
}

function NicDegisecek($k) {
  foreach ($p in @(Get-NetAdapterAdvancedProperty -Name $k.Name)) {
    $gecerli = @($p.ValidRegistryValues | ForEach-Object { [string]$_ }); $simdi = [string](@($p.RegistryValue)[0])
    $hedef = $null
    if ($NicTasarruf -contains $p.RegistryKeyword) { $hedef = '0' }
    elseif ((KablosuzMu $k) -and $p.RegistryKeyword -match '^\*?RoamAggressiveness$') {   # Wi-Fi'nin oyun ortasında başka ağ araması
      $hedef = @($gecerli | Where-Object { $_ -match '^\d+$' } | Sort-Object { [int]$_ } | Select-Object -First 1)[0]
    }
    if ($null -ne $hedef -and $simdi -ne $hedef -and $gecerli -contains $hedef) { [pscustomobject]@{ Kw = $p.RegistryKeyword; Ad = $p.DisplayName; Eski = $simdi; Hedef = $hedef } }
  }
}
function NicSinifYolu($k) {
  foreach ($a in @(Get-ChildItem -LiteralPath $NicSinif)) {
    if ($a.PSChildName -match '^\d{4}$' -and (Get-ItemProperty -LiteralPath $a.PSPath -Name NetCfgInstanceId).NetCfgInstanceId -eq $k.InterfaceGuid) { return "$NicSinif\$($a.PSChildName)" }
  }
}

function DropTara {
  Yaz ''
  Yaz 'Drop testi: modem ve internet 15 saniye ölçülüyor...' 'Cyan'
  $script:DropAg = DropKartlar
  $gw = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object RouteMetric | Select-Object -First 1).NextHop
  $Sis.Modem = $gw
  $ping = New-Object System.Net.NetworkInformation.Ping; $m = @(); $n = @(); $dpc = 0
  for ($i = 0; $i -lt 40; $i++) {
    if ($gw) { $m += PingAt $ping $gw 500 }
    $n += PingAt $ping '1.1.1.1' 1000
    if ($i % 8 -eq 0) { $dpc = [math]::Max($dpc, (PerfOrnek)) }
    Start-Sleep -Milliseconds 200
  }
  $mOk = @($m | Where-Object { $_ -ge 0 }); $nOk = @($n | Where-Object { $_ -ge 0 })
  $mKayip = $m.Count - $mOk.Count; $nKayip = $n.Count - $nOk.Count
  $mMax = [int]($mOk | Measure-Object -Maximum).Maximum; $nMax = [int]($nOk | Measure-Object -Maximum).Maximum; $nMed = Ortanca $nOk
  $Sis.DropTest = "modem ($gw): ortanca $(Ortanca $mOk) ms, en kötü $mMax ms, kayıp $mKayip/$($m.Count) · internet: ortanca $nMed ms, en kötü $nMax ms, kayıp $nKayip/$($n.Count)"
  if ($gw -and ($mKayip -ge 2 -or $mMax -ge 50)) { Bulgu 3 'Modem ile bilgisayar arasında takılma var' $Sis.DropTest 'Drop ev içinden: Wi-Fi ise kablo kullan; kabloysa kabloyu ve modem portunu değiştir.'; $script:Tampon = $true }
  elseif ($gw -and ($mKayip -eq 1 -or $mMax -ge 20)) { Bulgu 2 'Modem bağlantısında hafif sıçrama var' $Sis.DropTest 'Oyun içi ölçüm netleştirecek.' }
  if ($nKayip -ge 2 -or ($nOk.Count -and $nMax - $nMed -ge 50)) { Bulgu 3 'İnternet hattında sıçrama / paket kaybı var' $Sis.DropTest 'FPS düşmeden gelen drop''un tipik sebebi.'; $script:Tampon = $true }
  elseif ($nKayip -eq 1) { Bulgu 2 'İnternette tek paket kaybı görüldü' $Sis.DropTest ''; $script:Tampon = $true }
  elseif (-not ($gw -and ($mKayip -or $mMax -ge 20))) { Bulgu 0 "Kısa testte modem ve internet temiz ($($Sis.DropTest))" }
  if ($dpc -ge 5) { Bulgu 3 "Sürücü gecikmesi yüksek (boştayken %$dpc)" 'Bir sürücü (genelde ağ, ses veya USB) işlemciyi anlık kilitliyor: FPS sayacına yansımayan takılma yapar.' 'Ağ kartı, ses ve yonga seti (chipset) sürücülerini anakart/laptop üreticisinin sitesinden güncelle.' }

  foreach ($k in $script:DropAg) {
    if (KablosuzMu $k) {
      $w = "$(netsh wlan show interfaces)"
      if ($w -match '(?:Signal|Sinyal)\s*:\s*(\d+)\s*%' -and [int]$Matches[1] -lt 70) { Bulgu 2 "Wi-Fi sinyali zayıf (%$($Matches[1]))" 'Zayıf sinyal anlık kayıp ve ping sıçraması yapar.' 'Modeme yaklaş ya da kablo kullan.' }
      if ($w -match '(?:Channel|Kanal)\s*:\s*(\d+)' -and [int]$Matches[1] -le 14) { Bulgu 2 '2.4 GHz Wi-Fi kullanılıyor' 'Komşu ağlar, bluetooth ve mikrodalga ile karışır; anlık ping sıçraması yapar.' 'Modemin 5 GHz ağına bağlan (adı genelde sonu -5G olan ağ).' }
    } elseif ($k.ReceiveLinkSpeed -and $k.ReceiveLinkSpeed -le 100000000) { Bulgu 2 "Kablolu bağlantı $($k.LinkSpeed) hızında" 'Gigabit kart 100 Mbps''de çalışıyorsa kablo ya da modem portu arızalı olabilir.' 'Kabloyu değiştir (Cat5e/Cat6), modemde başka porta tak.' }
    $deg = @(NicDegisecek $k)
    if ($deg.Count) { Bulgu 2 "Ağ kartında güç tasarrufu açık ($($k.Name))" (($deg | ForEach-Object { "$($_.Ad) ($($_.Kw)) = $($_.Eski)" }) -join "`n") 'Kapatılacak (internet birkaç saniye kesilip geri gelir).' }
  }
  $u = GucOku $GucUsb[0] $GucUsb[1]
  if ($u -and $u.AC -ne 0) { Bulgu 1 'USB seçmeli askıya alma açık' 'Fare, klavye veya kulaklık anlık uykuya geçip takılma yapabilir.' 'Kapatılacak.' }
  $p = GucOku $GucPcie[0] $GucPcie[1]
  if ($p -and $p.AC -ne 0) { Bulgu 1 'PCI Express güç tasarrufu açık' 'Ekran kartı ve ağ kartı tasarruftan uyanırken anlık gecikme olur.' 'Kapatılacak.' }
  ElleEkle 'Steam > Ayarlar > İndirmeler: "Oyun oynarken indirmeye izin ver" KAPALI olsun.'
  ElleEkle 'Oynarken evde biri film izliyor, bir şey indiriyor ya da yayın açıyorsa modem dolar ve drop yapar. Drop saatlerini rapordakilerle karşılaştır.'
  if (-not $script:Tampon) { ElleEkle 'Drop anında sağ üstte kayıp (loss) kırmızı oluyorsa: CS2 > Ayarlar > Oyun > paket kaybı arabelleği (buffering) = 1 paket.' }
}

function DropDuzelt {
  Yaz ''
  Yaz '---------------- DROP DÜZELTMELERİ ----------------' 'Cyan'
  if (Get-Process cs2) { Olmadi 'CS2 açık: ağ kartı ayarları atlandı (internet birkaç saniye kesilir). Oyunu kapatıp aracı tekrar çalıştır.' }
  else {
    foreach ($k in $script:DropAg) {
      try {
        $degisen = @()
        foreach ($d in @(NicDegisecek $k)) {
          YedekEkle @{ Anahtar = "nic|$($k.InterfaceDescription)|$($d.Kw)"; Tur = 'nic'; Kart = $k.InterfaceDescription; Kw = $d.Kw; Ad = $d.Ad; Deger = $d.Eski }
          if (-not $Deneme) { Set-NetAdapterAdvancedProperty -InterfaceDescription $k.InterfaceDescription -RegistryKeyword $d.Kw -RegistryValue $d.Hedef -NoRestart -ErrorAction Stop }
          $degisen += $d.Ad
        }
        $sy = NicSinifYolu $k
        if ($sy -and (RegYaz $sy 'PnPCapabilities' 24 'DWord')) { $degisen += 'Windows''un ağ kartını uyutması' }
        if ($degisen.Count) {
          if (-not $Deneme) { Yaz '  Ağ kartı yeniden başlatılıyor, internet birkaç saniye kesilecek...' 'DarkGray'; Restart-NetAdapter -InterfaceDescription $k.InterfaceDescription -Confirm:$false -ErrorAction Stop }
          Tamam "Ağ kartı güç tasarrufu kapatıldı ($($k.Name)): $($degisen -join ', ')."
        } else { Zaten "Ağ kartı ($($k.Name)) güç tasarrufu zaten kapalı." }
      } catch { Olmadi "Ağ kartı $($k.Name): $($_.Exception.Message)" }
    }
  }
  try {
    $a = GucAyarla $GucUsb 0 'USB seçmeli askıya alma kapatıldı (fare/kulaklık anlık uyumaz).' 'USB askıya alma zaten kapalı.'
    $b = GucAyarla $GucPcie 0 'PCI Express güç tasarrufu kapatıldı.' 'PCI Express güç tasarrufu zaten kapalı.'
    $c = $false
    if (@($script:DropAg | Where-Object { KablosuzMu $_ }).Count) { $c = GucAyarla $GucWifi 0 'Wi-Fi güç tasarrufu kapatıldı (En yüksek performans).' 'Wi-Fi güç tasarrufu zaten kapalı.' }
    if (($a -or $b -or $c) -and -not $Deneme) { [void](powercfg /setactive SCHEME_CURRENT) }
  } catch { Olmadi "Güç ayarları: $($_.Exception.Message)" }
}

# ardışık kötü ölçümleri tek olaya toplar (aradaki 3 iyi ölçüm aynı olay sayılır)
function Olaylar($ornekler, [scriptblock]$kotu, [string]$alan) {
  $liste = New-Object System.Collections.ArrayList; $son = $null; $bosluk = 99
  foreach ($o in $ornekler) {
    if (& $kotu $o) {
      $v = $o.$alan
      if ($son -and $bosluk -le 3) { $son.Adet++; if ($v -lt 0 -or ($son.Kotu -ge 0 -and $v -gt $son.Kotu)) { $son.Kotu = $v } }
      else { $son = @{ Bas = $o.Z; Kotu = $v; Adet = 1 }; [void]$liste.Add($son) }
      $bosluk = 0
    } else { $bosluk++ }
  }
  $liste
}
function OlayMetin($olaylar, [string]$birim) {
  $s = @($olaylar | Select-Object -First 12 | ForEach-Object { '{0:HH:mm:ss}  {1}' -f $_.Bas, $(if ($_.Kotu -lt 0) { 'bağlantı koptu (paket kaybı)' } else { "$($_.Kotu) $birim" }) })
  if ($olaylar.Count -gt 12) { $s += "... ve $($olaylar.Count - 12) kez daha" }
  $s -join "`n"
}

function Izle {
  Yaz ''
  Yaz '================ OYUN İÇİ ÖLÇÜM ================' 'Cyan'
  if ($IzleSn -le 0) {
    Yaz 'Şimdi CS2''yi aç ve 1-2 maç normal oyna. Bu pencereyi KAPATMA (alta alabilirsin).' 'White'
    Yaz 'Program oyun boyunca modemi, interneti ve sürücüleri izler, drop anlarını saatiyle yazar.' 'White'
    Yaz 'Oyunu kapatınca rapor kendiliğinden açılır. Ölçüm istemiyorsan ENTER''a bas.' 'DarkGray'
    while (-not (Get-Process cs2)) { if (TusVar) { return }; Start-Sleep -Milliseconds 500 }
    Yaz 'CS2 açıldı, ölçüm başladı (bitirmek için oyunu kapat ya da burada ENTER).' 'Green'
  }
  try { (Get-Process -Id $PID).PriorityClass = 'BelowNormal' } catch {}
  $gw = $Sis.Modem; $ping = New-Object System.Net.NetworkInformation.Ping
  $orn = New-Object System.Collections.ArrayList; $dpcOrn = New-Object System.Collections.ArrayList; $yeni = New-Object System.Collections.ArrayList
  $gormus = @{}; $cpuOnce = @{}; $cpuAgir = @{}; $cekirdek = [Environment]::ProcessorCount
  foreach ($p in (Get-Process)) { $gormus[$p.Name] = $true; if ($p.CPU) { $cpuOnce[$p.Id] = $p.CPU } }
  $gurultu = '^(conhost|svchost|RuntimeBroker|backgroundTaskHost|SearchProtocolHost|SearchFilterHost|WmiPrvSE|dllhost|smartscreen|taskhostw|audiodg|WerFault|consent|steamwebhelper|msedgewebview2|CompPkgSrv|powershell|cs2)$'
  $sure = [Diagnostics.Stopwatch]::StartNew(); $sonCpu = 0.0; $tur = 0; $mK = 0; $nK = 0
  $sonB = AgBayt; $sonT = 0.0; $hiz = 0   # bu bilgisayarın kendi internet trafiği (KB/s)
  $valve = New-Object System.Collections.ArrayList; $vp = '-'   # en yakın Valve sunucusuna ping (oyun pingine en yakın değer)
  while ($true) {
    $tur++
    $m = if ($gw) { PingAt $ping $gw 400 } else { $null }
    $n = PingAt $ping '1.1.1.1' 800
    if ($script:EnIyiRole -and $tur % 4 -eq 2) { $vp = PingAt $ping $script:EnIyiRole.Ip 800; if ($vp -ge 0) { [void]$valve.Add($vp) } }
    if ($tur % 2 -eq 1) { $b = AgBayt; $t = $sure.Elapsed.TotalSeconds; if ($t -gt $sonT) { $hiz = [math]::Round(($b - $sonB) / ($t - $sonT) / 1KB) }; $sonB = $b; $sonT = $t }
    [void]$orn.Add([pscustomobject]@{ Z = Get-Date; M = $m; N = $n; H = $hiz })
    if ($null -ne $m -and $m -lt 0) { $mK++ }; if ($n -lt 0) { $nK++ }
    if ($tur % 5 -eq 0) { $d = PerfOrnek; if ($d -ge 0) { [void]$dpcOrn.Add([pscustomobject]@{ Z = Get-Date; D = $d }) } }
    if ($tur % 30 -eq 0) {
      $gecen = $sure.Elapsed.TotalSeconds - $sonCpu; $sonCpu = $sure.Elapsed.TotalSeconds
      foreach ($p in (Get-Process)) {
        if (-not $gormus.ContainsKey($p.Name)) { $gormus[$p.Name] = $true; if ($p.Name -notmatch $gurultu) { [void]$yeni.Add("$(Get-Date -Format 'HH:mm:ss')  $($p.Name)") } }
        if ($p.CPU -and $cpuOnce.ContainsKey($p.Id) -and $p.Name -notmatch '^(Idle|System|dwm|audiodg|powershell|cs2)$' -and $gecen -gt 0) {
          $y = [math]::Round(($p.CPU - $cpuOnce[$p.Id]) / $gecen / $cekirdek * 100)
          if ($y -ge 10 -and (-not $cpuAgir.ContainsKey($p.Name) -or $cpuAgir[$p.Name] -lt $y)) { $cpuAgir[$p.Name] = $y }
        }
        if ($p.CPU) { $cpuOnce[$p.Id] = $p.CPU }
      }
    }
    $mYaz = if ($null -eq $m) { '-' } elseif ($m -lt 0) { 'YOK' } else { $m }; $nYaz = if ($n -lt 0) { 'YOK' } else { $n }
    Write-Host -NoNewline ("`r  {0:hh\:mm\:ss}  modem {1,4} ms  internet {2,4} ms  kayıp: modem {3}, internet {4}  Valve {6,4} ms  bu PC {5,5} KB/s   " -f $sure.Elapsed, $mYaz, $nYaz, $mK, $nK, $hiz, $(if ("$vp" -eq '-1') { 'YOK' } else { $vp }))
    if ($IzleSn -gt 0) { if ($sure.Elapsed.TotalSeconds -ge $IzleSn) { break } }
    elseif (-not (Get-Process cs2)) { break }
    if (TusVar) { break }
    Start-Sleep -Milliseconds 300
  }
  Write-Host ''
  try { (Get-Process -Id $PID).PriorityClass = 'Normal' } catch {}

  $mOk = @($orn | Where-Object { $null -ne $_.M -and $_.M -ge 0 } | ForEach-Object { $_.M }); $nOk = @($orn | Where-Object { $_.N -ge 0 } | ForEach-Object { $_.N })
  $mMed = Ortanca $mOk; $nMed = Ortanca $nOk; $mSinir = [math]::Max(25, $mMed * 4); $nSinir = $nMed + 45
  $mOlay = @(Olaylar $orn { param($o) $null -ne $o.M -and ($o.M -lt 0 -or $o.M -gt $mSinir) } 'M')
  $nOlay = @(Olaylar $orn { param($o) ($o.N -lt 0 -or $o.N -gt $nSinir) -and -not ($null -ne $o.M -and ($o.M -lt 0 -or $o.M -gt $mSinir)) } 'N')
  $dOlay = @(Olaylar $dpcOrn { param($o) $o.D -ge 5 } 'D')
  $dk = [math]::Round($sure.Elapsed.TotalMinutes, 1)
  $Sis.Oyun = "$dk dk · modem ortanca $mMed ms, internet ortanca $nMed ms$(if ($valve.Count) { ", Valve ($($script:EnIyiRole.Ad)) ortanca $(Ortanca $valve) ms, en kötü $([int]($valve | Measure-Object -Maximum).Maximum) ms" }) · kayıp: modem $mK, internet $nK / $($orn.Count) ölçüm"
  if ($dk -lt 3) { Bulgu 1 'Oyun içi ölçüm kısa sürdü' "$dk dakika" 'Güvenilir sonuç için aracı tekrar çalıştırıp en az 1 maç oyna.' }
  $sebep = $false
  if ($mOlay.Count -ge 2) {
    $sebep = $true
    $oneri = if ($Sis.Baglanti -eq 'Wi-Fi') { 'Wi-Fi takılıyor: kabloyla bağlan. Olmuyorsa modeme yaklaş, 5 GHz ağa geç, modemi yeniden başlat.' } else { 'Kablo ya da modem portu sorunlu: kabloyu değiştir, modemde başka porta tak, modemi yeniden başlat.' }
    Bulgu 3 "DROP SEBEBİ: EV İÇİ BAĞLANTI (modem ile bilgisayar arası), $($mOlay.Count) kez" (OlayMetin $mOlay 'ms') $oneri
  }
  if ($nOlay.Count -ge 2) {
    $sebep = $true
    # sıçrama anında bu bilgisayar 500 KB/s üstü veri aktarıyor muydu?
    $kendi = @($nOlay | Select-Object -First 60 | Where-Object { $b = $_.Bas; @($orn | Where-Object { [math]::Abs(($_.Z - $b).TotalSeconds) -le 3 -and $_.H -ge 500 }).Count })
    if ($kendi.Count * 2 -ge [math]::Min(60, $nOlay.Count)) {
      Bulgu 3 "DROP SEBEBİ: BU BİLGİSAYARIN KENDİ İNTERNET KULLANIMI ($($kendi.Count)/$($nOlay.Count) sıçramada)" (OlayMetin $kendi 'ms') 'Ping sıçradığı anlarda bu bilgisayar 500 KB/s üstü veri aktarıyordu (Steam/Epic güncellemesi, OneDrive, tarayıcı, Discord yayını vb.). Oynarken bunları kapat ya da duraklat; Steam > Ayarlar > İndirmeler: "Oyun oynarken indirmeye izin ver" kapalı olsun.'
    } elseif ($script:Sisme -ge 40) {
      Bulgu 3 "DROP SEBEBİ: EVDEKİ DİĞER CİHAZLAR (modem dolunca ping şişiyor), $($nOlay.Count) kez" (OlayMetin $nOlay 'ms') 'Bu bilgisayar o anlarda internet kullanmıyordu ve modem yük altında pingi şişiriyor: evde başka biri video izleyince, indirince ya da yayın açınca drop oluyor. Modemde QoS''u aç ve bu bilgisayara öncelik ver; olmuyorsa oynarken diğer cihazlar ağır kullanım yapmasın.'
    } else {
      $script:HatOlaylari = (@($nOlay | Select-Object -First 8 | ForEach-Object { '{0:dd.MM HH:mm:ss}' -f $_.Bas }) -join ', ')
      Bulgu 3 "DROP SEBEBİ: İNTERNET HATTI (modem sağlam, dışarısı sıçrıyor), $($nOlay.Count) kez" (OlayMetin $nOlay 'ms') 'Oynarken evde indirme, video, yayın veya güncelleme varsa drop yapar. Modemi yeniden başlat. Sürerse internet sağlayıcını ara: "ping sıçraması ve paket kaybı var" de, bu saatleri söyle.'
    }
  }
  if ($dOlay.Count -ge 2) {
    $sebep = $true
    Bulgu 3 "DROP SEBEBİ: SÜRÜCÜ GECİKMESİ (DPC), $($dOlay.Count) kez" (OlayMetin $dOlay '%') 'Bir sürücü işlemciyi anlık kilitliyor, FPS sayacına yansımadan takılma yapar. Ağ kartı, ses ve yonga seti (chipset) sürücülerini üreticinin sitesinden güncelle; sürerse LatencyMon ile hangi sürücü olduğuna bakılır.'
  }
  if ($cpuAgir.Count) { Bulgu 2 'Oyun sırasında işlemciyi yiyen programlar' (($cpuAgir.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "$($_.Key): %$($_.Value)" }) -join "`n") 'Oynarken bunları kapat.' }
  if ($yeni.Count) { Bulgu 1 'Oyun sırasında açılan programlar' ((@($yeni) | Select-Object -First 15) -join "`n") 'Drop saatleriyle aynıysa sebep bu program olabilir (güncelleme, virüs taraması, yedekleme).' }
  if (-not $sebep) {
    Bulgu 0 'Oyun boyunca modem, internet ve sürücüler temiz' $Sis.Oyun
    ElleEkle 'Oyun içi ölçüm temiz: drop bu bilgisayarın ağından değil. Drop anında sağ üstte ping veya kayıp kırmızıysa sorun Valve sunucusu ya da yol (rota): başka bölgede oyna. Hiçbiri kırmızı değilse fareyi 1000 Hz yap ve CS2 dosyalarını doğrula (Steam > CS2 > Özellikler > Yüklü dosyalar > Doğrula).'
  }
}

# ---------- ping: internetten gelen anlık ping sıçraması ----------
$QosAd = 'CS2 Ping Onceligi'
$GorevAd = 'CS2 WiFi Koruma'
$GorevDosya = Join-Path $env:ProgramData 'CS2FPS\wifi_koruma.ps1'
$GorevMetin = @'
# CS2 Wi-Fi koruma (CS2 FPS Optimizer). CS2 acikken Wi-Fi'nin arka plan ag taramasini durdurur
# (dakikada bir gelen ping sicramasini keser); oyun kapaninca ya da Wi-Fi koparsa geri acar.
# Kaldirmak icin GERI_AL.bat.
function Kartlar { @(Get-NetAdapter -Physical | Where-Object { $_.PhysicalMediaType -match '802\.11' -or $_.InterfaceDescription -match 'Wi-?Fi|Wireless|WLAN|802\.11' }) }
function Ayarla([string]$d) { foreach ($k in Kartlar) { [void](netsh wlan set autoconfig enabled=$d interface="$($k.Name)") } }
Ayarla 'yes'; $kapali = $false; $oyunSure = 0
while ($true) {
  $oyun = [bool](Get-Process cs2 -ErrorAction SilentlyContinue)
  $bagli = [bool](@(Kartlar | Where-Object { $_.Status -eq 'Up' }).Count)
  if ($oyun -and $bagli) { $oyunSure += 5 } else { $oyunSure = 0 }
  if (-not $kapali -and $oyunSure -ge 20) { Ayarla 'no'; $kapali = $true }
  elseif ($kapali -and (-not $oyun -or -not $bagli)) { Ayarla 'yes'; $kapali = $false }
  Start-Sleep -Seconds 5
}
'@

function AgBayt { $t = 0.0; foreach ($s in @(Get-NetAdapterStatistics | Where-Object { @($script:DropAg | ForEach-Object { $_.Name }) -contains $_.Name })) { $t += [double]$s.ReceivedBytes + [double]$s.SentBytes }; $t }

# hattı 4 paralel bağlantıyla doldurur, bu sırada ping ölçer (modem yük altında pingi ne kadar şişiriyor)
function YukTesti([string]$tur) {
  $curl = (Get-Command curl.exe).Source
  $arg = if ($tur -eq 'indirme') { '-s -o NUL --max-time 9 https://speed.cloudflare.com/__down?bytes=50000000' }
  else { "-s -o NUL --max-time 9 -X POST -H `"Content-Type: application/octet-stream`" --data-binary `"@$script:YukDosya`" https://speed.cloudflare.com/__up" }
  $b0 = AgBayt; $sure = [Diagnostics.Stopwatch]::StartNew()
  $ps = @(1..4 | ForEach-Object { Start-Process -FilePath $curl -ArgumentList $arg -WindowStyle Hidden -PassThru })
  Start-Sleep -Milliseconds 1500
  $ping = New-Object System.Net.NetworkInformation.Ping; $r = @()
  while ($sure.Elapsed.TotalSeconds -lt 9 -and @($ps | Where-Object { -not $_.HasExited }).Count) { $r += PingAt $ping '1.1.1.1' 1500; Start-Sleep -Milliseconds 200 }
  $sn = $sure.Elapsed.TotalSeconds; $b1 = AgBayt
  $ps | Where-Object { -not $_.HasExited } | Stop-Process -Force
  $ok = @($r | Where-Object { $_ -ge 0 })
  [pscustomobject]@{ Ping = (Ortanca $ok); Kayip = $r.Count - $ok.Count; Olcum = $r.Count; Mbps = [math]::Round(($b1 - $b0) * 8 / $sn / 1e6) }
}

function OzelIp([string]$ip) { $ip -match '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)' }
# aynı anda birçok adrese ping: her adres için ms ya da -1
function TopluPing([string[]]$ipler, [int]$ms = 1000) {
  $isler = @(foreach ($ip in $ipler) { (New-Object System.Net.NetworkInformation.Ping).SendPingAsync($ip, $ms) })
  try { [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$isler, $ms + 1500) } catch {}
  foreach ($g in $isler) { if ($g.Status -eq 'RanToCompletion' -and $g.Result.Status -eq 'Success') { [int]$g.Result.RoundtripTime } else { -1 } }
}

# Valve'in CS2 röle sunucuları (oyun trafiği bunlardan geçer): gerçek oyun pingi ve en yakın bölge
function RoleTesti {
  try { $cfg = Invoke-RestMethod 'https://api.steampowered.com/ISteamApps/GetSDRConfig/v1/?appid=730' -TimeoutSec 8 -UseBasicParsing } catch { $cfg = $null }
  $liste = @(foreach ($pr in @($cfg.pops.PSObject.Properties)) { $v = $pr.Value; if ($v.relays -and $v.desc) { [pscustomobject]@{ Ad = $v.desc; Ip = [string]$v.relays[0].ipv4; R = New-Object System.Collections.ArrayList } } })
  if (-not $liste.Count) { Bulgu 1 'Valve sunucu listesi alınamadı' 'Steam''e ulaşılamadı; oyun pingi 1.1.1.1 ile ölçülecek.'; return }
  for ($t = 0; $t -lt 5; $t++) { $s = @(TopluPing @($liste | ForEach-Object { $_.Ip })); for ($i = 0; $i -lt $liste.Count; $i++) { [void]$liste[$i].R.Add($s[$i]) }; Start-Sleep -Milliseconds 200 }
  $sonuc = @($liste | ForEach-Object { $ok = @($_.R | Where-Object { $_ -ge 0 }); if ($ok.Count) { [pscustomobject]@{ Ad = $_.Ad; Ip = $_.Ip; Ping = (Ortanca $ok); EnKotu = [int]($ok | Measure-Object -Maximum).Maximum } } } | Sort-Object Ping | Select-Object -First 6)
  if (-not $sonuc.Count) { Bulgu 1 'Valve sunucularına ping atılamadı' 'Ağ ping''i engelliyor olabilir.'; return }
  $script:EnIyiRole = $sonuc[0]
  $tablo = ($sonuc | ForEach-Object { "$($_.Ad): $($_.Ping) ms (en kötü $($_.EnKotu) ms)" }) -join "`n"
  $Sis.Valve = "en yakın $($sonuc[0].Ad) $($sonuc[0].Ping) ms"
  if ($sonuc[0].Ping -ge 80) { Bulgu 2 "En yakın Valve sunucusu bile $($sonuc[0].Ping) ms" $tablo 'Hat yavaş ya da trafik uzak yoldan gidiyor: modemi yeniden başlat, sürerse sağlayıcıya sor.' }
  else { Bulgu 0 "Valve sunucularına ping: $($Sis.Valve)" $tablo }
}

# hattı adım adım ölçer: sıçrama/kayıp hangi adımda başlayıp sona kadar sürüyor (modem, sağlayıcı yakın hat, sağlayıcı omurgası)
function RotaTesti {
  $hedef = '1.1.1.1'; $p = New-Object System.Net.NetworkInformation.Ping; $veri = New-Object byte[] 32; $adimlar = @()
  for ($ttl = 1; $ttl -le 20; $ttl++) {
    $ip = $null
    for ($d = 0; $d -lt 2 -and -not $ip; $d++) { try { $r = $p.Send($hedef, 900, $veri, (New-Object System.Net.NetworkInformation.PingOptions($ttl, $true))); if ("$($r.Status)" -in 'TtlExpired', 'Success') { $ip = "$($r.Address)" } } catch {} }
    $adimlar += [pscustomobject]@{ No = $ttl; Ip = $ip; R = New-Object System.Collections.ArrayList; Kayip = $null; Med = 0; Max = 0 }
    if ($ip -eq $hedef) { break }
  }
  $olc = @($adimlar | Where-Object { $_.Ip })
  if (-not $olc.Count) { Bulgu 1 'Hat analizi yapılamadı' 'Ağ ping''i engelliyor.'; return }
  for ($t = 0; $t -lt 15; $t++) { $s = @(TopluPing @($olc | ForEach-Object { $_.Ip })); for ($i = 0; $i -lt $olc.Count; $i++) { [void]$olc[$i].R.Add($s[$i]) }; Start-Sleep -Milliseconds 300 }
  # evdeki cihazlar: 1. adımdan başlayan ardışık özel adresler (sonrasındaki 10.x / 172.x adresler sağlayıcının iç ağıdır)
  $ev = 0; foreach ($a in $adimlar) { if ($a.Ip -and (OzelIp $a.Ip)) { $ev++ } else { break } }
  $satir = @()
  foreach ($a in $adimlar) {
    if (-not $a.Ip) { $satir += '{0,2}. (yanıt vermiyor, normal olabilir)' -f $a.No; continue }
    $ok = @($a.R | Where-Object { $_ -ge 0 }); $a.Kayip = [math]::Round(100 * ($a.R.Count - $ok.Count) / [math]::Max(1, $a.R.Count))
    $a.Med = Ortanca $ok; $a.Max = [int]($ok | Measure-Object -Maximum).Maximum
    $yer = if ($a.Ip -eq $Sis.Modem) { '  (modem)' } elseif ($a.No -le $ev) { '  (evdeki 2. cihaz)' } else { '' }
    if (-not $ok.Count) { $a.Kayip = $null; $satir +=('{0,2}. {1,-15} ping''e cevap vermiyor (router''larda normal){2}' -f $a.No, $a.Ip, $yer); continue }
    $satir += ('{0,2}. {1,-15} ortanca {2,3} ms  en kötü {3,4} ms  kayıp %{4}{5}' -f $a.No, $a.Ip, $a.Med, $a.Max, $a.Kayip, $yer)
  }
  $Sis.Rota = $satir -join "`n"
  $ozel = $ev
  if ($ozel -ge 2) { Bulgu 1 'Evde arka arkaya iki modem/router var (çift NAT)' 'Gecikmeyi biraz artırır; QoS ayarı internete bağlı olan cihazda değil, bu bilgisayarın bağlı olduğu cihazda yapılmalı.' 'Mümkünse tek cihaza indir (öndeki modemi "bridge" moduna al).' }
  # kalıcı sorun: bu adımdan hedefe kadar ölçülen HER adımda kayıp %10+ ya da 40 ms+ sıçrama (ara routerların ping'i geciktirmesi yanıltmasın)
  $olc = @($adimlar | Where-Object { $null -ne $_.Kayip }); $ilk = $null
  for ($i = 0; $i -lt $olc.Count; $i++) {
    $kalan = @($olc[$i..($olc.Count - 1)])
    if (@($kalan | Where-Object { $_.Kayip -ge 10 -or ($_.Max - $_.Med) -ge 40 }).Count -eq $kalan.Count) { $ilk = $olc[$i]; break }
  }
  if (-not $ilk) { Bulgu 0 'Hat analizi: modemden internete kadar her adım temiz (bu ölçümde)' $Sis.Rota; return }
  $script:RotaSorun = "$($ilk.No). adım ($($ilk.Ip)): kayıp %$($ilk.Kayip), en kötü $($ilk.Max) ms (ortanca $($ilk.Med) ms)"
  if ($ilk.No -le $ev) { Bulgu 3 'Hat analizi: sorun EV İÇİNDE başlıyor (modem / Wi-Fi / kablo)' "$script:RotaSorun`n`n$($Sis.Rota)" 'Kablo ile bağlan ya da kabloyu/portu değiştir; modemi 1 dakika kapatıp aç.' }
  else {
    $script:RotaIsp = $true
    $yer = if ($ilk.No -le $ozel + 2) { 'İNTERNET SAĞLAYICININ YAKIN HATTINDA (santral, sokak kablosu, hat profili)' } else { 'İNTERNET SAĞLAYICININ OMURGASINDA / ÇIKIŞINDA' }
    Bulgu 3 "Hat analizi: sorun $yer başlıyor" "$script:RotaSorun`n`n$($Sis.Rota)" 'Senin evinle ilgili değil. Modemi 1 dakika kapatıp aç; sürerse sağlayıcıyı ara ve rapordaki "İnternet sağlayıcına söyle" metnini oku.'
  }
}

# Wi-Fi kanal kalabalığı, bluetooth, VPN, ağ sürücüsü yaşı
function AgDetay {
  $wifi = @($script:DropAg | Where-Object { KablosuzMu $_ })
  if ($wifi.Count) {
    $w = "$(netsh wlan show interfaces)"
    if ($w -match '(?:Channel|Kanal)\s*:\s*(\d+)') {
      $kanal = [int]$Matches[1]; $hizlar = ''
      if ($w -match '(?:Receive rate|Alma hızı)[^:]*:\s*([\d.,]+)') { $hizlar = " · bağlantı hızı $($Matches[1]) Mbps" }
      $Sis.Wifi = "kanal $kanal ($(if ($kanal -le 14) { '2.4 GHz' } else { '5/6 GHz' }))$hizlar"
      $kanallar = @([regex]::Matches("$(netsh wlan show networks mode=bssid)", '(?:Channel|Kanal)\s*:\s*(\d+)') | ForEach-Object { [int]$_.Groups[1].Value })
      if ($kanallar.Count) {
        $komsu = if ($kanal -le 14) { @($kanallar | Where-Object { $_ -le 14 -and [math]::Abs($_ - $kanal) -le 4 }).Count - 1 } else { @($kanallar | Where-Object { $_ -eq $kanal }).Count - 1 }
        $bos = if ($kanal -le 14) { @(1, 6, 11) | Sort-Object { $k = $_; @($kanallar | Where-Object { $_ -le 14 -and [math]::Abs($_ - $k) -le 4 }).Count } | Select-Object -First 1 } else { $null }
        if ($komsu -ge 4) { Bulgu 2 "Wi-Fi kanalında kalabalık: $komsu komşu ağ aynı kanalı kullanıyor" $Sis.Wifi "Modem arayüzünden kablosuz kanalı $(if ($bos) { "$bos yap (en boş kanal)" } else { 'değiştir' }) ya da 5 GHz ağa geç." }
      }
      if ($kanal -le 14 -and @(Get-PnpDevice -Class Bluetooth -Status OK).Count) { ElleEkle 'Bluetooth kulaklık/kumanda 2.4 GHz Wi-Fi ile aynı frekansta çalışır ve ping sıçraması yapar: oynarken 5 GHz Wi-Fi ya da kablo kullan, bluetooth gerekmiyorsa kapat.' }
    }
  }
  $vpnDesen = 'TAP-Windows|WireGuard|Wintun|OpenVPN|Hamachi|Radmin|ZeroTier|Tailscale|NordLynx|ProtonVPN|WARP|Fortinet|AnyConnect|ExpressVPN|Surfshark|Windscribe|Mullvad|ExitLag|NoPing|WTFast|Psiphon|hotspot shield'
  $vpn = @(Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and ("$($_.InterfaceDescription) $($_.Name)" -match $vpnDesen) } | ForEach-Object { $_.InterfaceDescription })
  if ($vpn.Count) { Bulgu 2 'VPN / sanal ağ bağlantısı açık' ($vpn -join "`n") 'Oyun trafiği fazladan bir yoldan geçer, ping sıçrayabilir. Oynarken kapatıp karşılaştır (ExitLag/NoPing gibi araçlar bazen düzeltir bazen bozar).' }
  foreach ($k in $script:DropAg) {
    try {
      $tarih = [datetime]$k.DriverDate
      if ($k.DriverProvider -notmatch 'Microsoft' -and $tarih -lt (Get-Date).AddYears(-4)) {
        $nere = if ($k.InterfaceDescription -match 'Realtek') { 'realtek.com > Downloads (ya da anakart üreticisinin sitesi)' } elseif ($k.InterfaceDescription -match 'Intel') { 'Intel Driver & Support Assistant' } elseif ($k.InterfaceDescription -match 'Killer') { 'Killer Control Center / Intel sitesi' } else { 'anakart/laptop üreticisinin sitesi' }
        Bulgu 2 "Ağ kartı sürücüsü eski ($($tarih.ToString('yyyy')))" "$($k.InterfaceDescription), sürüm $($k.DriverVersion)" "Güncelle: $nere."
      }
    } catch {}
  }
}

# internet sağlayıcısını aramak için hazır metin (sadece sorun sağlayıcıdaysa)
function SikayetMetni {
  if (-not ($script:RotaIsp -or $script:HatOlaylari)) { return }
  $s = @('Merhaba, internetimde oyun oynarken ping anlık sıçrıyor ve paket kaybı oluyor. Evdeki bağlantıyı kontrol ettim, sorun hatta görünüyor.', '')
  if ($Sis.DropTest) { $s += "- Modem ile bilgisayar arası: $(($Sis.DropTest -split ' · ')[0])" }
  if ($script:RotaIsp) { $s += "- Adım adım hat ölçümü: sorun şurada başlıyor ve sona kadar sürüyor: $script:RotaSorun" }
  if ($script:HatOlaylari) { $s += "- Oyun sırasında modem pingi normalken internet pingi şu saatlerde sıçradı: $script:HatOlaylari" }
  if ($Sis.YukTesti) { $s += "- Yük testi: $($Sis.YukTesti)" }
  $s += '', 'Hattımın ve santral portumun kontrol edilmesini, hat profilinin (gürültü payı / SNR) düzeltilmesini, gerekirse teknisyen gönderilmesini istiyorum.'
  $script:Sikayet = $s -join "`n"
}

function PingTara {
  Yaz ''
  Yaz 'Ping testi: Valve sunucuları, hat adımları, arka plan trafiği ve modemin yük altındaki pingi ölçülüyor (~1 dakika, sonunda hat kısa süre dolacak)...' 'Cyan'
  RoleTesti
  RotaTesti
  AgDetay
  # 1) bu bilgisayar boştayken internet kullanıyor mu
  $b0 = AgBayt; Start-Sleep -Seconds 3; $kbs = [math]::Round(((AgBayt) - $b0) / 3 / 1KB)
  $Sis.ArkaTrafik = "boşta $kbs KB/s"
  $ipucu = @()
  $kutuphane = @($Sis.Steam, $(if ($Sis.Cs2) { Split-Path (Split-Path (Split-Path $Sis.Cs2)) }) | Where-Object { $_ } | Select-Object -Unique)
  foreach ($k in $kutuphane) {
    $ind = @(Get-ChildItem -LiteralPath (Join-Path $k 'steamapps\downloading') -Recurse -File | Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-5) })
    if ($ind.Count) { $ipucu += 'Steam şu an bir oyun indiriyor/güncelliyor'; break }
  }
  if (@(Get-DeliveryOptimizationStatus -WarningAction SilentlyContinue | Where-Object { "$($_.Status)" -match 'Download' }).Count) { $ipucu += 'Windows Update arka planda indiriyor' }
  $surecler = @(Get-Process)
  foreach ($b in @(@('^OneDrive$', 'OneDrive'), @('^GoogleDriveFS$', 'Google Drive'), @('^Dropbox$', 'Dropbox'), @('^EpicGamesLauncher$', 'Epic Games'),
      @('^Battle\.net$', 'Battle.net'), @('^(EADesktop|Origin)$', 'EA App'), @('^(upc|UbisoftConnect)$', 'Ubisoft Connect'), @('^RiotClientServices$', 'Riot Client'))) {
    if ($surecler | Where-Object { $_.Name -match $b[0] }) { $ipucu += "$($b[1]) açık (arka planda indirme/eşitleme yapabilir)" }
  }
  if ($kbs -ge 300) { Bulgu 3 "Bu bilgisayar boştayken $kbs KB/s internet kullanıyor" (($ipucu + 'Hangi programın kullandığını görmek için: Görev Yöneticisi > Performans > Kaynak İzleyicisi''ni aç > Ağ') -join "`n") 'Oyun sırasında bu trafik ping sıçraması yapar: kapat ya da duraklat.' }
  elseif ($ipucu.Count) { Bulgu 2 'Oyun sırasında internet kullanabilecek programlar' ($ipucu -join "`n") 'Oynarken kapat ya da duraklat.' }

  # 2) modem yük altında pingi şişiriyor mu (bufferbloat)
  if (-not (Get-Command curl.exe)) { Bulgu 1 'Yük testi atlandı (curl.exe yok)'; return }
  $script:YukDosya = Join-Path $env:TEMP 'cs2ping_yuk.bin'
  try { [IO.File]::WriteAllBytes($script:YukDosya, (New-Object byte[] (25MB))) } catch {}
  $ping = New-Object System.Net.NetworkInformation.Ping
  $bos = Ortanca @(1..15 | ForEach-Object { PingAt $ping '1.1.1.1' 1000; Start-Sleep -Milliseconds 150 } | Where-Object { $_ -ge 0 })
  $ind = YukTesti 'indirme'; $yuk = YukTesti 'yukleme'
  Remove-Item -LiteralPath $script:YukDosya -Force
  $sInd = if ($ind.Olcum -and $ind.Kayip * 2 -lt $ind.Olcum) { $ind.Ping - $bos } else { 999 }
  $sYuk = if ($yuk.Olcum -and $yuk.Kayip * 2 -lt $yuk.Olcum) { $yuk.Ping - $bos } else { 999 }
  $script:Sisme = [math]::Max($sInd, $sYuk)
  $Sis.YukTesti = "boşta $bos ms · indirirken $($ind.Ping) ms (+$sInd, $($ind.Mbps) Mbps) · yüklerken $($yuk.Ping) ms (+$sYuk, $($yuk.Mbps) Mbps)"
  $qos = 'Modem arayüzünü aç (tarayıcıya ' + $(if ($Sis.Modem) { $Sis.Modem } else { '192.168.1.1' }) + ' yaz, şifre modemin altında) > QoS / Akıllı QoS / Bant genişliği kontrolü: bu bilgisayara yüksek öncelik ver (varsa hızın %85-90''ına sınır koy). Modemde yoksa internet sağlayıcıdan QoS destekli modem iste.'
  if ($script:Sisme -ge 100) { Bulgu 3 "Modem yük altında pingi çok şişiriyor (+$($script:Sisme) ms, bufferbloat)" $Sis.YukTesti 'Evde biri video izleyince, bir şey indirince ya da yükleyince ping fırlar: FPS düşmeden gelen drop''un en sık sebebi.'; ElleEkle $qos }
  elseif ($script:Sisme -ge 40) { Bulgu 2 "Modem yük altında pingi şişiriyor (+$($script:Sisme) ms)" $Sis.YukTesti 'Evde aynı anda ağır kullanım olunca ping sıçrar.'; ElleEkle $qos }
  else { Bulgu 0 "Modem yük altında da pingi tutuyor ($($Sis.YukTesti))" }
}

function PingDuzelt {
  Yaz ''
  Yaz '---------------- PING DÜZELTMELERİ ----------------' 'Cyan'
  try {
    $do = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization'
    $a = RegYaz $do 'DODownloadMode' 0 'DWord'
    $b = RegYaz $do 'DOPercentageMaxBackgroundBandwidth' 20 'DWord'
    if ($a -or $b) { Tamam 'Windows Update artık başka bilgisayarlara yükleme yapmıyor, arka planda hattın en fazla %20''sini kullanıyor.' } else { Zaten 'Windows Update bant sınırı zaten ayarlı.' }
  } catch { Olmadi "Windows Update bant sınırı: $($_.Exception.Message)" }
  try {
    if (Get-NetQosPolicy -Name $QosAd) { Zaten 'CS2 öncelik etiketi zaten var.' }
    else {
      if (-not $Deneme) { [void](New-NetQosPolicy -Name $QosAd -AppPathNameMatchCondition 'cs2.exe' -IPProtocolMatchCondition Both -DSCPAction 46 -NetworkProfile All -Precedence 127 -ErrorAction Stop) }
      YedekEkle @{ Anahtar = 'qos'; Tur = 'qos'; Ad = $QosAd }
      [void](RegYaz 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\QoS' 'Do not use NLA' '1' 'String')   # ev bilgisayarında da uygulansın
      Tamam 'CS2 paketlerine öncelik etiketi verildi (DSCP 46: Wi-Fi ve QoS''lu modemler bu paketleri önce gönderir).'
    }
  } catch { Olmadi "CS2 öncelik etiketi: $($_.Exception.Message)" }
  if (@($script:DropAg | Where-Object { KablosuzMu $_ }).Count) {
    try {
      if (-not $Deneme) {
        [void](New-Item -ItemType Directory -Force -Path (Split-Path $GorevDosya))
        [IO.File]::WriteAllText($GorevDosya, $GorevMetin, (New-Object Text.UTF8Encoding $true))
        $eylem = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$GorevDosya`""
        $kim = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $ayar = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
        Stop-ScheduledTask -TaskName $GorevAd
        [void](Register-ScheduledTask -TaskName $GorevAd -Action $eylem -Trigger (New-ScheduledTaskTrigger -AtStartup) -Principal $kim -Settings $ayar -Force -ErrorAction Stop)
        Start-ScheduledTask -TaskName $GorevAd
      }
      YedekEkle @{ Anahtar = 'gorev'; Tur = 'gorev'; Ad = $GorevAd; Yol = $GorevDosya }
      Tamam 'Wi-Fi koruması kuruldu: CS2 açıkken Wi-Fi arka planda ağ aramaz (dakikada bir gelen ping sıçramasını keser), oyun kapanınca normale döner.'
    } catch { Olmadi "Wi-Fi koruması: $($_.Exception.Message)" }
  }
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
          if ($y.Yol -like '*4d36e972-e325-11ce-bfc1-08002be10318*') { $agYeniden = $true }
          Tamam "Kayıt defteri eski haline döndü: $(Split-Path $y.Yol -Leaf) \ $($y.Ad)"
        }
        'nic' {
          if (-not $Deneme) { Set-NetAdapterAdvancedProperty -InterfaceDescription $y.Kart -RegistryKeyword $y.Kw -RegistryValue $y.Deger -NoRestart -ErrorAction Stop }
          $agYeniden = $true; Tamam "Ağ kartı ayarı eski haline döndü: $($y.Ad)"
        }
        'guc' {
          if (-not $Deneme) { [void](powercfg /setacvalueindex $y.Plan $y.Alt $y.Ayar $y.AC); [void](powercfg /setdcvalueindex $y.Plan $y.Alt $y.Ayar $y.DC) }
          $gucYeniden = $true; Tamam 'Güç ayarı eski haline döndü (USB / PCI Express / Wi-Fi tasarrufu).'
        }
        'qos' { if (-not $Deneme) { Remove-NetQosPolicy -Name $y.Ad -Confirm:$false -ErrorAction Stop }; Tamam 'CS2 öncelik etiketi kaldırıldı.' }
        'gorev' {
          if (-not $Deneme) {
            Stop-ScheduledTask -TaskName $y.Ad; Unregister-ScheduledTask -TaskName $y.Ad -Confirm:$false
            foreach ($k in @(DropKartlar | Where-Object { KablosuzMu $_ })) { [void](netsh wlan set autoconfig enabled=yes interface="$($k.Name)") }
            Remove-Item -LiteralPath $y.Yol -Force
          }
          Tamam 'Wi-Fi koruması kaldırıldı, Wi-Fi otomatik ayarı açık.'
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
  if ($gucYeniden -and -not $Deneme) { [void](powercfg /setactive SCHEME_CURRENT) }
  if ($agYeniden -and -not $Deneme) { Yaz 'Ağ kartı yeniden başlatılıyor, internet birkaç saniye kesilecek...' 'DarkGray'; DropKartlar | Restart-NetAdapter -Confirm:$false }
  if (-not $Deneme) { Rename-Item -LiteralPath $YedekDosya -NewName ('yedek_geri_alindi_{0:yyyyMMdd_HHmm}.json' -f (Get-Date)) }
  Yaz 'Sanal bellek ayarı ve geri yükleme noktası olduğu gibi bırakıldı.' 'DarkGray'
}

# ---------- rapor ----------
function Rapor([bool]$ac = $true) {
  if (-not $script:RaporDosya) { $script:RaporDosya = Join-Path $Cikti ('CS2_{0}_Rapor_{1:yyyyMMdd_HHmm}.html' -f $(if ($Mod -eq 'drop') { 'Drop' } elseif ($Mod -eq 'ping') { 'Ping' } else { 'FPS' }), (Get-Date)) }
  $dosya = $script:RaporDosya
  $renk = @('#2e7d32', '#546e7a', '#ef6c00', '#c62828'); $etiket = @('İYİ', 'BİLGİ', 'UYARI', 'SORUN')
  $h = New-Object Text.StringBuilder
  [void]$h.Append('<!DOCTYPE html><html lang="tr"><head><meta charset="utf-8"><title>CS2 FPS Raporu</title><style>body{font-family:Segoe UI,Arial,sans-serif;background:#121212;color:#ddd;max-width:960px;margin:24px auto;padding:0 16px;line-height:1.5}h1{color:#ffb300;margin-bottom:0}h2{border-bottom:1px solid #333;padding-bottom:4px;margin-top:32px}table{border-collapse:collapse}td{padding:3px 12px 3px 0;vertical-align:top}td:first-child{color:#999}.b{display:inline-block;color:#fff;border-radius:4px;padding:0 8px;font-size:12px;font-weight:600;margin-right:8px}.k{background:#1c1c1c;border-radius:6px;padding:10px 14px;margin:8px 0}.d{color:#9e9e9e;white-space:pre-line}.o{color:#ffcc80}li{margin:6px 0}.n{color:#888}</style></head><body>')
  [void]$h.Append("<h1>CS2 FPS Raporu</h1><p class='n'>$(Get-Date -Format 'dd.MM.yyyy HH:mm') &middot; CS2 FPS Optimizer $Surum$(if ($Deneme) { ' &middot; DENEME MODU (hiçbir şey değiştirilmedi)' })</p>")
  [void]$h.Append('<h2>Bilgisayar</h2><table>')
  foreach ($satir in @(@('Windows', $Sis.Win), @('İşlemci', "$($Sis.Cpu) ($($Sis.CpuDetay))"), @('Ekran kartı', $Sis.Gpu), @('RAM', $Sis.Ram), @('Monitör', $Sis.Ekran),
      @('Güç planı', $Sis.PlanAd), @('Donanım GPU zamanlaması', $Sis.Hags), @('İnternet', "$($Sis.Baglanti), $($Sis.Ag)"), @('CS2', "$($Sis.Cs2) $(if ($Sis.Cs2Disk) { "($($Sis.Cs2Disk))" })"), @('CS2 grafik', $Sis.Cs2Grafik),
      @('Valve sunucusu', $Sis.Valve), @('Wi-Fi', $Sis.Wifi), @('Drop testi', $Sis.DropTest), @('Arka plan trafiği', $Sis.ArkaTrafik), @('Yük testi', $Sis.YukTesti), @('Oyun içi ölçüm', $Sis.Oyun))) {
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
  if ($script:Sikayet) { [void]$h.Append("<h2>İnternet sağlayıcına söyle</h2><p class='n'>Müşteri hizmetlerini arayınca bunu oku ya da yazılı başvuruya yapıştır:</p><div class='k d' style='color:#ddd'>$(HtmlKac $script:Sikayet)</div>") }
  [void]$h.Append('<h2>Tarama sonuçları</h2>')
  foreach ($b in ($Bulgular | Sort-Object Seviye -Descending)) {
    [void]$h.Append("<div class='k'><span class='b' style='background:$($renk[$b.Seviye])'>$($etiket[$b.Seviye])</span><b>$(HtmlKac $b.Baslik)</b>")
    if ($b.Detay) { [void]$h.Append("<div class='d'>$(HtmlKac $b.Detay)</div>") }
    if ($b.Oneri) { [void]$h.Append("<div class='o'>$(HtmlKac $b.Oneri)</div>") }
    [void]$h.Append('</div>')
  }
  [void]$h.Append('</body></html>')
  [IO.File]::WriteAllText($dosya, $h.ToString(), (New-Object Text.UTF8Encoding $true))
  if ($ac -and -not $Acma) { Start-Process $dosya }
  $dosya
}

# ---------- ana akış ----------
Yaz ''
Yaz "  CS2 FPS OPTIMIZER $Surum" 'Cyan'
Yaz '  Tarar, düzeltir, her değişikliği yedekler (GERI_AL ile hepsi geri alınır).' 'DarkGray'
Yaz ''
if ($Mod -eq 'geri') { GeriAl }
else {
  if ($Mod -eq 'ping') { $script:Tampon = $true }   # ping sıçramasında CS2 paket arabelleği 1
  SteamBul
  Tara
  if ($Mod -in 'drop', 'ping') { DropTara }
  if ($Mod -eq 'ping') { PingTara }
  Ozet
  if ($Mod -in 'tektus', 'drop', 'ping') {
    if (-not $Admin -and -not $Deneme) { Yaz ''; Yaz 'Yönetici izni yok, düzeltme yapılamadı. Pencereyi kapat, CS2_FPS_OPTIMIZE dosyasına tekrar çift tıkla ve çıkan pencerede EVET de.' 'Red' }
    else {
      if (Get-Process cs2) { Yaz ''; Yaz 'CS2 açık! En iyi sonuç için önce oyunu kapat.' 'Yellow' }
      Yaz ''
      Yaz 'Düzeltmeleri uygulamak için ENTER''a bas (vazgeçmek için pencereyi kapat).' 'White'
      if (-not $Deneme) { [void](Read-Host) }
      Duzelt
      if ($Mod -in 'drop', 'ping') {
        DropDuzelt
        if ($Mod -eq 'ping') { PingDuzelt; SikayetMetni }
        [void](Rapor $false)   # pencere ölçüm sırasında kapanırsa da rapor kalsın
        $once = $Bulgular.Count
        Izle
        $renk = @('Green', 'Gray', 'Yellow', 'Red')
        foreach ($b in @($Bulgular | Select-Object -Skip $once | Sort-Object Seviye -Descending)) { Yaz "  $($b.Baslik)" $renk[$b.Seviye]; if ($b.Seviye -ge 2 -and $b.Detay) { foreach ($s in ($b.Detay -split "`n")) { Yaz "      $s" 'DarkGray' } } }
        if ($Mod -eq 'ping') { SikayetMetni; if ($script:Sikayet) { Yaz ''; Yaz 'İNTERNET SAĞLAYICINA SÖYLE (raporda da var):' 'Magenta'; foreach ($s in ($script:Sikayet -split "`n")) { Yaz "  $s" 'Magenta' } } }
      }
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
  elseif ($Mod -in 'drop', 'ping') { Yaz 'Bitti. Drop sürerse rapor dosyasını gönder (Masaüstü\CS2_FPS).' 'Green' }
  elseif ($Mod -eq 'tektus' -and $Yapilanlar.Count) { Yaz 'Bitti. CS2''yi açıp dene; en iyi sonuç için bilgisayarı bir kez yeniden başlat.' 'Green' }
}
