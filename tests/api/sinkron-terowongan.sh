#!/bin/bash
# Uji backend/sinkron_terowongan.py: alamat terowongan yang berubah disimpan lalu website diterbitkan ulang (ke GitHub PALSU, bukan GitHub asli).
# Variabel: B (API uji), G (alamat GitHub palsu), DB (Postgres uji), M (Mailpit uji), API (wadah API uji).
B=${B:-http://127.0.0.1:8330}; G=${G:-http://127.0.0.1:8450}; M=${M:-http://127.0.0.1:8026}; J='Content-Type: application/json'
API=${API:-uji-api}; DB=${DB:-uji-pg}; PG="docker exec $DB psql -tA -U postgres -d website"
PASS=0; FAIL=0; T=$(mktemp -d)
ok(){ if [ "$2" = "$3" ]; then PASS=$((PASS+1)); echo "LULUS  $1"; else FAIL=$((FAIL+1)); echo "GAGAL  $1 (dapat '$2', harus '$3')"; fi; }
has(){ if echo "$2" | grep -q -- "$3"; then PASS=$((PASS+1)); echo "LULUS  $1"; else FAIL=$((FAIL+1)); echo "GAGAL  $1 (tidak memuat '$3'): $(echo "$2" | cut -c1-200)"; fi; }
hasnot(){ if echo "$2" | grep -q -- "$3"; then FAIL=$((FAIL+1)); echo "GAGAL  $1 (memuat '$3')"; else PASS=$((PASS+1)); echo "LULUS  $1"; fi; }
code(){ curl -s -o /dev/null -w '%{http_code}' "$@"; }
post(){ curl -s -b $T/ck -X POST "$B$1" -H "$J" -d "$2"; }
sinkron(){ docker exec -w /srv/backend $API python sinkron_terowongan.py "$@" 2>&1; echo "[kode $?]"; }
state(){ curl -s $G/_state; }

echo "--- akun dan pengaturan terbit"
curl -s -X DELETE $M/api/v1/messages >/dev/null
code -X POST $B/api/admin/setup -H "$J" -d '{"username":"Rustam","password":"SandiLama-123","email":"rustam.uji@example.com","email_confirm":"rustam.uji@example.com"}' >/dev/null
sleep 2; id=$(curl -s $M/api/v1/messages | sed -E 's/.*"messages":\[\{"ID":"([^"]+)".*/\1/'); CT=$(curl -s $M/api/v1/message/$id | grep -o "confirm=[A-Za-z0-9_-]*" | head -1 | sed 's/confirm=//')
ok "akun dibuat" "$(code -c $T/ck -X POST $B/api/admin/setup/confirm -H "$J" -d "{\"token\":\"$CT\"}")" 200
has "pengaturan terbit tersimpan" "$(post /api/admin/publish/settings '{"repo":"uji/situs","branch":"gh-pages","token":"TOKEN-UJI-BENAR","form_url":"https://lama-lama.trycloudflare.com/api/contact"}')" '"success":true'

echo "--- masukan tidak sah ditolak, tidak ada yang berubah"
has "tanpa alamat: pesan pemakaian" "$(sinkron)" 'Beri satu alamat'
has "bukan trycloudflare ditolak" "$(sinkron https://jahat.example.com)" 'Beri satu alamat'
has "http (bukan https) ditolak" "$(sinkron http://abc.trycloudflare.com)" 'Beri satu alamat'
has "alamat dengan jalur tambahan ditolak" "$(sinkron https://abc.trycloudflare.com/admin)" 'Beri satu alamat'
has "alamat berisi spasi/perintah ditolak" "$(sinkron 'https://abc.trycloudflare.com; rm x')" 'Beri satu alamat'
ok "alamat tersimpan tidak berubah" "$($PG -c "select value from email_settings where key='form_public_url'")" "https://lama-lama.trycloudflare.com/api/contact"
ok "belum ada yang terbit ke GitHub palsu" "$(state | grep -c '"index.html"')" 0

echo "--- alamat sama: tidak ada yang dilakukan"
has "alamat sama dilaporkan, tidak diterbitkan" "$(sinkron https://lama-lama.trycloudflare.com)" 'Sudah sama'
ok "tetap belum ada terbitan" "$(state | grep -c '"index.html"')" 0

echo "--- --cek hanya melaporkan"
R=$(sinkron --cek https://baru-baru.trycloudflare.com)
has "--cek menyebut alamat lama dan baru" "$R" 'Alamat baru: https://baru-baru.trycloudflare.com/api/contact'
ok "--cek tidak mengubah alamat tersimpan" "$($PG -c "select value from email_settings where key='form_public_url'")" "https://lama-lama.trycloudflare.com/api/contact"
ok "--cek tidak menerbitkan" "$(state | grep -c '"index.html"')" 0

echo "--- alamat berubah: disimpan lalu diterbitkan ulang"
R=$(sinkron https://baru-baru.trycloudflare.com)
has "melaporkan diterbitkan" "$R" 'Diterbitkan:'
has "kode keluar 0" "$R" '\[kode 0\]'
ok "alamat baru tersimpan" "$($PG -c "select value from email_settings where key='form_public_url'")" "https://baru-baru.trycloudflare.com/api/contact"
S=$(state)
has "terbitan memuat alamat baru" "$S" 'baru-baru.trycloudflare.com/api/contact'
hasnot "terbitan tidak lagi memuat alamat lama" "$S" 'lama-lama.trycloudflare.com'
has "pesan commit menjelaskan pembaruan alamat" "$S" 'alamat jalur formulir diperbarui'
ok "dijalankan lagi dengan alamat yang sama: tidak menerbitkan lagi" "$(sinkron https://baru-baru.trycloudflare.com | grep -c 'Sudah sama')" 1

echo "--- token hilang: alamat tersimpan, tetapi pemakai diberi tahu"
post /api/admin/publish/settings '{"repo":"uji/situs","clear_token":true}' >/dev/null
R=$(sinkron https://ketiga-ketiga.trycloudflare.com)
has "dilaporkan belum bisa diterbitkan" "$R" 'belum diisi'
has "kode keluar 1" "$R" '\[kode 1\]'
ok "alamat tetap disimpan agar terbitan berikutnya benar" "$($PG -c "select value from email_settings where key='form_public_url'")" "https://ketiga-ketiga.trycloudflare.com/api/contact"

echo "--- token salah: galat GitHub dilaporkan tanpa membocorkan token"
post /api/admin/publish/settings '{"repo":"uji/situs","token":"TOKEN-KADALUWARSA"}' >/dev/null
R=$(sinkron https://keempat-keempat.trycloudflare.com)
has "galat dilaporkan" "$R" 'penerbitan gagal'
hasnot "keluaran tidak memuat token" "$R" 'TOKEN-KADALUWARSA'
has "kode keluar 1" "$R" '\[kode 1\]'

rm -rf $T
echo; echo "HASIL: $PASS lulus, $FAIL gagal"; [ $FAIL -eq 0 ]
