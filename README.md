# Nabız

Uygulama başına CPU, bellek, disk, ağ ve güç kullanımını gösteren macOS uygulaması.
Alt işlemler ana uygulamanın altında toplanır.

- Derleme: `./build.sh` → `build/Nabız.app`
- Kurulum: `ditto build/Nabız.app /Applications/Nabız.app`
- Güç sütunu yalnız CPU enerjisini gösterir (ekran, GPU ve radyolar dahil değil).
- Başka kullanıcıya ait sistem işlemlerinde disk ve güç okunamaz; CPU ve RAM `ps` değeridir.
- Menü çubuğu simgesi ilk 5 uygulamayı gösterir. Pencere kapatılınca uygulama çalışmaya devam eder; çıkış paneldeki "Çıkış" düğmesindedir.
- Bir uygulamaya sağ tıklayınca "Sonlandır" ve "Zorla Sonlandır" çıkar; ikisi de önce onay ister.
- Bilgisayar açılınca yalnız menü çubuğunda başlar; panelden kapatılabilir.
