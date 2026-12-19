#!/bin/bash
# Uji menu Terbitkan website: ekspor berkas statis yang benar, token terenkripsi dan tidak bocor, alur Git Data ke GitHub (GitHub PALSU, bukan GitHub asli).
# Variabel: B (API uji), G (alamat GitHub palsu dari mesin uji), DB (wadah Postgres uji), M (Mailpit uji).
B=${B:-http://127.0.0.1:8330}; G=${G:-http://127.0.0.1:8450}; M=${M:-http://127.0.0.1:8026}; J='Content-Type: application/json'
API=${API:-uji-api}; DB=${DB:-uji-pg}; PG="docker exec $DB psql -tA -U postgres -d website"
PASS=0; FAIL=0
ok(){ if [ "$2" = "$3" ]; then PASS=$((PASS+1)); echo "LULUS  $1"; else FAIL=$((FAIL+1)); echo "GAGAL  $1 (dapat '$2', harus '$3')"; fi; }
has(){ if echo "$2" | grep -q -- "$3"; then PASS=$((PASS+1)); echo "LULUS  $1"; else FAIL=$((FAIL+1)); echo "GAGAL  $1 (tidak memuat '$3'): $(echo "$2" | cut -c1-200)"; fi; }
hasnot(){ if echo "$2" | grep -q -- "$3"; then FAIL=$((FAIL+1)); echo "GAGAL  $1 (memuat '$3')"; else PASS=$((PASS+1)); echo "LULUS  $1"; fi; }
code(){ curl -s -o /dev/null -w '%{http_code}' "$@"; }
post(){ curl -s -b /tmp/p1 -X POST "$B$1" -H "$J" -d "$2"; }
state(){ curl -s $G/_state; }

echo "--- tanpa login semua ditolak"
ok "GET publish" "$(code $B/api/admin/publish)" 401
ok "POST publish/settings" "$(code -X POST $B/api/admin/publish/settings -H "$J" -d '{"repo":"a/b"}')" 401
ok "POST publish" "$(code -X POST $B/api/admin/publish)" 401

echo "--- akun uji"
curl -s -X DELETE $M/api/v1/messages >/dev/null
code -X POST $B/api/admin/setup -H "$J" -d '{"username":"Rustam","password":"SandiLama-123","email":"rustam.uji@example.com","email_confirm":"rustam.uji@example.com"}' >/dev/null
sleep 2; id=$(curl -s $M/api/v1/messages | sed -E 's/.*"messages":\[\{"ID":"([^"]+)".*/\1/'); CT=$(curl -s $M/api/v1/message/$id | grep -o "confirm=[A-Za-z0-9_-]*" | head -1 | sed 's/confirm=//')
ok "akun dibuat" "$(code -c /tmp/p1 -X POST $B/api/admin/setup/confirm -H "$J" -d "{\"token\":\"$CT\"}")" 200

echo "--- sebelum diisi"
has "belum pernah diterbitkan" "$(curl -s -b /tmp/p1 $B/api/admin/publish)" '"token_state":"none"'
has "terbit tanpa repositori: pesan jelas" "$(post /api/admin/publish)" 'repositori'
echo "--- validasi pengaturan"
has "repositori salah bentuk ditolak" "$(post /api/admin/publish/settings '{"repo":"tanpa-garis-miring"}')" 'pemilik/nama'
has "repositori dengan spasi ditolak" "$(post /api/admin/publish/settings '{"repo":"a b/c"}')" 'pemilik/nama'
has "branch dengan .. ditolak" "$(post /api/admin/publish/settings '{"repo":"uji/situs","branch":"a/../b"}')" 'branch'
has "token berspasi ditolak" "$(post /api/admin/publish/settings '{"repo":"uji/situs","token":"abc def"}')" 'spasi'

echo "--- simpan pengaturan + token"
R=$(post /api/admin/publish/settings '{"repo":"uji/situs","branch":"gh-pages","token":"TOKEN-UJI-BENAR"}')
has "simpan berhasil" "$R" '"success":true'
hasnot "jawaban tidak memuat token" "$R" 'TOKEN-UJI-BENAR'
hasnot "GET tidak memuat token" "$(curl -s -b /tmp/p1 $B/api/admin/publish)" 'TOKEN-UJI-BENAR'
has "status token: tersimpan" "$(curl -s -b /tmp/p1 $B/api/admin/publish)" '"token_state":"db"'
RAW=$($PG -c "select value from email_settings where key='github_token'")
hasnot "token di database tidak polos" "$RAW" 'TOKEN-UJI-BENAR'
has "token di database terenkripsi (gAAAA...)" "$RAW" '^gAAAA'
ok "audit tidak memuat token" "$($PG -c "select count(*) from admin_audit where detail like '%TOKEN-UJI%'")" 0

echo "--- terbit sungguhan (ke GitHub palsu)"
R=$(post /api/admin/publish)
has "terbit berhasil" "$R" '"success":true'
has "jawaban memuat alamat GitHub Pages" "$R" 'https://uji.github.io/situs/'
has "jawaban memuat jumlah berkas dan commit" "$R" '"files":[0-9]'
S=$(state)
has "branch gh-pages dibuat" "$S" '"gh-pages"'
has "tanpa base_tree (berkas yang dihapus ikut hilang)" "$S" 'POST /repos/uji/situs/git/trees'
has "token yang dikirim ke GitHub sama dengan yang disimpan" "$S" '"TOKEN-UJI-BENAR"'

echo "--- isi yang diterbitkan"
has "index.html ada" "$S" '"index.html"'
has "404.html ada" "$S" '"404.html"'
has ".nojekyll ada" "$S" '".nojekyll"'
has "robots.txt dan sitemap ada" "$S" '"sitemap.xml"'
has "css dan js ada" "$S" '"css/style.css".*"js/variabel.js"\|"js/variabel.js".*"css/style.css"'
for terlarang in '"backend/' '"admin/' '"database/' '"docker-compose.yml"' '".env"' '"tests/' '"scripts/' '"docs/' '"README.md"' '".git' ; do
  hasnot "tidak diterbitkan: $terlarang" "$S" "$terlarang"
done
hasnot "isi tidak memuat sandi database atau SMTP" "$S" 'postgresql://'
hasnot "isi tidak memuat token" "$S" 'TOKEN-UJI-BENAR\\\\\|TOKEN-UJI-BENAR[^"]*[^"]*"[a-z]*":"'

echo "--- perubahan admin ikut terbit; formulir tidak menunjuk server yang tidak ada"
post /api/admin/settings '{"values":{"name":"PT Uji Terbit Satu","formEndpoint":"/api/contact"}}' >/dev/null
post /api/admin/publish >/dev/null
S=$(state)
has "nama dari admin ada di variabel.js yang diterbitkan" "$S" 'PT Uji Terbit Satu'
has "formEndpoint /api/contact dikosongkan di hasil terbit" "$S" '\\"formEndpoint\\": \\"\\"\|"formEndpoint": ""'
hasnot "tidak ada /api/contact di berkas yang diterbitkan" "$(echo "$S" | grep -o '"formEndpoint": *"[^"]*"' | head -3)" '/api/contact'
post /api/admin/settings '{"values":{"formEndpoint":"https://api.web3forms.com/submit"}}' >/dev/null
post /api/admin/publish >/dev/null
has "layanan formulir luar (Web3Forms) dipertahankan" "$(state)" 'api.web3forms.com/submit'

echo "--- alamat di dalam hasil terbit mengikuti tempat terbitnya (github.io/situs/), bukan domain contoh"
S=$(state)
hasnot "tidak ada domain contoh bawaan di hasil terbit" "$S" 'www.rustamhidayatsimatupang.com'
has "alamat kanonis di index.html menunjuk ke GitHub Pages" "$S" 'https://uji.github.io/situs/'
hasnot "tidak ada berkas CNAME (domain bawaan bukan milik pengguna)" "$S" '"CNAME"'
has "404.html memakai awalan /situs/ di jalur absolut" "$S" 'href=\\"/situs/'
hasnot "404.html tidak lagi punya jalur absolut tanpa awalan" "$(echo "$S" | grep -o 'src=\\"/assets[^ ]*')" '/assets'
has "start_url manifest memakai sub-alamat" "$S" 'start_url\\": \\"/situs/'

echo "--- alamat penerima formulir (terowongan) dipakai di hasil terbit"
has "simpan alamat penerima formulir" "$(post /api/admin/publish/settings '{"repo":"uji/situs","form_url":"https://abc-def.trycloudflare.com/api/contact"}')" '"form_url":"https://abc-def.trycloudflare.com/api/contact"'
has "alamat tanpa https ditolak" "$(post /api/admin/publish/settings '{"repo":"uji/situs","form_url":"http://abc.trycloudflare.com/api/contact"}')" 'HTTPS'
has "alamat bukan /api/contact ditolak" "$(post /api/admin/publish/settings '{"repo":"uji/situs","form_url":"https://abc.trycloudflare.com/api/admin"}')" 'HTTPS'
post /api/admin/settings '{"values":{"formEndpoint":"/api/contact"}}' >/dev/null
post /api/admin/publish >/dev/null
has "formEndpoint di hasil terbit memakai alamat terowongan" "$(state)" 'abc-def.trycloudflare.com/api/contact'
hasnot "alamat /api/contact lokal tidak bocor ke hasil terbit" "$(state | grep -o '"formEndpoint\\\\": \\\\"[^\\\\]*')" '\\"/api/contact'

echo "--- commit kedua menumpuk di branch yang sama"
has "commit kedua punya induk" "$(state)" '"parents": \["'

# pembatas laju dipakai tes di atas (6 kali per 15 menit): mulai ulang API uji agar bagian berikut mulai dari bersih
docker restart ${API:-uji-api} >/dev/null; sleep 6; code -c /tmp/p1 -X POST $B/api/admin/login -H "$J" -d '{"username":"Rustam","password":"SandiLama-123"}' >/dev/null

echo "--- galat dari GitHub dijelaskan, token tidak bocor"
post /api/admin/publish/settings '{"repo":"uji/situs","token":"TOKEN-KADALUWARSA"}' >/dev/null
R=$(post /api/admin/publish); has "token kadaluwarsa: pesan jelas" "$R" 'Token GitHub ditolak'; hasnot "pesan tidak memuat token" "$R" 'TOKEN-KADALUWARSA'
post /api/admin/publish/settings '{"repo":"uji/situs","token":"TOKEN-TANPA-IZIN"}' >/dev/null
has "token tanpa izin tulis: pesan jelas" "$(post /api/admin/publish)" 'izin menulis'
post /api/admin/publish/settings '{"repo":"orang/tidak-ada","token":"TOKEN-UJI-BENAR"}' >/dev/null
has "repositori tidak ada: pesan jelas" "$(post /api/admin/publish)" 'tidak ditemukan'
ok "audit mencatat terbit-gagal" "$($PG -c "select count(*)>0 from admin_audit where action='terbit-gagal'")" t

echo "--- hapus token"
has "hapus token" "$(post /api/admin/publish/settings '{"repo":"uji/situs","clear_token":true}')" '"token_state":"none"'
has "terbit tanpa token: pesan jelas" "$(post /api/admin/publish)" 'token GitHub'

docker restart ${API:-uji-api} >/dev/null; sleep 6; code -c /tmp/p1 -X POST $B/api/admin/login -H "$J" -d '{"username":"Rustam","password":"SandiLama-123"}' >/dev/null

echo "--- pembatas laju"
post /api/admin/publish/settings '{"repo":"uji/situs","token":"TOKEN-UJI-BENAR"}' >/dev/null
SEQ=""; for i in 1 2 3 4 5 6 7; do SEQ="$SEQ $(code -b /tmp/p1 -X POST $B/api/admin/publish)"; done; echo "   urutan:$SEQ"
has "terlalu sering menerbitkan: 429" "$SEQ" '429'

echo
echo "HASIL: $PASS lulus, $FAIL gagal"
[ "$FAIL" = 0 ]
