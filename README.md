# CS2 FPS Optimizer

Counter-Strike 2'de FPS düşüşü ve drop için tek tuşla tarama ve düzeltme aracı (Windows 10/11).

**İndir:** [CS2_FPS_Optimizer.zip](https://github.com/burak98761234-cpu/cs2-fps-optimizer/releases/latest/download/CS2_FPS_Optimizer.zip)

## Kullanım

1. ZIP'e sağ tıkla > **Tümünü ayıkla**.
2. `CS2_FPS_OPTIMIZE.bat` dosyasına çift tıkla, yönetici iznine **Evet** de.
3. Tarama bitince **ENTER**. Rapor tarayıcıda açılır.
4. Raporun "Senin yapman gerekenler" kısmını da yap, bilgisayarı yeniden başlat.

Geri almak için `GERI_AL.bat`. Rapor, kayıt ve yedek: `Masaüstü\CS2_FPS`.

## Ne yapar

**Tarar:** ekran kartı sürücüsü, RAM (miktar, XMP/EXPO, tek kanal), sanal bellek, güç planı, monitör Hz,
disk (HDD/SSD, boş yer), arka plan programları ve işlemci yükü, internet (Wi-Fi, ping, kayıp), CS2 grafik ayarları.

**Düzeltir (hepsi yedeklenir):**
- Güç planı Dengeli/Güç tasarrufu ise Yüksek performans (çift CCD X3D işlemcilerde ve özel planlarda dokunmaz)
- Windows Oyun Modu açık, Xbox Game Bar arka plan kaydı kapalı
- Windows 11: pencereli oyunlar için iyileştirmeler
- CS2: yüksek performans ekran kartı, Yüksek işlemci önceliği, güç kısması kapalı
- CS2 grafik: V-Sync, gölgelendirici, parçacık, ortam aydınlatması düşük; MSAA 8x ise 4x (oyun kapalıyken)
- Oyun içi FPS / ping / paket kaybı göstergesi (`cs2fps.cfg`, `autoexec.cfg` içinden)
- Monitör desteklediği en yüksek Hz'e (15 sn içinde onaylanmazsa geri döner)
- Sanal bellek kapalıysa otomatik

Programları kapatmaz, sürücü kurmaz, BIOS'a dokunmaz, internetten bir şey indirmez.
Test: `powershell -ExecutionPolicy Bypass -File fps.ps1 -Deneme` hiçbir şeyi değiştirmeden ne yapacağını gösterir.
