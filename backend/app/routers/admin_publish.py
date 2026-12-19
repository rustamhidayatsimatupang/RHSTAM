"""Terbitkan website ke GitHub Pages dari halaman admin: simpan pengaturan (repositori, branch, token) dan tombol Terbitkan.

Token GitHub hanya bisa DITULIS lewat sini (disimpan terenkripsi). Tidak ada jawaban API yang memuatnya, hanya statusnya.
"""
from datetime import datetime, timezone

from fastapi import APIRouter, Request
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

from ..core.security import audit, current_admin, limited
from ..services import email_settings as es
from ..services import publish as pub

router = APIRouter()


def _bad(message: str, status: int = 400):
    return JSONResponse({"success": False, "message": message}, status_code=status)


@router.get("/api/admin/publish")
def publish_get(request: Request):
    current_admin(request)
    return pub.settings_view()


class PublishSettings(BaseModel):
    repo: str = Field("", max_length=201)
    branch: str = Field("gh-pages", max_length=100)
    token: str | None = Field(None, max_length=300)
    clear_token: bool = False
    form_url: str | None = Field(None, max_length=300)


@router.post("/api/admin/publish/settings")
def publish_settings(body: PublishSettings, request: Request):
    me = current_admin(request)
    repo, branch = body.repo.strip(), (body.branch.strip() or "gh-pages")
    if repo and not pub.REPO_RE.match(repo):
        return _bad("Nama repositori harus berbentuk pemilik/nama, misalnya rustamhidayatsimatupang/RHSTAM.")
    if not pub.BRANCH_RE.match(branch) or ".." in branch or branch.startswith("/") or branch.endswith("/"):
        return _bad("Nama branch tidak sah. Contoh: gh-pages")
    if body.token is not None and any(c in body.token for c in "\r\n\x00 "):
        return _bad("Token tidak boleh berisi spasi atau baris baru.")
    form_url = (body.form_url or "").strip()
    if body.form_url is not None and form_url and not pub.FORM_URL_RE.match(form_url):
        return _bad("Alamat penerima formulir harus berbentuk https://alamat-anda/api/contact (HTTPS, berakhir /api/contact).")
    values = {"github_repo": repo, "github_branch": branch}
    if body.form_url is not None:
        values["form_public_url"] = form_url   # kosong = dihapus
    if body.clear_token:
        values["github_token"] = ""
    elif body.token:
        values["github_token"] = es.encrypt(body.token)
    es.save_rows(values)
    audit(me, "ubah-pengaturan-terbit", "token diganti" if body.token else "")   # token tidak pernah dicatat
    return {"success": True, "message": "Pengaturan penerbitan disimpan.", **pub.settings_view()}


@router.post("/api/admin/publish")
def publish_now(request: Request):
    me = current_admin(request)
    if limited("publish", me, 6, window=900):
        return _bad("Terlalu sering menerbitkan. Coba lagi dalam beberapa menit.", 429)
    s = pub.settings_view()
    if not s["repo"]:
        return _bad("Isi nama repositori GitHub dulu, lalu simpan.", 409)
    if s["token_state"] == "unreadable":
        return _bad("Token tersimpan tidak bisa dibaca lagi (kunci server berubah). Isi token baru.", 409)
    token = pub.token_plain()
    if not token:
        return _bad("Isi token GitHub dulu, lalu simpan.", 409)
    try:
        r = pub.publish(s["repo"], s["branch"], token, "Terbitkan website dari halaman admin")
    except pub.PublishError as e:
        audit(me, "terbit-gagal", str(e)[:150])
        return _bad(str(e), 502)
    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    es.save_rows({"publish_last_at": now, "publish_last_commit": r["commit"], "publish_last_count": str(r["files"])})
    audit(me, "terbit", f"{r['commit']} {r['files']} berkas")
    return {"success": True, "message": f"Website diterbitkan ({r['files']} berkas, commit {r['commit']}). GitHub Pages butuh sekitar 1 menit untuk memperbarui.", **r, **pub.settings_view()}
