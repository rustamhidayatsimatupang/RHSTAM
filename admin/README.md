# admin/ — halaman admin (panel pengelola isi website)

Antarmuka yang dipakai staf untuk mengubah isi website tanpa menyentuh kode. Dilayani server di alamat `/admin`, dan **tidak ikut diterbitkan** ke hosting publik.

Ditulis dengan JavaScript biasa (modul ES), tanpa framework dan tanpa langkah build. Semua data dibaca dan disimpan lewat API di [`../backend`](../backend).

| Berkas / folder | Fungsi |
|---|---|
| `index.html` | Kerangka halaman: kartu masuk, daftar, lupa sandi, dan aplikasi admin. Menampilkan penjelasan bila dibuka dari berkas (`file://`) |
| `css/admin.css` | Tampilan seluruh halaman admin |
| `js/main.js` | Titik masuk: memasang semua bagian lalu memeriksa apakah sudah masuk |
| `js/state.js` | Keadaan bersama (nilai tersimpan, nilai yang sedang diedit, penanda "belum disimpan") |
| `js/render.js` | Menu samping, pindah menu (dengan dialog simpan/jangan simpan/batal), dan tombol Simpan |
| `js/dialog.js` | Kotak dialog dengan beberapa pilihan |
| `js/kolom.js`, `js/daftar.js` | Satu kolom isian, dan daftar item (tambah, hapus, ubah urutan) |
| `js/pesan.js` | Menu Pesan masuk |
| `js/lamaran.js` | Menu Lamaran masuk: daftar pelamar, unduh CV, tandai dibaca, hapus |
| `js/terbit.js` | Menu Terbitkan website ke GitHub Pages |
| `js/masuk/` | Masuk, daftar akun pertama, lupa kata sandi, ikon mata di kolom sandi |
| `js/akun/` | Menu Akun: ganti sandi, kelola admin, server email, templat email, batas reset |
| `js/skema/` | Isi tiap menu pengisian (satu berkas per menu: identitas, kontak, layanan, dan seterusnya) |

Menambah menu isian baru: buat berkas di `js/skema/`, lalu daftarkan di `js/skema/index.js`.

Halaman ini hanya berfungsi lewat server (`http://ALAMAT_SERVER:8000/admin`), bukan dengan klik dua kali berkasnya.
