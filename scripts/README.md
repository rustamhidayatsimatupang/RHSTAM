# scripts/ — alat bantu Windows untuk pengembang

Skrip untuk dijalankan di Windows (PowerShell atau klik dua kali). Tidak dipakai server dan tidak ikut diterbitkan.

| Skrip | Fungsi |
|---|---|
| `jalankan.bat` | Membuka website di server lokal (`http://localhost:8080`) dengan satu klik |
| `serve.ps1` | Server lokal sederhana tanpa Node.js atau Python. Hanya menyajikan folder `frontend/` dan hanya menerima koneksi dari komputer ini |
| `terapkan-variabel.ps1` | Menyelaraskan berkas statis (judul, sitemap, manifest, 404, warna) dengan `frontend/js/variabel.js`. Memeriksa bentuk kode warna dan data penting, tanpa membatasi pilihan warna |
| `buat-paket.ps1` | Membuat ZIP website siap diunggah ke hosting. Menolak membuat paket bila berkas belum sinkron dengan `variabel.js` |

Contoh:

```
powershell -ExecutionPolicy Bypass -File scripts\serve.ps1 -Port 8080 -Open
powershell -ExecutionPolicy Bypass -File scripts\terapkan-variabel.ps1 -Cek
```

Halaman admin tidak bisa dilihat lewat skrip ini, karena butuh server di [`../backend`](../backend).
