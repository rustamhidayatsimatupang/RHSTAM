"""Lamaran masuk untuk admin: daftar, unduh CV, tandai dibaca, hapus. Semua rute wajib login."""

import re

import psycopg2.extras
from fastapi import APIRouter, Request
from fastapi.responses import JSONResponse, Response

from ..core.database import db
from ..core.security import audit, current_admin
from ..services.applications import CV_TYPES, ensure_table

router = APIRouter()


@router.get("/api/admin/applications")
def applications_list(request: Request):
    current_admin(request)
    with db() as conn, conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
        ensure_table(cur)
        cur.execute("SELECT id, position, name, email, phone, message, cv_name, cv_ext, octet_length(cv_data) AS cv_size, lang, is_read, created_at "
                    "FROM job_applications ORDER BY id DESC LIMIT 300")
        rows = cur.fetchall()
    for r in rows:
        r["created_at"] = r["created_at"].isoformat(sep=" ", timespec="minutes") if r["created_at"] else ""
    return {"applications": rows}


@router.get("/api/admin/applications/{aid}/cv")
def application_cv(aid: int, request: Request):
    me = current_admin(request)
    with db() as conn, conn.cursor() as cur:
        ensure_table(cur)
        cur.execute("SELECT name, cv_ext, cv_data FROM job_applications WHERE id=%s", (aid,))
        row = cur.fetchone()
    if not row:
        return JSONResponse({"success": False, "message": "Lamaran tidak ditemukan."}, status_code=404)
    name, ext, data = row
    slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")[:40] or "pelamar"
    audit(me, "unduh-cv", str(aid))
    # attachment + nosniff: berkas diunduh, tidak pernah dibuka/dijalankan di dalam halaman admin
    return Response(bytes(data), media_type=CV_TYPES.get(ext, "application/octet-stream"),
                    headers={"Content-Disposition": f'attachment; filename="cv-{aid}-{slug}{ext}"', "X-Content-Type-Options": "nosniff"})


@router.post("/api/admin/applications/{aid}/read")
def application_read(aid: int, request: Request):
    current_admin(request)
    with db() as conn, conn.cursor() as cur:
        ensure_table(cur)
        cur.execute("UPDATE job_applications SET is_read=TRUE WHERE id=%s", (aid,))
    return {"success": True}


@router.delete("/api/admin/applications/{aid}")
def application_delete(aid: int, request: Request):
    me = current_admin(request)
    with db() as conn, conn.cursor() as cur:
        ensure_table(cur)
        cur.execute("DELETE FROM job_applications WHERE id=%s", (aid,))
    audit(me, "hapus-lamaran", str(aid))
    return {"success": True}
