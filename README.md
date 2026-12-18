# CS2 FPS Optimizer

Counter-Strike 2'de FPS düşüşü ve drop için tek tuşla tarama ve düzeltme aracı (Windows 10/11).

**İndir:** [CS2_FPS_Optimizer.zip](https://github.com/burak98761234-cpu/cs2-fps-optimizer/releases/latest/download/CS2_FPS_Optimizer.zip)

## Kullanım

1. ZIP'e sağ tıkla > **Tümünü ayıkla**.
2. `CS2_FPS_OPTIMIZE.bat` dosyasına çift tıkla, yönetici iznine **Evet** de.
3. Tarama bitince **ENTER**. Rapor tarayıcıda açılır.
4. Raporun "Senin yapman gerekenler" kısmını da yap, bilgisayarı yeniden başlat.

Geri almak için `GERI_AL.bat`. Rapor, kayıt ve yedek: `Masaüstü\CS2_FPS`.

## Drop var ama FPS sayacı kırmızı olmuyorsa: `CS2_DROP_COZ.bat`

FPS sayacı ortalama gösterir; ağdaki sıçrama/paket kaybı ve sürücü kaynaklı kısa kilitlenmeler onu kırmızıya çevirmez.
`CS2_DROP_COZ.bat` yukarıdaki her şeyi yapar, ek olarak:
- Modem ve interneti ayrı ayrı ölçer (ping, sıçrama, kayıp), Wi-Fi sinyali/2.4 GHz, kablo hızı, boştaki DPC gecikmesi
- Ağ kartı güç tasarrufunu kapatır (Enerji Tasarruflu Ethernet, Yeşil Ethernet, Gigabit Lite, Windows'un kartı uyutması; Wi-Fi'de dolaşma araması en düşük)
- USB seçmeli askıya alma, PCI Express ve Wi-Fi güç tasarrufu kapalı
- Kısa testte kayıp görürse CS2 paket kaybı arabelleği 1 (`cl_net_buffer_ticks 1`)
- Pencere açık kalırken oyun boyunca modem, internet, DPC gecikmesi ve arka plan programlarını izler; oyun kapanınca drop'un sebebini saatleriyle rapora yazar

Hepsi `GERI_AL.bat` ile geri alınır.

## Ping anlık yükselip düşüyorsa: `CS2_PING_COZ.bat`

`CS2_DROP_COZ.bat`'ın yaptığı her şey, ek olarak:

**Ölçer (~1 dk):**
- Valve'in CS2 röle sunucularına gerçek ping (Steam SDR listesi), en yakın 6 bölge
- Hat analizi: 1.1.1.1'e kadar her adımın kaybı/sıçraması; sorunun başladığı yer (ev içi, sağlayıcının yakın hattı, sağlayıcının omurgası), çift NAT
- Bu bilgisayarın boştaki internet trafiği, Steam indirmesi, Windows Update, OneDrive/Epic/Battle.net vb.
- Bufferbloat: hat indirme ve yüklemeyle dolarken ping ne kadar şişiyor (Cloudflare hız sunucusu, ~20 sn)
- Wi-Fi kanal kalabalığı ve en boş kanal, bluetooth çakışması, VPN/sanal ağ, eski ağ kartı sürücüsü

**Düzeltir (hepsi yedeklenir):**
- Windows Update: eşler arası yükleme kapalı, arka planda hattın en fazla %20'si
- CS2 paketlerine DSCP 46 öncelik etiketi (QoS ilkesi)
- Wi-Fi'de: CS2 açıkken arka plan ağ taraması kapalı (görev zamanlayıcıda `CS2 WiFi Koruma`; oyun kapanınca ya da Wi-Fi koparsa geri açar)
- CS2: `cl_net_buffer_ticks 1`, `mm_dedicated_search_maxping` (en yakın sunucu pingi + 40, en az 80)

**Oyun sırasında:** modem, internet, Valve sunucusu pingi ve bu bilgisayarın trafiği izlenir. Sıçrama anında bu bilgisayar 500 KB/s üstü veri aktarıyorsa sebep o; değilse ve modem yük altında şişiyorsa evdeki diğer cihazlar; o da değilse sağlayıcı. Sağlayıcıdaysa rapora ölçümlerle hazır şikâyet metni yazılır.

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
