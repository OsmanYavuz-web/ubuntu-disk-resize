#!/usr/bin/env bash
# Ubuntu Otomatik Disk Büyütme Scripti (Evrensel Sürüm)
# LVM (Logical Volume Manager) ve Standart (Non-LVM) disk yapılarını destekler
# Kullanım: sudo bash disk-resize.sh
#
# Geliştirici: Osman Yavuz & Yapay Zeka Desteği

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
echo "║      Ubuntu Otomatik Disk Büyütme Scripti              ║"
echo "║      LVM & Standart (Non-LVM) Destekli                 ║"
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
df -h /
echo ""

INITIAL_USAGE=$(df -h / | tail -1 | awk '{print $5}' | sed 's/%//')
INITIAL_SIZE=$(df -h / | tail -1 | awk '{print $2}')
INITIAL_USED=$(df -h / | tail -1 | awk '{print $3}')
INITIAL_AVAIL=$(df -h / | tail -1 | awk '{print $4}')

# Mimari Tespiti
echo -e "\n${GREEN}[3/6] Disk mimarisi tespit ediliyor...${NC}"

# Kök dizinin bağlı olduğu ana cihazı bul (/dev/sda1 veya /dev/mapper/...)
ROOT_DEV=$(findmnt -n -o SOURCE /)
FS_TYPE=$(findmnt -n -o FSTYPE /)
IS_LVM=0

if command -v lvs >/dev/null 2>&1 && lvs "$ROOT_DEV" >/dev/null 2>&1; then
    IS_LVM=1
    LV_PATH="$ROOT_DEV"
    VG_NAME=$(lvs --noheadings -o vg_name "$LV_PATH" | tr -d ' ')
    WORK_PART=$(pvs --noheadings -o pv_name,vg_name | awk -v vg="$VG_NAME" '$2==vg {print $1}' | head -1)
    echo -e "${GREEN}✓ LVM Mimarisi tespit edildi.${NC}"
    echo -e "  Volume Group: ${VG_NAME}"
    echo -e "  Logical Volume: ${LV_PATH}"
    echo -e "  Fiziksel Disk Bölümü (PV): ${WORK_PART}"
else
    WORK_PART="$ROOT_DEV"
    echo -e "${GREEN}✓ Standart (Non-LVM) Disk Mimarisi tespit edildi.${NC}"
    echo -e "  Disk Bölümü: ${WORK_PART}"
fi

# Ana disk ve partition numarasını sistem dosyalarından çekme (Daha güvenilir yöntem)
echo -e "\n${GREEN}[4/6] Ana disk ve bölüm detayları çözümleniyor...${NC}"
PART_NAME=$(basename "$WORK_PART")

if [ -f "/sys/class/block/$PART_NAME/partition" ]; then
    PART_NUM=$(cat "/sys/class/block/$PART_NAME/partition")
    PARENT_NAME=$(lsblk -no PKNAME "$WORK_PART" | head -1)
    DISK_DEVICE="/dev/$PARENT_NAME"
    echo -e "${GREEN}✓ Ana Disk: ${DISK_DEVICE}${NC}"
    echo -e "${GREEN}✓ Bölüm No: ${PART_NUM}${NC}"
else
    echo -e "${RED}Kök dizin bir partition üzerinde değil. İşlem durduruluyor.${NC}"
    exit 1
fi

# Onay
echo ""
echo -e "${YELLOW}Bu script şunları yapacak:${NC}"
echo "  1. growpart ${DISK_DEVICE} ${PART_NUM} (Ana bölümü genişlet)"

if [ $IS_LVM -eq 1 ]; then
    echo "  2. pvresize ${WORK_PART} (Fiziksel LVM alanını genişlet)"
    echo "  3. lvextend -l +100%FREE ${LV_PATH} (Mantıksal sürücüyü genişlet)"
    if [ "$FS_TYPE" = "xfs" ]; then 
        echo "  4. xfs_growfs / (XFS Dosya sistemini genişlet)"
    else 
        echo "  4. resize2fs ${LV_PATH} (EXT Dosya sistemini genişlet)"
    fi
else
    if [ "$FS_TYPE" = "xfs" ]; then 
        echo "  2. xfs_growfs / (XFS Dosya sistemini genişlet)"
    else 
        echo "  2. resize2fs ${WORK_PART} (EXT Dosya sistemini genişlet)"
    fi
fi

echo ""
echo -e "${YELLOW}Devam etmek istiyor musunuz? (y/N)${NC}"
read -r REPLY
if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
  echo "İptal edildi."
  exit 0
fi

# Disk büyütme işlemleri
echo -e "\n${GREEN}[5/6] Disk büyütme işlemleri başlatılıyor...${NC}"

# 1. Partition büyütme (Ortak Adım)
echo -e "${YELLOW}-> Partition büyütülüyor (growpart)...${NC}"
if growpart "${DISK_DEVICE}" "${PART_NUM}"; then
  echo -e "${GREEN}✓ Partition başarıyla büyütüldü${NC}"
else
  echo -e "${YELLOW}⚠ growpart uyarı verdi (partition zaten maksimum boyutta olabilir)${NC}"
fi

# 2. LVM veya Standart İşlemleri
if [ $IS_LVM -eq 1 ]; then
    echo -e "${YELLOW}-> Physical Volume yeniden boyutlandırılıyor (pvresize)...${NC}"
    if pvresize "${WORK_PART}"; then
        echo -e "${GREEN}✓ Physical Volume başarıyla yeniden boyutlandırıldı${NC}"
    else
        echo -e "${RED}✗ pvresize başarısız!${NC}"
        exit 1
    fi

    echo -e "${YELLOW}-> Logical Volume genişletiliyor (lvextend)...${NC}"
    set +e
    LVM_OUTPUT=$(lvextend -l +100%FREE "${LV_PATH}" 2>&1)
    LVM_EXIT=$?
    set -e
    
    if [ $LVM_EXIT -eq 0 ] && ! echo "$LVM_OUTPUT" | grep -qi "matches existing size"; then
        echo -e "${GREEN}✓ Logical Volume başarıyla genişletildi${NC}"
    else
        echo -e "${YELLOW}⚠ Logical Volume zaten maksimum boyutta${NC}"
    fi
    
    TARGET_RESIZE_PATH="${LV_PATH}"
else
    TARGET_RESIZE_PATH="${WORK_PART}"
fi

# 3. Dosya sistemi yeniden boyutlandırma (Ortak Adım)
echo -e "${YELLOW}-> Dosya sistemi yeniden boyutlandırılıyor...${NC}"
set +e
if [ "$FS_TYPE" = "xfs" ]; then
    RESIZE_OUTPUT=$(xfs_growfs / 2>&1)
else
    RESIZE_OUTPUT=$(resize2fs "${TARGET_RESIZE_PATH}" 2>&1)
fi
RESIZE_EXIT_CODE=$?
set -e

if [ $RESIZE_EXIT_CODE -eq 0 ]; then
  echo -e "${GREEN}✓ Dosya sistemi başarıyla yeniden boyutlandırıldı${NC}"
elif echo "$RESIZE_OUTPUT" | grep -qi "nothing to do\|already.*size\|data blocks unchanged"; then
  echo -e "${YELLOW}⚠ Dosya sistemi zaten maksimum boyutta${NC}"
else
  echo -e "${RED}✗ Dosya sistemi genişletme başarısız!${NC}"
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

# Son durum değerlerini al (root filesystem)
FINAL_USAGE=$(df -h / | tail -1 | awk '{print $5}' | sed 's/%//')
FINAL_SIZE=$(df -h / | tail -1 | awk '{print $2}')
FINAL_USED=$(df -h / | tail -1 | awk '{print $3}')
FINAL_AVAIL=$(df -h / | tail -1 | awk '{print $4}')

# Karşılaştırma raporu
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}📊 Disk Büyütme Raporu${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo -e "${YELLOW}Önceki Durum:${NC} Boyut: ${INITIAL_SIZE} | Kullanılan: ${INITIAL_USED} | Boş: ${INITIAL_AVAIL} | Kullanım: ${INITIAL_USAGE}%"
echo -e "${YELLOW}Yeni Durum:  ${NC} Boyut: ${FINAL_SIZE} | Kullanılan: ${FINAL_USED} | Boş: ${FINAL_AVAIL} | Kullanım: ${FINAL_USAGE}%"
echo ""

if [ -n "$INITIAL_USAGE" ] && [ -n "$FINAL_USAGE" ]; then
  USAGE_DIFF=$((INITIAL_USAGE - FINAL_USAGE))
  if [ "$USAGE_DIFF" -gt 0 ]; then
    echo -e "${GREEN}✓ Kullanım yüzdesi ${INITIAL_USAGE}%'den ${FINAL_USAGE}%'e düştü (${USAGE_DIFF}% azalma)${NC}"
  else
    echo -e "${GREEN}✓ Kullanım yüzdesi stabil (${FINAL_USAGE}%)${NC}"
  fi
fi

echo ""
echo -e "${GREEN}Başarılar! 🚀${NC}"
exit 0