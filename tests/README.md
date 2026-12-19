# Pengujian

Semua uji berjalan terhadap **server uji terpisah** (database, Mailpit, dan API sendiri), tidak pernah terhadap server produksi. Uji membuat akun dan data, jadi jangan pernah diarahkan ke server yang dipakai pelanggan.

```
tests/
├── api/
│   ├── site-and-admin.sh      Website publik, berkas admin, keamanan folder (kode dan .env tidak bisa diunduh), semua rute API wajib login, formulir kontak, header keamanan
│   ├── lamaran.sh             Lamaran kerja: kirim CV (PDF/Word), aturan berkas (CV palsu, .exe, terlalu besar), tersimpan utuh di database, menu admin: daftar, unduh, baca, hapus
│   ├── sinkron-terowongan.sh  Pembaruan otomatis alamat terowongan: alamat berubah disimpan lalu diterbitkan ulang, alamat sama tidak menerbitkan, masukan tidak sah ditolak, token hilang atau salah dilaporkan
│   ├── gerbang.sh             Gerbang formulir publik (nginx): hanya POST /api/contact dan /api/apply lolos, /admin dan /api/admin/* tidak pernah sampai ke server, batas ukuran dan laju, CORS
│   ├── publish.sh             Terbitkan ke GitHub Pages: isi yang diterbitkan, token terenkripsi, galat GitHub, pembatas (memakai github-palsu.py)
│   ├── email-settings.sh      Pengaturan email di admin: validasi, sandi terenkripsi (tidak bocor), templat dipakai di email nyata, kembalikan ke bawaan
│   └── reset-password.sh      Lupa kata sandi: pesan jelas, tautan tidak mati saat tombol ditekan ulang, SMTP rusak, masa berlaku 30 menit, pembatas
└── browser/
    ├── lamaran-ui.js          Website publik di Chrome: tombol Lamar, formulir lamaran dengan unggah CV, penolakan berkas salah, formulir kontak lewat server
    ├── admin-ui.js            Panel admin di Chrome: masuk, mata sandi, lupa sandi, 15 menu, Lamaran masuk (unduh CV), simpan isian, pindah menu dengan dialog simpan/buang/batal, warna bebas, kartu Akun (Email server dan Templat email), keluar
    ├── proxy.py               Penyisip skrip uji ke halaman /admin atau halaman lain lewat UJI_PAGES (hanya untuk server uji)
    └── run.sh                 Menyiapkan akun uji dan proxy (siapkan | bersih)
```

## Menyiapkan server uji

Perlu Docker. Tiga kontainer dalam satu jaringan:

```
docker network create ujinet
docker run -d --name uji-pg --network ujinet -e POSTGRES_PASSWORD=ujisandi -e POSTGRES_DB=website postgres:13
docker run -d --name uji-mp --network ujinet -p 127.0.0.1:8026:8025 axllent/mailpit
docker exec -i uji-pg psql -U postgres -d website < database/schema.sql
docker build -f backend/Dockerfile -t uji-api .
docker run -d --name uji-api --network ujinet -p 127.0.0.1:8330:8000 -v "$PWD/frontend:/srv/frontend:ro" \
  -e DATABASE_URL=postgresql://postgres:ujisandi@uji-pg:5432/website -e SESSION_SECRET=rahasia-uji-panjang-sekali-0123456789 \
  -e PUBLIC_URL=http://127.0.0.1:8330 -e SMTP_HOST=uji-mp -e SMTP_PORT=1025 -e SMTP_SECURITY=none \
  -e SMTP_FROM="RHTAM <no-reply@contoh.test>" uji-api
```

## Menjalankan

```
bash tests/api/site-and-admin.sh      # harus berakhir "HASIL: N lulus, 0 gagal"
bash tests/api/reset-password.sh      # harus berakhir "HASIL: N lulus, 0 gagal"
bash tests/api/email-settings.sh      # butuh Mailpit uji; variabel MPHOST = nama Mailpit di jaringan uji
bash tests/browser/run.sh siapkan     # lalu buka Chrome ke alamat proxy (port 8340); hasil ada di <pre id="hasil">
bash tests/browser/run.sh bersih
```

Hapus ketiga kontainer dan jaringan uji setelah selesai (`docker rm -f uji-api uji-mp uji-pg proxy; docker network rm ujinet`). Sebelum menggabungkan perubahan, jalankan juga pemeriksaan kode:

```
python -m pyflakes backend            # galat nama dan impor Python
npx eslint admin/js                   # galat nama dan impor JavaScript (aturan no-undef)
```

## Kebiasaan

- Setiap perbaikan galat sebaiknya ditambah satu uji yang gagal sebelum perbaikan dan lulus sesudahnya.
- Uji yang memeriksa perilaku (bukan sekadar "halaman terbuka"): periksa isi jawaban, kode status, dan keadaan di database.

## Uji penerbitan (GitHub palsu)

`tests/api/publish.sh` menguji menu Terbitkan website tanpa menyentuh GitHub asli. `tests/api/github-palsu.py` meniru bagian API Git Data yang dipakai (repo, blobs, trees, commits, refs) dan menyimpan hasilnya untuk diperiksa. Jalankan server uji dengan `-e GITHUB_API=http://<nama-wadah-github-palsu>:8450`, lalu:

```
B=... G=... M=... DB=... API=... bash tests/api/publish.sh
```

## Uji lamaran dan gerbang formulir

```
B=http://127.0.0.1:8330 M=http://127.0.0.1:8026 API=uji-api DB=uji-pg bash tests/api/lamaran.sh
API=uji-api DB=uji-pg REPO=$PWD bash tests/api/gerbang.sh      # menjalankan nginx gerbang sementara di jaringan wadah API uji
```

- `lamaran.sh` memakai berkas contoh (PDF, .doc, .docx asli dan berkas palsu) dan memeriksa langsung isi tabel `job_applications`. Uji pembatas memakai beberapa lamaran sekaligus, jadi **mulai ulang wadah API uji** sebelum menjalankan uji lain.
- `gerbang.sh` butuh server uji dengan `-e ALLOWED_ORIGINS=https://uji.github.io` untuk pemeriksaan CORS.
- Uji browser website publik: jalankan proxy dengan `-e UJI_PAGES=/` dan `lamaran-ui.js` sebagai `/uji.js`, lalu buka `/` di Chrome.
- Jangan jalankan terhadap server produksi: uji membuat lamaran dan pesan palsu.
