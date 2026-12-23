# ek$ilik

[![Build & Test](https://github.com/emreisik95/eksilik-os/actions/workflows/build.yml/badge.svg)](https://github.com/emreisik95/eksilik-os/actions/workflows/build.yml)
[![CodeQL](https://github.com/emreisik95/eksilik-os/actions/workflows/codeql.yml/badge.svg)](https://github.com/emreisik95/eksilik-os/actions/workflows/codeql.yml)

Reklamsız, açık kaynak ekşi sözlük iOS istemcisi.

> Ad-free, open source [ekşi sözlük](https://eksisozluk.com) iOS client built with SwiftUI.

## Özellikler / Features

- **11 sekme** — ekşi şeyler, gündem, bugün, debe, tarihte bugün, son, takip, kenar, çaylaklar, çöp, başıboşlar
- **DEBE** — accordion görünüm, tıklayarak entry genişletme
- **Profil** — avatar, istatistikler, entry listesi (favori/şükela/eksi/silme), rozetler sayfası, takip listeleri
- **5 tema** — gece, gündüz, klasik, x, oled
- **Gelişmiş filtreleme** — tam eşleşme, içeren, regex ile başlık engelleme
- **Entry filtreleri** — bugün, şükela (zamanlı), ekşi şeyler, linkler, görseller, çaylaklar, başlıkta arama
- **Filtre güvenli sayfalama** — bugün/şükela/yazar/arama kapsamı sayfa değiştirirken korunur
- **Görsel galeri** — önbellekli ön yükleme, tam ekran görüntüleme, kaydırma, yakınlaştırma ve aşağı çekerek kapatma
- **Çevrimdışı okuma** — normal veya şükela içerikten ilk 5, ilk 10 ya da tüm sayfaları arka planda indirme
- **Paylaşım** — başlık, entry ve profil bağlantısını paylaşma ya da kopyalama
- **Yazar ilişkileri** — takip, sessize alma, başlıklarını engelleme, engelleme ve listelerini yönetme
- **Detaylı arama** — kelime, yazar, tarih aralığı, şükela ve favori süzgeçleri
- **Kanal listesi** — arama sayfasında kanallar ve takip etme
- **Entry aksiyonları** — paylaş, mesaj gönder, modlog, yazar engelle, kendi entry'ni düzeltme ve silme
- **Şükela sayıları** — her entry'de şükela sayısı, favorileyenler, kendi entry'lerinde şükelalayanlar listesi
- **İstatistikler** — sitenin en beğenilenler ve yazar listeleri, arama sayfasından
- **Olay ve mesaj bildirimleri** — sekmede işaret, isteğe bağlı bildirim; sunucu yok, zamanı iOS belirler
- **Alternatif ikonlar** — varsayılan, açık, klasik
- **Cookie kalıcılığı** — oturum yeniden başlatmalarda korunur
- **9 widget** — gündem, sekmeler, debe, tarihte bugün, rastgele, nabız, okuma listesi ve kilit ekranı; iOS 17+ üzerinde etkileşimli
- **İlk kurulum** — önceki uygulamana göre görünüm, yazı ve kaydırma ayarı
- **Reklam yok, analitik yok, takip yok**

## Kurulum / Setup

### Gereksinimler / Requirements

- Xcode 15+
- iOS 16.0+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.46+

### Adımlar / Steps

```bash
# Repoyu klonla / Clone the repo
git clone https://github.com/emreisik95/eksilik-os.git
cd eksilik-os

# Xcode projesini oluştur / Generate Xcode project
xcodegen generate

# Xcode'da aç / Open in Xcode
open EksilikApp.xcodeproj
```

SPM bağımlılıkları Xcode tarafından otomatik çözülür.
SPM dependencies are resolved automatically by Xcode.

Katkıda bulunmak ve testleri çalıştırmak için [katkı rehberine](CONTRIBUTING.md), güvenlik bildirimleri için [güvenlik politikasına](SECURITY.md) bakın.

## Temalar / Themes

| gece | gündüz | klasik | x | oled |
|------|--------|--------|---|------|
| Koyu yeşil | Açık yeşil | Mavi klasik | Twitter mavi | Saf siyah + turuncu |

## Lisans / License

MIT

---

*Bu uygulama ekşi sözlük ile resmi bir bağlantısı olmayan bağımsız bir açık kaynak projesidir.*
*This is an independent open source project with no official affiliation with ekşi sözlük.*
