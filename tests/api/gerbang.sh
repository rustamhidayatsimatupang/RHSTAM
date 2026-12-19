#!/bin/bash
# Uji gerbang formulir publik (backend/gerbang): hanya POST /api/contact dan POST /api/apply yang diteruskan; alamat lain tidak pernah sampai ke server.
# Gerbang dijalankan di jaringan wadah API uji (--network container:), persis seperti di server (network_mode: host, 127.0.0.1).
# Variabel: API (wadah API uji), DB (Postgres uji), REPO (folder proyek, untuk berkas konfigurasi gerbang), CURL (gambar curl).
API=${API:-uji-api}; DB=${DB:-uji-pg}; REPO=${REPO:-$PWD}; CURL=${CURL:-curlimages/curl:8.10.1}; G=uji-gerbang
PG="docker exec $DB psql -tA -U postgres -d website"
PASS=0; FAIL=0; T=$(mktemp -d)
ok(){ if [ "$2" = "$3" ]; then PASS=$((PASS+1)); echo "LULUS  $1"; else FAIL=$((FAIL+1)); echo "GAGAL  $1 (dapat '$2', harus '$3')"; fi; }
has(){ if echo "$2" | grep -q -- "$3"; then PASS=$((PASS+1)); echo "LULUS  $1"; else FAIL=$((FAIL+1)); echo "GAGAL  $1 (tidak memuat '$3'): $(echo "$2" | cut -c1-200)"; fi; }
# curl dari DALAM jaringan API (seperti terowongan di komputer server). Berkas contoh dilampirkan lewat /t.
c(){ docker run --rm --network container:$API -v $T:/t:ro $CURL -s "$@"; }
cc(){ c -o /dev/null -w '%{http_code}' "$@"; }

printf '%%PDF-1.4\n1 0 obj<<>>endobj\n%%%%EOF\n' > $T/cv.pdf
(printf '%%PDF-1.4\n'; head -c 6500000 /dev/zero) > $T/besar.pdf
chmod -R a+rX $T

echo "--- konfigurasi gerbang valid"
docker rm -f $G >/dev/null 2>&1
ok "nginx -t lulus" "$(docker run --rm -v $REPO/backend/gerbang/nginx.conf:/etc/nginx/nginx.conf:ro -v $REPO/backend/gerbang/teruskan.conf:/etc/nginx/teruskan.conf:ro nginxinc/nginx-unprivileged:1.27-alpine nginx -t 2>&1 | grep -c 'test is successful')" 1
docker run -d --name $G --network container:$API --read-only --tmpfs /tmp --cap-drop ALL \
  -v $REPO/backend/gerbang/nginx.conf:/etc/nginx/nginx.conf:ro -v $REPO/backend/gerbang/teruskan.conf:/etc/nginx/teruskan.conf:ro \
  nginxinc/nginx-unprivileged:1.27-alpine >/dev/null
sleep 2
ok "gerbang hidup" "$(cc http://127.0.0.1:8481/healthz)" 200

echo "--- yang BOLEH lewat"
ok "POST /api/contact diteruskan ke server" "$(cc -X POST http://127.0.0.1:8481/api/contact -H 'Content-Type: application/json' -d '{"name":"Lewat Gerbang","email":"g@b.id","message":"Halo dari gerbang"}')" 200
ok "pesan kontak masuk database" "$($PG -c "select count(*) from contact_messages where name='Lewat Gerbang'")" 1
ok "POST /api/apply (dengan CV) diteruskan" "$(cc -X POST http://127.0.0.1:8481/api/apply -F position=Uji -F name='Pelamar Gerbang' -F email=p@b.id -F cv=@/t/cv.pdf)" 200
ok "lamaran + CV masuk database" "$($PG -c "select count(*) from job_applications where name='Pelamar Gerbang'")" 1
has "OPTIONS dari asal yang diizinkan: CORS diizinkan" "$(c -i -X OPTIONS http://127.0.0.1:8481/api/contact -H "Origin: https://uji.github.io" -H "Access-Control-Request-Method: POST" -H "Access-Control-Request-Headers: content-type" | tr A-Z a-z)" "access-control-allow-origin: https://uji.github.io"
has "jawaban lamaran memuat izin CORS untuk asal yang diizinkan" "$(c -i -X POST http://127.0.0.1:8481/api/apply -H "Origin: https://uji.github.io" -F position=Uji -F name=CorsOk -F email=c@b.id -F cv=@/t/cv.pdf | tr A-Z a-z)" "access-control-allow-origin: https://uji.github.io"
ok "asal tidak dikenal tidak mendapat izin CORS" "$(c -i -X POST http://127.0.0.1:8481/api/apply -H "Origin: https://jahat.example" -F position=Uji -F name=CorsJahat -F email=j@b.id -F cv=@/t/cv.pdf | tr A-Z a-z | grep -c "access-control-allow-origin: https://jahat")" 0

echo "--- yang TIDAK boleh lewat (tidak pernah sampai ke server)"
for p in / /admin /admin/ /api/admin/applications /api/admin/messages /api/admin/login /api/admin/publish /api/health /.env /backend/main.py /assets/logo.svg /api/contact/../admin; do
  ok "GET $p ditolak" "$(cc http://127.0.0.1:8481$p)" 404
done
ok "POST /api/admin/login ditolak (404)" "$(cc -X POST http://127.0.0.1:8481/api/admin/login -H 'Content-Type: application/json' -d '{"username":"a","password":"b"}')" 404
ok "GET /api/contact ditolak" "$(cc -H "CF-Connecting-IP: 198.51.100.1" http://127.0.0.1:8481/api/contact)" 403
ok "DELETE /api/apply ditolak" "$(cc -H "CF-Connecting-IP: 198.51.100.2" -X DELETE http://127.0.0.1:8481/api/apply)" 403
ok "GET /api/apply ditolak" "$(cc -H "CF-Connecting-IP: 198.51.100.3" http://127.0.0.1:8481/api/apply)" 403
ok "jalur dengan awalan lain ditolak (/api/apply/x)" "$(cc -X POST http://127.0.0.1:8481/api/apply/x)" 404
ok "jalur berhuruf besar ditolak (/API/APPLY)" "$(cc -X POST http://127.0.0.1:8481/API/APPLY)" 404
ok "tidak ada daftar atau info versi nginx" "$(c -i http://127.0.0.1:8481/x | grep -ci 'nginx/[0-9]')" 0

echo "--- batas ukuran dan laju"
ok "isi lebih dari 6 MB ditolak gerbang (413)" "$(cc -X POST http://127.0.0.1:8481/api/apply -F position=U -F name=B -F email=b@b.id -F cv=@/t/besar.pdf)" 413
R=""; for i in $(seq 1 14); do R="$R $(cc -X POST http://127.0.0.1:8481/api/contact -H 'CF-Connecting-IP: 203.0.113.9' -H 'Content-Type: application/json' -d '{"name":"Banjir","email":"b@b.id","message":"x"}')"; done
has "banjir dari satu pengunjung kena 429 di gerbang" "$R" '429'
ok "pengunjung lain tidak ikut terblokir" "$(cc -X POST http://127.0.0.1:8481/api/contact -H 'CF-Connecting-IP: 198.51.100.77' -H 'Content-Type: application/json' -d '{"name":"Orang Lain","email":"o@b.id","message":"halo"}')" 200

echo "--- alamat pengunjung asli sampai ke server (pembatas per pengunjung)"
# langsung ke server dari loopback dengan X-Forwarded-For berbeda: tiap alamat punya hitungan sendiri
R=""; for i in 1 2 3 4 5 6; do R="$R $(cc -X POST http://127.0.0.1:8000/api/contact -H 'X-Forwarded-For: 192.0.2.1' -H 'Content-Type: application/json' -d '{"name":"A","email":"a@b.id","message":"x"}')"; done
has "alamat 192.0.2.1 kena batas server pada percobaan ke-6" "$R" '429'
ok "alamat 192.0.2.2 tidak ikut terblokir" "$(cc -X POST http://127.0.0.1:8000/api/contact -H 'X-Forwarded-For: 192.0.2.2' -H 'Content-Type: application/json' -d '{"name":"B","email":"b@b.id","message":"x"}')" 200

docker rm -f $G >/dev/null 2>&1; rm -rf $T
echo; echo "HASIL: $PASS lulus, $FAIL gagal"; [ $FAIL -eq 0 ]
