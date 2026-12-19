#!/bin/bash
# Memantau alamat terowongan Cloudflare dan memperbarui website publik bila alamatnya berubah.
# Dijalankan systemd tiap menit (lihat pantau-terowongan.service/.timer). Tanpa akses baru: hanya membaca log wadah terowongan,
# lalu memanggil backend/sinkron_terowongan.py di dalam wadah server, yang memakai token GitHub tersimpan di admin.
#
# Aman dijalankan berulang: bila alamat sama dengan yang tersimpan, skrip sinkron tidak melakukan apa pun dan tidak menerbitkan.
# Hanya alamat berbentuk https://xxxx.trycloudflare.com yang diterima (diperiksa ulang di skrip sinkron).
set -u
TEROWONGAN=${TEROWONGAN:-project-terowongan-1}
SERVER=${SERVER:-project-website-api-1}
LOG=${LOG:-/var/log/pantau-terowongan.log}

# alamat TERBARU di log (terowongan yang dimulai ulang menulis alamat baru di akhir)
ALAMAT=$(docker logs "$TEROWONGAN" 2>&1 | grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' | tail -n 1)
[ -z "$ALAMAT" ] && exit 0

HASIL=$(docker exec -w /srv/backend "$SERVER" python sinkron_terowongan.py "$ALAMAT" 2>&1); KODE=$?
# hanya catat bila ada perubahan atau galat; "Sudah sama" tidak perlu memenuhi log tiap menit
if ! echo "$HASIL" | grep -q "Sudah sama"; then
  { echo "[$(date '+%F %T')] kode=$KODE"; echo "$HASIL" | sed 's/^/    /'; } >> "$LOG"
fi
exit $KODE
