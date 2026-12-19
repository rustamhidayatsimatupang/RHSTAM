"""Formulir lamaran kerja dari website publik: data pelamar + CV (PDF atau Word). Hasilnya dibaca di menu "Lamaran masuk" di admin."""

import psycopg2
from fastapi import APIRouter, File, Form, Request, UploadFile
from fastapi.responses import JSONResponse
from pydantic import EmailStr, TypeAdapter, ValidationError

from ..core.database import db
from ..core.security import ip_of, limited
from ..services.applications import MAX_CV, cv_ext, cv_problem, ensure_table

router = APIRouter()
_email = TypeAdapter(EmailStr)


def _bad(message: str, status: int = 400):
    return JSONResponse({"success": False, "message": message}, status_code=status)


@router.post("/api/apply")
async def apply(
    request: Request,
    position: str = Form("", max_length=200),
    name: str = Form("", max_length=120),
    email: str = Form("", max_length=200),
    phone: str = Form("", max_length=40),
    message: str = Form("", max_length=3000),
    website: str = Form("", max_length=200),   # kolom jebakan bot: manusia tidak mengisinya
    cv: UploadFile = File(...),
):
    # ip_of() membaca alamat pengunjung asli yang diteruskan penyaring (backend/gerbang). Penyaring juga membatasi lajunya.
    if limited("apply", ip_of(request), 20, window=600):
        return _bad("Terlalu banyak lamaran dari alamat ini. Coba lagi nanti.", 429)
    if website.strip():
        return {"success": True}   # bot: pura-pura berhasil, tidak disimpan
    position, name, email = position.strip(), name.strip(), email.strip()
    if not name:
        return _bad("Nama wajib diisi.")
    try:
        email = str(_email.validate_python(email))
    except ValidationError:
        return _bad("Alamat email tidak valid.")
    data = await cv.read(MAX_CV + 1)
    problem = cv_problem(cv.filename or "", data)
    if problem:
        return _bad(problem)
    lang = (request.headers.get("accept-language", "id")[:2] or "id").lower()
    # Nama berkas dari pengunjung tidak dipercaya: hanya dipakai sebagai keterangan, dipotong, tanpa folder.
    shown = (cv.filename or "cv").replace("\\", "/").split("/")[-1][:200]
    try:
        with db() as conn, conn.cursor() as cur:
            ensure_table(cur)
            cur.execute(
                "INSERT INTO job_applications (position, name, email, phone, message, cv_name, cv_ext, cv_data, lang) "
                "VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)",
                (position or "-", name, email, phone.strip() or None, message.strip() or None, shown, cv_ext(cv.filename or ""), psycopg2.Binary(data), lang),
            )
    except psycopg2.Error:
        return _bad("Gagal menyimpan lamaran.", 500)
    return {"success": True}
