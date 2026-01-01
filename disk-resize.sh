#!/usr/bin/env bash
# Ubuntu Otomatik Disk Büyütme Scripti
# LVM (Logical Volume Manager) kullanarak disk büyütme
# Kullanım: sudo bash disk-resize.sh
#
# Geliştirici: Osman Yavuz
# GitHub: https://github.com/OsmanYavuz-web/ubuntu-disk-resize

set -euo pipefail

# Renkli çıktı için
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Root kontrolü
if [ "$(id -u)" -ne 0 ]; then
  echo -e "${RED}Bu script root yetkisi ile çalıştırılmalıdır!${NC}"
  echo "Kullanım: sudo bash disk-resize.sh"
  exit 1
fi

# Banner
echo -e "${GREEN}"
echo "╔════════════════════════════════════════════════════════╗"
echo "║     Ubuntu Otomatik Disk Büyütme Scripti              ║"
echo "║     LVM Disk Genişletme                                ║"
echo "╚════════════════════════════════════════════════════════╝"
echo -e "${NC}"

# Log dosyası
LOG_FILE="/var/log/disk-resize.log"
exec > >(tee -a "$LOG_FILE")
exec 2>&1

# cloud-guest-utils kontrolü ve kurulumu
echo -e "\n${GREEN}[1/6] Gerekli paketler kontrol ediliyor...${NC}"
if ! command -v growpart &> /dev/null; then
  echo "cloud-guest-utils kuruluyor..."
  apt-get update
  apt-get install -y cloud-guest-utils
else
  echo -e "${YELLOW}✓ cloud-guest-utils zaten kurulu${NC}"
fi

# Mevcut disk durumu
echo -e "\n${GREEN}[2/6] Mevcut disk durumu:${NC}"
lsblk
echo ""

# Disk kullanımı (başlangıç değerleri kaydediliyor)
echo -e "${GREEN}Disk kullanımı:${NC}"
df -h
echo ""

# Başlangıç disk kullanım yüzdesini kaydet (root filesystem)
INITIAL_USAGE=$(df -h / | tail -1 | awk '{print $5}' | sed 's/%//')
INITIAL_SIZE=$(df -h / | tail -1 | awk '{print $2}')
INITIAL_USED=$(df -h / | tail -1 | awk '{print $3}')
INITIAL_AVAIL=$(df -h / | tail -1 | awk '{print $4}')

# LVM durumu kontrolü
echo -e "\n${GREEN}[3/6] LVM durumu kontrol ediliyor...${NC}"
if command -v pvs &> /dev/null; then
  echo "Physical Volumes:"
  pvs
  echo ""
  echo "Volume Groups:"
  vgs
  echo ""
  echo "Logical Volumes:"
  lvs
  echo ""
else
  echo -e "${RED}LVM araçları bulunamadı. LVM kullanılmıyor olabilir.${NC}"
  echo -e "${YELLOW}Bu script sadece LVM kullanan sistemler için çalışır.${NC}"
  exit 1
fi

# Ana disk ve partition tespiti
echo -e "\n${GREEN}[4/6] Disk ve partition tespit ediliyor...${NC}"

# /dev/sda3 kontrolü
if [ -b /dev/sda3 ]; then
  DISK_PARTITION="/dev/sda3"
  DISK_DEVICE="/dev/sda"
  PARTITION_NUM="3"
  echo -e "${GREEN}✓ /dev/sda3 bulundu${NC}"
elif [ -b /dev/sda2 ]; then
  DISK_PARTITION="/dev/sda2"
  DISK_DEVICE="/dev/sda"
  PARTITION_NUM="2"
  echo -e "${GREEN}✓ /dev/sda2 bulundu${NC}"
else
  # Otomatik tespit
  DISK_PARTITION=$(pvs --noheadings -o pv_name | head -1 | tr -d ' ')
  if [ -z "$DISK_PARTITION" ]; then
    echo -e "${RED}LVM partition bulunamadı!${NC}"
    exit 1
  fi
  DISK_DEVICE=$(echo "$DISK_PARTITION" | sed 's/[0-9]*$//')
  PARTITION_NUM=$(echo "$DISK_PARTITION" | grep -o '[0-9]*$')
  echo -e "${GREEN}✓ Otomatik tespit: ${DISK_PARTITION}${NC}"
fi

echo -e "${YELLOW}Kullanılacak disk: ${DISK_DEVICE}${NC}"
echo -e "${YELLOW}Kullanılacak partition: ${DISK_PARTITION}${NC}"

# Volume Group ve Logical Volume tespiti
VG_NAME=$(vgs --noheadings -o vg_name | head -1 | tr -d ' ')
if [ -z "$VG_NAME" ]; then
  echo -e "${RED}Volume Group bulunamadı!${NC}"
  exit 1
fi

LV_NAME=$(lvs --noheadings -o lv_name | head -1 | tr -d ' ')
if [ -z "$LV_NAME" ]; then
  echo -e "${RED}Logical Volume bulunamadı!${NC}"
  exit 1
fi

# LV path tespiti (ubuntu-vg/ubuntu-lv veya ubuntu--vg-ubuntu--lv formatı)
LV_PATH=$(lvs --noheadings -o lv_path | head -1 | tr -d ' ')
if [ -z "$LV_PATH" ]; then
  # Alternatif format denemesi
  if [ -e "/dev/${VG_NAME}/${LV_NAME}" ]; then
    LV_PATH="/dev/${VG_NAME}/${LV_NAME}"
  elif [ -e "/dev/mapper/${VG_NAME//-/--}-${LV_NAME//-/--}" ]; then
    LV_PATH="/dev/mapper/${VG_NAME//-/--}-${LV_NAME//-/--}"
  else
    echo -e "${RED}Logical Volume path bulunamadı!${NC}"
    exit 1
  fi
fi

echo -e "${GREEN}✓ Volume Group: ${VG_NAME}${NC}"
echo -e "${GREEN}✓ Logical Volume: ${LV_NAME}${NC}"
echo -e "${GREEN}✓ LV Path: ${LV_PATH}${NC}"

# Onay
echo ""
echo -e "${YELLOW}Bu script şunları yapacak:${NC}"
echo "  1. growpart ${DISK_DEVICE} ${PARTITION_NUM}"
echo "  2. pvresize ${DISK_PARTITION}"
echo "  3. lvextend -l +100%FREE ${LV_PATH}"
echo "  4. resize2fs ${LV_PATH}"
echo ""
echo -e "${YELLOW}Devam etmek istiyor musunuz? (y/N)${NC}"
read -r REPLY
if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
  echo "İptal edildi."
  exit 0
fi

# Disk büyütme işlemleri
echo -e "\n${GREEN}[5/6] Disk büyütme işlemleri başlatılıyor...${NC}"

# 1. Partition büyütme
echo -e "${YELLOW}1. Partition büyütülüyor (growpart)...${NC}"
if growpart "${DISK_DEVICE}" "${PARTITION_NUM}"; then
  echo -e "${GREEN}✓ Partition başarıyla büyütüldü${NC}"
else
  echo -e "${YELLOW}⚠ growpart uyarı verdi (partition zaten maksimum boyutta olabilir)${NC}"
fi

# 2. Physical Volume yeniden boyutlandırma
echo -e "${YELLOW}2. Physical Volume yeniden boyutlandırılıyor (pvresize)...${NC}"
if pvresize "${DISK_PARTITION}"; then
  echo -e "${GREEN}✓ Physical Volume başarıyla yeniden boyutlandırıldı${NC}"
else
  echo -e "${RED}✗ pvresize başarısız!${NC}"
  exit 1
fi

# 3. Logical Volume genişletme
echo -e "${YELLOW}3. Logical Volume genişletiliyor (lvextend)...${NC}"

# Boş alan kontrolü
VGFREE=$(vgs --noheadings -o vg_free "${VG_NAME}" 2>/dev/null | tr -d ' ' | head -1)
if [ -n "$VGFREE" ] && [ "$VGFREE" = "0" ] || echo "$VGFREE" | grep -q "^<0\|^0\.00"; then
  echo -e "${YELLOW}⚠ Logical Volume zaten maksimum boyutta (ek alan yok)${NC}"
else
  # lvextend komutunu çalıştır ve çıktıyı yakala
  set +e  # Geçici olarak hata kontrolünü kapat
  LVM_OUTPUT=$(lvextend -l +100%FREE "${LV_PATH}" 2>&1)
  LVM_EXIT=$?
  set -e  # Hata kontrolünü tekrar aç
  
  if [ $LVM_EXIT -eq 0 ]; then
    if echo "$LVM_OUTPUT" | grep -qi "matches existing size"; then
      echo -e "${YELLOW}⚠ Logical Volume zaten maksimum boyutta${NC}"
    else
      echo -e "${GREEN}✓ Logical Volume başarıyla genişletildi${NC}"
    fi
  else
    if echo "$LVM_OUTPUT" | grep -qi "matches existing size"; then
      echo -e "${YELLOW}⚠ Logical Volume zaten maksimum boyutta${NC}"
    else
      echo -e "${RED}✗ lvextend başarısız!${NC}"
      echo "$LVM_OUTPUT"
      exit 1
    fi
  fi
fi

# 4. Dosya sistemi yeniden boyutlandırma
echo -e "${YELLOW}4. Dosya sistemi yeniden boyutlandırılıyor (resize2fs)...${NC}"
RESIZE_OUTPUT=$(resize2fs "${LV_PATH}" 2>&1)
RESIZE_EXIT_CODE=$?

if [ $RESIZE_EXIT_CODE -eq 0 ]; then
  echo -e "${GREEN}✓ Dosya sistemi başarıyla yeniden boyutlandırıldı${NC}"
elif echo "$RESIZE_OUTPUT" | grep -qi "nothing to do\|already.*size"; then
  echo -e "${YELLOW}⚠ Dosya sistemi zaten maksimum boyutta${NC}"
else
  echo -e "${RED}✗ resize2fs başarısız!${NC}"
  echo "$RESIZE_OUTPUT"
  exit 1
fi

# Sonuç
echo -e "\n${GREEN}[6/6] Disk büyütme işlemi tamamlandı!${NC}"
echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}✓ Başarılı!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo ""

# Güncel disk durumu
echo -e "${GREEN}Güncel disk durumu:${NC}"
lsblk
echo ""
echo -e "${GREEN}Güncel disk kullanımı:${NC}"
df -h

# Son durum değerlerini al (root filesystem)
FINAL_USAGE=$(df -h / | tail -1 | awk '{print $5}' | sed 's/%//')
FINAL_SIZE=$(df -h / | tail -1 | awk '{print $2}')
FINAL_USED=$(df -h / | tail -1 | awk '{print $3}')
FINAL_AVAIL=$(df -h / | tail -1 | awk '{print $4}')

# Karşılaştırma raporu
echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}📊 Disk Büyütme Raporu${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${YELLOW}Önceki Durum:${NC}"
echo -e "  Boyut: ${INITIAL_SIZE} | Kullanılan: ${INITIAL_USED} | Boş: ${INITIAL_AVAIL} | Kullanım: ${INITIAL_USAGE}%"
echo ""
echo -e "${YELLOW}Yeni Durum:${NC}"
echo -e "  Boyut: ${FINAL_SIZE} | Kullanılan: ${FINAL_USED} | Boş: ${FINAL_AVAIL} | Kullanım: ${FINAL_USAGE}%"
echo ""

# Yüzde değişimini hesapla
if [ -n "$INITIAL_USAGE" ] && [ -n "$FINAL_USAGE" ]; then
  USAGE_DIFF=$((INITIAL_USAGE - FINAL_USAGE))
  if [ "$USAGE_DIFF" -gt 0 ]; then
    echo -e "${GREEN}✓ Kullanım yüzdesi ${INITIAL_USAGE}%'den ${FINAL_USAGE}%'e düştü (${USAGE_DIFF}% azalma)${NC}"
  elif [ "$USAGE_DIFF" -lt 0 ]; then
    echo -e "${YELLOW}⚠ Kullanım yüzdesi ${INITIAL_USAGE}%'den ${FINAL_USAGE}%'e yükseldi${NC}"
  else
    echo -e "${GREEN}✓ Kullanım yüzdesi değişmedi (${FINAL_USAGE}%)${NC}"
  fi
fi

echo ""
echo -e "${GREEN}Başarılar! 🚀${NC}"
echo -e "${BLUE}Log dosyası: $LOG_FILE${NC}"

exit 0

