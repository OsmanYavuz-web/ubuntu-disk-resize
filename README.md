# Ubuntu Otomatik Disk Büyütme Scripti

LVM (Logical Volume Manager) kullanan Ubuntu sistemler için disk bölümünü otomatik olarak büyüten bash scripti.

---

## 📋 Özellikler

- ✅ Otomatik disk ve partition tespiti
- ✅ LVM yapılandırması otomatik algılama
- ✅ Güvenli adım adım işlem
- ✅ Detaylı log kaydı (`/var/log/disk-resize.log`)
- ✅ Renkli ve kullanıcı dostu çıktı
- ✅ Onay mekanizması ile güvenli kullanım
- ✅ Hata durumlarında otomatik durdurma

## 🎯 Kullanım

### Gereksinimler

- Ubuntu (LVM kullanan sistemler)
- Root yetkisi (sudo)
- İnternet bağlantısı (cloud-guest-utils kurulumu için)

### Kurulum ve Çalıştırma

```bash
# Script'i indirin
wget https://raw.githubusercontent.com/OsmanYavuz-web/ubuntu-disk-resize/main/disk-resize.sh
# veya
curl -O https://raw.githubusercontent.com/OsmanYavuz-web/ubuntu-disk-resize/main/disk-resize.sh

# Çalıştırma izni verin
chmod +x disk-resize.sh

# Root yetkisiyle çalıştırın
sudo bash disk-resize.sh
```

## 🔧 Script Ne Yapar?

Script aşağıdaki adımları sırasıyla gerçekleştirir:

1. **Gerekli paket kontrolü**: `cloud-guest-utils` paketini kontrol eder ve gerekirse kurar
2. **Disk durumu analizi**: Mevcut disk ve LVM yapılandırmasını gösterir
3. **Otomatik tespit**: Disk partition, Volume Group ve Logical Volume'u otomatik tespit eder
4. **Onay**: İşlem öncesi kullanıcıdan onay alır
5. **Disk büyütme işlemleri**:
   - `growpart`: Partition'ı büyütür
   - `pvresize`: Physical Volume'u yeniden boyutlandırır
   - `lvextend`: Logical Volume'u genişletir
   - `resize2fs`: Dosya sistemini genişletir
6. **Sonuç gösterimi**: Yeni disk durumunu gösterir

## 📊 Desteklenen Disk Yapılandırmaları

- `/dev/sda2` (standart Ubuntu LVM kurulumu)
- `/dev/sda3` (alternatif yapılandırma)
- Otomatik tespit (pvs komutu ile)

## 📝 Log Dosyası

Tüm işlemler `/var/log/disk-resize.log` dosyasına kaydedilir.

Log dosyasını görüntülemek için:
```bash
sudo cat /var/log/disk-resize.log
```

## ⚠️ Önemli Notlar

- **Yedekleme**: İşlem öncesi önemli verilerinizi yedekleyin
- **LVM Gereksinimi**: Bu script sadece LVM kullanan sistemler için çalışır
- **Root Yetkisi**: Script root yetkisi ile çalıştırılmalıdır
- **Cloud Ortamları**: Özellikle bulut sunucularında (AWS, DigitalOcean, vb.) disk boyutunu önce bulut panelinden artırmanız gerekir

## 🐛 Sorun Giderme

LVM araçları bulunamazsa: `sudo apt-get install -y lvm2`

## 📞 Destek ve İletişim

**Geliştirici:** Osman Yavuz

- 📧 **Email:** [omnyvz.yazilim@gmail.com](mailto:omnyvz.yazilim@gmail.com)
- 🔗 **GitHub:** [@OsmanYavuz-web](https://github.com/OsmanYavuz-web)
- 📦 **Repository:** [ubuntu-disk-resize](https://github.com/OsmanYavuz-web/ubuntu-disk-resize)
