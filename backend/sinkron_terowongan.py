"""Menyelaraskan alamat terowongan Cloudflare dengan website publik di GitHub Pages.

Terowongan gratis tanpa akun (trycloudflare.com) mendapat alamat acak yang BERUBAH setiap terowongan dimulai ulang. Alamat itu tertulis di
website publik (tujuan formulir kontak dan lamaran), jadi setelah berubah, formulir di GitHub Pages gagal sampai website diterbitkan ulang.
Skrip ini mengerjakannya otomatis: ia membaca alamat dari alamat yang diberikan, dan bila berbeda dari yang tersimpan di admin
(Terbitkan website -> Alamat penerima formulir), ia menyimpannya lalu menerbitkan ulang memakai fungsi yang sama dengan tombol di admin
dan token GitHub yang sudah tersimpan terenkripsi. Tidak ada akses baru dan tidak ada port baru.

Pemakaian (di server, lihat docs/instalasi.html bagian 8.5):
    python sinkron_terowongan.py https://alamat-baru.trycloudflare.com      # alamat diberikan (contoh: dari log terowongan)
    python sinkron_terowongan.py --cek https://alamat-baru.trycloudflare.com   # hanya melaporkan, tanpa mengubah apa pun
Kode keluar: 0 = selesai atau tidak ada yang perlu diubah, 1 = gagal.
"""
import re
import sys

from app.services import email_settings as es
from app.services import publish as pub

ALAMAT = re.compile(r"^https://[a-z0-9-]+\.trycloudflare\.com$")


def main(argv: list[str]) -> int:
    cek = "--cek" in argv
    args = [a for a in argv if not a.startswith("--")]
    if len(args) != 1 or not ALAMAT.match(args[0].rstrip("/")):
        print("Beri satu alamat terowongan berbentuk https://xxxx.trycloudflare.com", file=sys.stderr)
        return 1
    baru = args[0].rstrip("/") + "/api/contact"
    if not pub.FORM_URL_RE.match(baru):
        print("Alamat tidak lolos pemeriksaan.", file=sys.stderr)
        return 1
    s = pub.settings_view()
    if s["form_url"] == baru:
        print("Sudah sama, tidak ada yang diubah:", baru)
        return 0
    print("Alamat lama:", s["form_url"] or "(kosong)")
    print("Alamat baru:", baru)
    if cek:
        print("(--cek) tidak ada yang diubah.")
        return 0
    if not s["repo"] or s["token_state"] != "db":
        print("Repositori atau token GitHub belum diisi di admin (menu Terbitkan website). Alamat disimpan, tetapi belum diterbitkan.", file=sys.stderr)
        es.save_rows({"form_public_url": baru})
        return 1
    es.save_rows({"form_public_url": baru})
    try:
        r = pub.publish(s["repo"], s["branch"], pub.token_plain(), "Terbitkan website: alamat jalur formulir diperbarui")
    except pub.PublishError as e:
        print("Alamat disimpan, tetapi penerbitan gagal:", e, file=sys.stderr)
        return 1
    print(f"Diterbitkan: {r['files']} berkas, commit {r['commit']}, {r['url']}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
