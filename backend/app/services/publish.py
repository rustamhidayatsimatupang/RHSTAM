"""Terbitkan website: bentuk berkas statis hasil akhir (sesuai isian admin) lalu kirim ke GitHub Pages lewat API GitHub.

Admin tetap hanya di server lokal. Yang dikirim ke GitHub hanya berkas website publik (HTML, CSS, JS, gambar), tidak pernah kode server,
database, .env, atau pesan masuk. Token GitHub disimpan terenkripsi (kunci turunan SESSION_SECRET), tidak pernah dikirim balik ke browser.
Server tidak memerlukan Git: berkas dikirim sebagai satu commit lewat Git Data API (blob, tree, commit, ref).
"""
import base64
import json
import os
import re
import urllib.error
import urllib.request

from ..core.config import FRONTEND_DIR
from . import email_settings as es
from .branding import site_url
from .colors import HEX, color_problem, theme_css
from .content import default_keys, load_overrides
from .pages import render_404, render_index

API = os.getenv("GITHUB_API", "https://api.github.com").rstrip("/")   # hanya diganti saat uji (GitHub palsu); bawaan GitHub asli
ALLOWED_SUFFIX = {".html", ".css", ".js", ".png", ".jpg", ".jpeg", ".webp", ".gif", ".svg", ".ico", ".pdf", ".woff", ".woff2", ".txt", ".xml", ".webmanifest", ".json"}   # daftar putih: hanya jenis berkas situs yang boleh terbit
FORM_FALLBACK = ""   # tanpa server, "/api/contact" tidak ada: formulir memakai tujuan dari admin atau membuka aplikasi email pengunjung
FORM_URL_RE = re.compile(r"^https://[A-Za-z0-9.-]+(:\d{1,5})?/api/contact$")   # alamat umum penerima formulir (lewat terowongan), harus HTTPS dan berakhir /api/contact
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]{1,100}/[A-Za-z0-9_.-]{1,100}$")
BRANCH_RE = re.compile(r"^[A-Za-z0-9._/-]{1,100}$")


def _headers(token: str) -> dict:
    return {"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "website-admin-publish", "Content-Type": "application/json"}


class PublishError(Exception):
    """Galat yang pesannya boleh ditampilkan ke admin (tanpa token)."""


def _call(method: str, path: str, token: str, body: dict | None = None):
    req = urllib.request.Request(API + path, method=method, headers=_headers(token), data=json.dumps(body).encode() if body is not None else None)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        detail = ""
        try:
            detail = json.loads(e.read()).get("message", "")
        except Exception:
            pass
        if e.code == 401:
            raise PublishError("Token GitHub ditolak (salah atau kedaluwarsa). Buat token baru dan simpan lagi.")
        if e.code == 403:
            raise PublishError("GitHub menolak akses (token tidak punya izin 'Contents: Read and write' pada repositori ini, atau batas permintaan tercapai).")
        if e.code == 404:
            raise PublishError("Repositori atau branch tidak ditemukan, atau token tidak punya akses ke repositori itu. Periksa nama repositori.")
        if e.code == 409 or e.code == 422:
            raise PublishError("GitHub menolak permintaan: " + (detail or f"kode {e.code}") + ".")
        raise PublishError(f"GitHub menjawab galat {e.code}.")
    except (urllib.error.URLError, TimeoutError, OSError):
        raise PublishError("Tidak bisa tersambung ke GitHub. Periksa koneksi internet server.")


def pages_url(repo: str) -> str:
    """Alamat GitHub Pages untuk repositori (pemilik/nama): https://pemilik.github.io/nama/, atau tanpa nama bila repositori bernama pemilik.github.io."""
    owner, _, name = repo.partition("/")
    return f"https://{owner.lower()}.github.io/" + ("" if name.lower() == f"{owner.lower()}.github.io" else name + "/")


def _custom_domain(site: str) -> str:
    """Domain sendiri dari isian Alamat website ('' bila bukan domain sungguhan: kosong, alamat IP, atau github.io)."""
    m = re.match(r"^https?://([A-Za-z0-9.-]+)/?$", site.strip())
    if m and not m.group(1).endswith(".github.io") and "." in m.group(1) and not re.match(r"^\d+\.\d+\.\d+\.\d+$", m.group(1)):
        return m.group(1)
    return ""


def build_site(base_url: str = "") -> dict:
    """Berkas website statis hasil akhir: {path: bytes}. Sama dengan yang dilihat pengunjung dari server.

    base_url (alamat GitHub Pages, mis. https://pemilik.github.io/RHSTAM/) menyelaraskan alamat di dalam berkas dengan tempat terbitnya:
    alamat kanonis, sitemap, robots, dan gambar pratinjau menunjuk ke sana, jalur absolut di 404.html dan start_url manifest diberi awalan
    sub-alamatnya, dan berkas CNAME TIDAK dibuat (domain sendiri yang belum diarahkan akan merusak alamat github.io). Tanpa base_url,
    perilaku lama dipakai (untuk pemakai domain sendiri atau uji)."""
    v = {**default_keys(), **load_overrides()}
    files: dict[str, bytes] = {}
    root = FRONTEND_DIR.resolve()
    for f in sorted(root.rglob("*")):
        if not f.is_file():
            continue
        rel = f.relative_to(root).as_posix()
        if any(part.startswith(".") for part in rel.split("/")) or f.suffix.lower() not in ALLOWED_SUFFIX:
            continue
        files[rel] = f.read_bytes()
    files["index.html"] = render_index().encode("utf-8")
    files["404.html"] = render_404().encode("utf-8")
    # variabel.js: aslinya + perubahan dari admin. Tanpa server, formulir tidak boleh menunjuk ke /api/contact.
    over = dict(load_overrides())
    if str(over.get("formEndpoint", v.get("formEndpoint", ""))).strip().startswith("/"):
        # "/api/contact" hanya ada di server lokal. Bila admin mengisi alamat umum penerima formulir (terowongan), pakai itu supaya pesan tetap masuk ke menu Pesan masuk.
        over["formEndpoint"] = es.load_rows().get("form_public_url", "") or FORM_FALLBACK
    if str(over.get("applyEndpoint", v.get("applyEndpoint", ""))).strip().startswith("/"):
        over["applyEndpoint"] = ""   # kosong = website menurunkannya dari formEndpoint (…/api/contact → …/api/apply)
    js = files["js/variabel.js"].decode("utf-8")
    if over:
        js += "\n\n/* --- perubahan dari halaman admin --- */\nObject.assign(window.VARIABEL, " + json.dumps(over, ensure_ascii=False) + ");\n"
    files["js/variabel.js"] = js.encode("utf-8")
    css = files["css/style.css"].decode("utf-8")
    p, a = over.get("colorPrimary"), over.get("colorAccent")
    if p or a:
        d = default_keys()
        p, a = p or d.get("colorPrimary"), a or d.get("colorAccent")
        if HEX.match(p) and HEX.match(a) and not color_problem(p, a):
            css += theme_css(p, a)
    files["css/style.css"] = css.encode("utf-8")
    # robots/sitemap/manifest dari rute server yang sama, tanpa menyalin logikanya
    from ..routers import site as _site
    for name, fn in (("robots.txt", _site.robots_txt), ("sitemap.xml", _site.sitemap_xml), ("site.webmanifest", _site.webmanifest)):
        files[name] = fn().body
    files[".nojekyll"] = b""   # GitHub Pages jangan memproses berkas sebagai Jekyll
    if base_url:
        site = site_url(v)   # alamat website menurut isian admin (bawaan: domain contoh yang belum tentu milik pengguna)
        base = base_url if base_url.endswith("/") else base_url + "/"
        prefix = "/" + base.split("/", 3)[3].rstrip("/") if base.count("/") > 3 and base.split("/", 3)[3].strip("/") else ""
        for name in ("index.html", "robots.txt", "sitemap.xml", "site.webmanifest", "js/variabel.js", "404.html"):
            if site != "/" and name in files:
                files[name] = files[name].decode("utf-8").replace(site, base).encode("utf-8")
        if prefix:
            # 404.html dilayani dari alamat mana pun, jadi jalur absolutnya harus memuat sub-alamat repositori
            page = files["404.html"].decode("utf-8")
            page = re.sub(r'(href|src)="/(?!/)', lambda m: f'{m.group(1)}="{prefix}/', page)
            files["404.html"] = page.encode("utf-8")
            files["site.webmanifest"] = files["site.webmanifest"].decode("utf-8").replace('"start_url": "/"', f'"start_url": "{prefix}/"').encode("utf-8")
    else:
        cname = _custom_domain(str(v.get("website", "")))
        if cname:
            files["CNAME"] = cname.encode()   # domain sendiri (bila diisi di Identitas); kosong/alamat IP tidak dipakai
    return files


def token_plain() -> str:
    """Token GitHub tersimpan (terdekripsi), atau ''."""
    rows = es.load_rows()
    raw = rows.get("github_token")
    if not raw:
        return ""
    return es._decrypt(raw) or ""


def settings_view() -> dict:
    rows = es.load_rows()
    token_state = "none"
    if rows.get("github_token"):
        token_state = "db" if es._decrypt(rows["github_token"]) else "unreadable"
    return {"repo": rows.get("github_repo", ""), "branch": rows.get("github_branch", "gh-pages"), "token_state": token_state,
            "form_url": rows.get("form_public_url", ""), "last_at": rows.get("publish_last_at", ""), "last_commit": rows.get("publish_last_commit", ""), "last_count": rows.get("publish_last_count", "")}


def publish(repo: str, branch: str, token: str, message: str) -> dict:
    """Kirim semua berkas sebagai SATU commit baru ke `branch` (dibuat bila belum ada). Mengembalikan ringkasan."""
    files = build_site(pages_url(repo))
    repo_path = f"/repos/{repo}"
    info = _call("GET", repo_path, token)
    if not info.get("permissions", {}).get("push", False):
        raise PublishError("Token tidak punya izin menulis ke repositori ini. Buat token dengan izin 'Contents: Read and write'.")
    tree = []
    for path, data in files.items():
        blob = _call("POST", f"{repo_path}/git/blobs", token, {"content": base64.b64encode(data).decode(), "encoding": "base64"})
        tree.append({"path": path, "mode": "100644", "type": "blob", "sha": blob["sha"]})
    new_tree = _call("POST", f"{repo_path}/git/trees", token, {"tree": tree})   # tanpa base_tree: berkas yang dihapus dari situs ikut hilang
    parent = None
    try:
        ref = _call("GET", f"{repo_path}/git/ref/heads/{branch}", token)
        parent = ref["object"]["sha"]
    except PublishError as e:
        if "tidak ditemukan" not in str(e):
            raise
    commit = _call("POST", f"{repo_path}/git/commits", token, {"message": message, "tree": new_tree["sha"], "parents": [parent] if parent else []})
    if parent:
        _call("PATCH", f"{repo_path}/git/refs/heads/{branch}", token, {"sha": commit["sha"], "force": False})
    else:
        _call("POST", f"{repo_path}/git/refs", token, {"ref": f"refs/heads/{branch}", "sha": commit["sha"]})
    url = pages_url(repo)
    return {"commit": commit["sha"][:7], "files": len(files), "url": url, "created_branch": parent is None}
