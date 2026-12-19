#!/bin/bash
# Uji lamaran kerja: formulir publik /api/apply (data + CV), aturan berkas, penyimpanan di database, dan menu admin (daftar, unduh CV, baca, hapus).
# Variabel: B (API uji), M (Mailpit uji), DB (wadah Postgres uji), API (wadah API uji).
B=${B:-http://127.0.0.1:8330}; M=${M:-http://127.0.0.1:8026}; J='Content-Type: application/json'
API=${API:-uji-api}; DB=${DB:-uji-pg}; PG="docker exec $DB psql -tA -U postgres -d website"
PASS=0; FAIL=0; T=$(mktemp -d)
ok(){ if [ "$2" = "$3" ]; then PASS=$((PASS+1)); echo "LULUS  $1"; else FAIL=$((FAIL+1)); echo "GAGAL  $1 (dapat '$2', harus '$3')"; fi; }
has(){ if echo "$2" | grep -q -- "$3"; then PASS=$((PASS+1)); echo "LULUS  $1"; else FAIL=$((FAIL+1)); echo "GAGAL  $1 (tidak memuat '$3'): $(echo "$2" | cut -c1-200)"; fi; }
code(){ curl -s -o /dev/null -w '%{http_code}' "$@"; }
apply(){ curl -s -w '|%{http_code}' -X POST $B/api/apply "$@"; }   # keluaran: badan|kode

# berkas contoh
printf '%%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%%%EOF\n' > $T/cv.pdf
printf '\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1 dokumen word lama' > $T/cv.doc
printf 'PK\x03\x04 word/document.xml isi' > $T/cv.docx
printf 'PK\x03\x04 ini zip biasa tanpa folder dokumen' > $T/zipbiasa.docx
printf 'ini hanya teks biasa' > $T/palsu.pdf
printf 'MZ\x90\x00 program' > $T/virus.exe
printf '<?php echo 1;' > $T/shell.php.pdf
(printf '%%PDF-1.4\n'; head -c 5300000 /dev/zero) > $T/besar.pdf

echo "--- admin tanpa login ditolak"
ok "GET daftar lamaran" "$(code $B/api/admin/applications)" 401
ok "GET unduh CV" "$(code $B/api/admin/applications/1/cv)" 401
ok "POST tandai dibaca" "$(code -X POST $B/api/admin/applications/1/read)" 401
ok "DELETE hapus" "$(code -X DELETE $B/api/admin/applications/1)" 401

echo "--- kirim lamaran dari website (tanpa login, seperti pengunjung)"
R=$(apply -F position="Site Engineer (Sipil)" -F name="Budi Santoso" -F email=budi@contoh.id -F phone=0812345 -F message="Saya berminat." -F "cv=@$T/cv.pdf;filename=CV Budi.pdf")
has "lamaran PDF diterima" "$R" '"success":true}|200'
R=$(apply -F position="Akuntan" -F name="Sari" -F email=sari@contoh.id -F "cv=@$T/cv.docx;filename=cv-sari.docx")
has "lamaran .docx diterima" "$R" '"success":true}|200'
R=$(apply -F position="Akuntan" -F name="Dewi" -F email=dewi@contoh.id -F "cv=@$T/cv.doc;filename=cv-dewi.doc")
has "lamaran .doc diterima" "$R" '"success":true}|200'
ok "tiga lamaran tersimpan di database" "$($PG -c 'select count(*) from job_applications')" 3
ok "CV tersimpan utuh di database (byte sama)" "$($PG -c "select encode(cv_data,'hex') from job_applications where name='Budi Santoso'")" "$(od -An -v -tx1 $T/cv.pdf | tr -d ' \n')"

echo "--- aturan isian dan berkas"
has "tanpa CV ditolak" "$(apply -F position=X -F name=A -F email=a@b.id)" '}|422'
has "nama kosong ditolak" "$(apply -F position=X -F name= -F email=a@b.id -F "cv=@$T/cv.pdf")" 'Nama wajib'
has "email tidak valid ditolak" "$(apply -F position=X -F name=A -F email=bukan-email -F "cv=@$T/cv.pdf")" 'email tidak valid'
has "teks yang dinamai .pdf ditolak (isi tidak cocok)" "$(apply -F position=X -F name=A -F email=a@b.id -F "cv=@$T/palsu.pdf")" 'tidak sesuai'
has ".exe ditolak" "$(apply -F position=X -F name=A -F email=a@b.id -F "cv=@$T/virus.exe")" 'PDF atau Word'
has ".php.pdf berisi skrip ditolak" "$(apply -F position=X -F name=A -F email=a@b.id -F "cv=@$T/shell.php.pdf")" 'tidak sesuai'
has ".docx yang hanya zip biasa ditolak" "$(apply -F position=X -F name=A -F email=a@b.id -F "cv=@$T/zipbiasa.docx")" 'tidak sesuai'
has "CV lebih dari 5 MB ditolak" "$(apply -F position=X -F name=A -F email=a@b.id -F "cv=@$T/besar.pdf")" '5 MB'
ok "yang ditolak tidak tersimpan (tetap 3)" "$($PG -c 'select count(*) from job_applications')" 3
R=$(apply -F position=X -F name=Bot -F email=bot@b.id -F website=http://spam.example -F "cv=@$T/cv.pdf")
has "kolom jebakan bot: dijawab berhasil" "$R" '"success":true}|200'
ok "kolom jebakan bot: tidak disimpan" "$($PG -c "select count(*) from job_applications where name='Bot'")" 0
# nama berkas jahat tidak dipakai sebagai jalur
apply -F position=X -F name=Jahat -F email=j@b.id -F "cv=@$T/cv.pdf;filename=../../etc/passwd.pdf" >/dev/null
ok "nama berkas berisi ../ dipotong" "$($PG -c "select cv_name from job_applications where name='Jahat'")" "passwd.pdf"

echo "--- akun admin uji"
curl -s -X DELETE $M/api/v1/messages >/dev/null
code -X POST $B/api/admin/setup -H "$J" -d '{"username":"Rustam","password":"SandiLama-123","email":"rustam.uji@example.com","email_confirm":"rustam.uji@example.com"}' >/dev/null
sleep 2; id=$(curl -s $M/api/v1/messages | sed -E 's/.*"messages":\[\{"ID":"([^"]+)".*/\1/'); CT=$(curl -s $M/api/v1/message/$id | grep -o "confirm=[A-Za-z0-9_-]*" | head -1 | sed 's/confirm=//')
ok "akun dibuat" "$(code -c $T/ck -X POST $B/api/admin/setup/confirm -H "$J" -d "{\"token\":\"$CT\"}")" 200

echo "--- menu admin: daftar"
L=$(curl -s -b $T/ck $B/api/admin/applications)
has "daftar memuat pelamar" "$L" 'Budi Santoso'
has "daftar memuat posisi" "$L" 'Site Engineer (Sipil)'
has "daftar memuat nama berkas" "$L" 'CV Budi.pdf'
has "daftar memuat ukuran CV" "$L" '"cv_size"'
has "daftar TIDAK memuat isi CV" "$(echo "$L" | grep -c 'cv_data')" '^0$'
has "lamaran baru berstatus belum dibaca" "$L" '"is_read":false'
BID=$(echo "$L" | grep -o '"id":[0-9]*,"position":"Site Engineer (Sipil)"' | grep -o '[0-9]*' | head -1)

echo "--- unduh CV"
curl -s -D $T/h -b $T/ck -o $T/unduh.pdf $B/api/admin/applications/$BID/cv
has "jenis berkas PDF" "$(tr 'A-Z' 'a-z' < $T/h)" 'content-type: application/pdf'
has "diunduh sebagai lampiran" "$(cat $T/h)" 'attachment; filename="cv-'
has "nosniff terpasang" "$(cat $T/h | tr 'A-Z' 'a-z')" 'x-content-type-options: nosniff'
ok "isi unduhan sama persis dengan yang diunggah" "$(cmp -s $T/cv.pdf $T/unduh.pdf && echo sama || echo beda)" sama
ok "CV lamaran yang tidak ada: 404" "$(code -b $T/ck $B/api/admin/applications/999999/cv)" 404
has "unduh tercatat di audit" "$($PG -c "select count(*) from admin_audit where action='unduh-cv'")" '^[1-9]'

echo "--- tandai dibaca dan hapus"
ok "tandai dibaca" "$(code -b $T/ck -X POST $B/api/admin/applications/$BID/read)" 200
has "status menjadi dibaca" "$($PG -c "select is_read from job_applications where id=$BID")" '^t$'
ok "hapus lamaran" "$(code -b $T/ck -X DELETE $B/api/admin/applications/$BID)" 200
ok "hapus: CV ikut hilang dari database" "$($PG -c "select count(*) from job_applications where id=$BID")" 0
ok "setelah hapus, unduh 404" "$(code -b $T/ck $B/api/admin/applications/$BID/cv)" 404
has "hapus tercatat di audit" "$($PG -c "select count(*) from admin_audit where action='hapus-lamaran'")" '^[1-9]'

echo "--- keamanan: CV tidak bisa diambil lewat folder umum"
ok "CV tidak tersedia di /assets/img" "$(code $B/assets/img/cv.pdf)" 404
has "GET /api/apply tidak melayani apa pun (404 atau 405)" "$(code $B/api/apply)" "^40[45]$"

echo "--- pembatas: terlalu banyak lamaran dari satu alamat"
for i in $(seq 1 12); do R=$(apply -F position=X -F name=Banjir$i -F email=b$i@b.id -F "cv=@$T/cv.pdf"); done
has "lamaran berlebihan dijawab 429" "$R" '}|429'

rm -rf $T
echo; echo "HASIL: $PASS lulus, $FAIL gagal"; [ $FAIL -eq 0 ]
