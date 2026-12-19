# database/ — skema PostgreSQL

`schema.sql` adalah satu-satunya sumber struktur tabel. Aman dijalankan berulang (`IF NOT EXISTS`).

```
psql -U website_user -d website -f database/schema.sql
```

| Tabel | Fungsi |
|---|---|
| `contact_messages` | Pesan dari formulir kontak website (dibaca di menu Pesan masuk) |
| `job_applications` | Lamaran dari tombol Lamar: data pelamar dan CV (PDF/Word, kolom `cv_data`) yang dibaca dan diunduh admin di menu Lamaran masuk |
| `site_settings` | Isi website yang diubah admin (kunci → nilai) |
| `admin_users` | Akun admin. Kata sandi hanya disimpan sebagai hash |
| `admin_audit` | Catatan siapa masuk, mengubah, atau menghapus apa |
| `password_resets` | Tautan reset kata sandi (sekali pakai, hanya hash token) |
| `admin_security` | Pengaturan keamanan, misalnya batas permintaan reset |
| `email_verifications` | Tautan verifikasi alamat email admin |
| `pending_signups` | Pendaftaran akun pertama yang menunggu tautan di email dibuka |
| `email_settings` | Server SMTP (sandi terenkripsi), templat email, dan pengaturan penerbitan GitHub. Dibuat otomatis oleh server bila belum ada |

Data ini tidak pernah ikut diterbitkan ke hosting publik.
