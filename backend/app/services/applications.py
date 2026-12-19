"""Lamaran kerja: tabel, aturan CV, dan pemeriksaan isi berkas.

CV bersifat pribadi, jadi disimpan di DATABASE (kolom BYTEA), bukan di folder gambar yang terbuka untuk umum.
Hanya admin yang sudah masuk yang bisa mengunduhnya (lihat routers/admin_applications.py).
"""

MAX_CV = 5 * 1024 * 1024   # 5 MB

# ekstensi -> (jenis berkas untuk unduhan, pemeriksaan tanda pengenal di dalam berkas)
CV_TYPES = {
    ".pdf": "application/pdf",
    ".doc": "application/msword",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
}

_TABLE = """CREATE TABLE IF NOT EXISTS job_applications (
  id         SERIAL PRIMARY KEY,
  position   VARCHAR(200) NOT NULL,
  name       VARCHAR(120) NOT NULL,
  email      VARCHAR(200) NOT NULL,
  phone      VARCHAR(40),
  message    TEXT,
  cv_name    VARCHAR(200) NOT NULL,
  cv_ext     VARCHAR(8) NOT NULL,
  cv_data    BYTEA NOT NULL,
  lang       CHAR(2),
  is_read    BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMP DEFAULT now()
)"""


def ensure_table(cur) -> None:
    """Tabel dibuat otomatis bila belum ada (pemasangan lama tidak perlu menjalankan schema.sql ulang)."""
    cur.execute(_TABLE)


def cv_problem(filename: str, data: bytes) -> str | None:
    """Pesan galat bila CV tidak boleh diterima, atau None. Isi berkas harus cocok dengan jenisnya, bukan hanya namanya."""
    name = (filename or "").lower()
    ext = name[name.rfind("."):] if "." in name else ""
    if ext not in CV_TYPES:
        return "CV harus berkas PDF atau Word (.pdf, .doc, .docx)."
    if not data:
        return "Berkas CV kosong."
    if len(data) > MAX_CV:
        return "Ukuran CV maksimal 5 MB."
    ok = (
        data.startswith(b"%PDF-") if ext == ".pdf"
        else data.startswith(b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1") if ext == ".doc"
        else data.startswith(b"PK\x03\x04") and b"word/" in data   # .docx = zip yang memuat folder word/
    )
    if not ok:
        return "Isi berkas tidak sesuai dengan jenisnya. Pilih berkas CV yang benar."
    return None


def cv_ext(filename: str) -> str:
    name = (filename or "").lower()
    return name[name.rfind("."):] if "." in name else ""
