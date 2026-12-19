/* Menu Lamaran masuk: lamaran dari tombol "Lamar" di website, lengkap dengan CV (PDF/Word) yang bisa diunduh.
   CV diunduh lewat tautan biasa (cookie masuk ikut terkirim), tidak pernah dibuka di dalam halaman admin. */
import { $, api, el } from './bantu.js';
import { render } from './render.js';

const ukuran = (n) => (n >= 1048576 ? (n / 1048576).toFixed(1) + ' MB' : Math.max(1, Math.round(n / 1024)) + ' KB');

export async function renderApplications(root) {
  root.append(el('p', { class: 'muted', text: 'Memuat…' }));
  const { applications } = await api('/api/admin/applications'); root.innerHTML = '';
  updateBadgeApplications(applications.filter((a) => !a.is_read).length);
  if (!applications.length) { root.append(el('div', { class: 'empty-state', text: 'Belum ada lamaran masuk.' })); return; }
  applications.forEach((a) => {
    const card = el('div', { class: 'msg' + (a.is_read ? '' : ' unread') },
      el('div', { class: 'msg-top' }, el('span', { class: 'msg-name', text: a.name + ' — ' + a.position }), el('span', { class: 'msg-meta', text: a.created_at })),
      el('div', { class: 'msg-meta', text: [a.email, a.phone].filter(Boolean).join(' · ') }),
      a.message && el('div', { class: 'msg-text', text: a.message }),
      el('div', { class: 'msg-meta', text: 'CV: ' + a.cv_name + ' (' + ukuran(a.cv_size) + ')' }),
      el('div', { class: 'item-actions' },
        el('a', { class: 'btn small primary', href: '/api/admin/applications/' + a.id + '/cv', text: 'Unduh CV', onclick: () => { if (!a.is_read) setTimeout(() => api('/api/admin/applications/' + a.id + '/read', { method: 'POST' }).then(render), 600); } }),
        el('a', { class: 'btn small', href: 'mailto:' + a.email + '?subject=' + encodeURIComponent('Lamaran Anda: ' + a.position), text: 'Balas lewat email' }),
        !a.is_read && el('button', { class: 'btn small', text: 'Tandai sudah dibaca', onclick: async () => { await api('/api/admin/applications/' + a.id + '/read', { method: 'POST' }); render(); } }),
        el('button', { class: 'btn small danger', text: 'Hapus', onclick: async () => { if (confirm('Hapus lamaran ini beserta CV-nya selamanya?')) { await api('/api/admin/applications/' + a.id, { method: 'DELETE' }); render(); } } })));
    root.append(card);
  });
}
export function updateBadgeApplications(n) { const b = $('#badge-applications'); if (b) { b.textContent = n; b.hidden = !n; } }
