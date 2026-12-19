# frontend/ — website publik

Website profil perusahaan satu halaman, dua bahasa (Indonesia dan Inggris). HTML, CSS, dan JavaScript biasa, **tanpa framework dan tanpa langkah build**. Inilah satu-satunya folder yang disajikan ke pengunjung dan yang diterbitkan ke GitHub Pages.

| Berkas / folder | Fungsi |
|---|---|
| `index.html` | Halaman utama: kerangka semua bagian, jendela rincian berita/proyek, jendela lamaran kerja (unggah CV), dan kumpulan ikon (sprite SVG) |
| `404.html` | Halaman "tidak ditemukan" |
| `css/style.css` | Seluruh tampilan, termasuk versi cetak dan layar kecil |
| `js/variabel.js` | **Data perusahaan dan teks isi bawaan** (nama, kontak, warna, layanan, dan lainnya). Inilah yang diubah admin |
| `js/content.js` | Menyusun daftar (lowongan, FAQ, proyek) dari `variabel.js` |
| `js/main.js` | Menampilkan semua isi ke halaman, ganti bahasa, formulir, dan peta |
| `assets/` | Logo, ikon aplikasi, gambar pratinjau tautan, dan `img/` (gambar unggahan dari admin) |
| `robots.txt`, `sitemap.xml`, `site.webmanifest` | Berkas untuk mesin pencari dan ikon aplikasi. Dibuat ulang dari isian admin saat dilayani atau diterbitkan |

Ubah isi lewat halaman admin ([`../admin`](../admin)), atau tanpa server dengan mengedit `js/variabel.js` lalu menjalankan `..\scripts\terapkan-variabel.ps1`. Melihat sekilas: klik dua kali `index.html`, atau `..\scripts\jalankan.bat` untuk server lokal.
