<div align="center">

<img src="docs/ikon.png" width="128" alt="Nabız ikonu">

# Nabız

**Mac'inizde hangi uygulamanın ne kadar kaynak harcadığını, alt işlemleriyle birlikte tek satırda görün.**

![macOS](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-6366f1)
![Swift](https://img.shields.io/badge/SwiftUI-F05138?logo=swift&logoColor=white)

<img src="docs/pencere.jpg" width="840" alt="Nabız ana penceresi">

</div>

## Neden?

Etkinlik Monitörü bir uygulamayı onlarca ayrı işlem olarak listeler. Nabız yardımcı işlemleri, XPC servislerini ve uygulamanın başlattığı komutları ana uygulamanın altında toplar.

## Özellikler

- **Beş ölçü:** CPU, bellek, disk, ağ ve güç; her biri için canlı grafik
- **Uygulama bazında toplam:** karta ya da sütun başlığına tıklayarak sıralama
- **Menü çubuğu:** seçtiğiniz ölçüde en çok harcayan ilk 5 uygulama
- **Sağ tık:** Sonlandır, Zorla Sonlandır (ikisi de onay ister), Finder'da Göster
- **Arama** ve **Uygulamalar / Tüm işlemler** görünümü
- **Açılışta başlatma:** menü panelinden açılıp kapatılır
- Açık ve koyu görünüm; hiçbir veri bilgisayarınızdan dışarı gönderilmez

<div align="center">
<img src="docs/menu.jpg" width="320" alt="Menü çubuğu paneli">
</div>

## Kurulum

### Hazır sürüm

1. [Releases](../../releases/latest) sayfasından `Nabiz-macOS-arm64.zip` dosyasını indirip açın.
2. `Nabız.app` dosyasını **Uygulamalar** klasörüne taşıyın.
3. Uygulama Apple tarafından imzalanıp onaylanmadığı için ilk açılışta macOS engeller. **Sistem Ayarları → Gizlilik ve Güvenlik** bölümünden **Yine de Aç** düğmesine basın.

### Kaynaktan derleme

Xcode (ya da Command Line Tools) gerekir.

```sh
./build.sh
ditto build/Nabız.app /Applications/Nabız.app
```

## Sayılar nasıl okunur?

| Ölçü | Anlamı |
|------|--------|
| CPU | %100 bir çekirdektir; toplam %100'ü geçebilir |
| Bellek | İşlemlerin bellek ayak izi toplamı |
| Disk | Okuma + yazma hızı |
| Ağ | İndirme + yükleme hızı (`nettop`) |
| Güç | Yalnız işlemci enerjisi; ekran, grafik işlemcisi ve radyolar dahil değildir |

Başka kullanıcıya ait sistem işlemlerinde disk ve güç okunamaz; CPU ve bellek değerleri `ps` çıktısından alınır.

## Proje yapısı

```
Sources/
  Sampler.swift      ölçüm ve uygulamaya göre gruplama
  App.swift          uygulama, veri deposu, biçimlendirme
  ContentView.swift  ana pencere
  MenuPanel.swift    menü çubuğu paneli
  Terminator.swift   sağ tık ve sonlandırma
tools/make_icon.swift  ikonu çizer
build.sh               .app paketini üretir
```

## Lisans

[MIT](LICENSE)
