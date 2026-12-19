/* Menu Terbitkan website: simpan repositori GitHub dan token, lalu tombol yang mengirim hasil akhir website ke GitHub Pages.
   Token hanya bisa ditulis di sini; server tidak pernah mengirimnya kembali ke browser (hanya statusnya). */
import { api, el, toast } from './bantu.js';
import { S } from './state.js';

export async function renderPublish(root) {
  root.innerHTML = '';
  const f = { repo: el('input', { placeholder: 'pemilik/nama-repositori', autocomplete: 'off', maxlength: '201' }),
    branch: el('input', { placeholder: 'gh-pages', autocomplete: 'off', maxlength: '100', value: 'gh-pages' }),
    token: el('input', { type: 'password', autocomplete: 'new-password', maxlength: '300' }),
    form: el('input', { placeholder: 'https://alamat-anda/api/contact', autocomplete: 'off', maxlength: '300' }) };
  const tokenHint = el('small', { text: '' }), msg = el('div', { class: 'err' }), hasil = el('div', { class: 'okmsg' }), terakhir = el('p', { class: 'hint' });
  let hapusToken = false;
  const catat = (s) => {
    f.repo.value = s.repo || ''; f.branch.value = s.branch || 'gh-pages'; f.token.value = ''; f.form.value = s.form_url || ''; hapusToken = false;
    tokenHint.textContent = { db: 'Token tersimpan (terenkripsi). Kosongkan kolom ini bila tidak ingin menggantinya.', none: 'Belum ada token.', unreadable: 'Token tersimpan tidak bisa dibaca lagi (kunci server berubah). Isi token baru.' }[s.token_state];
    terakhir.textContent = s.last_at ? 'Terakhir diterbitkan: ' + s.last_at + ' (commit ' + s.last_commit + ', ' + s.last_count + ' berkas).' : 'Belum pernah diterbitkan.';
  };
  const muat = () => api('/api/admin/publish').then(catat).catch((e) => { msg.textContent = e.message; });
  await muat();
  const kolom = (label, input, bantu) => el('div', { class: 'field' }, el('label', { text: label }), input, bantu && (typeof bantu === 'string' ? el('small', { text: bantu }) : bantu));
  const simpan = el('button', { class: 'btn primary', type: 'button', text: 'Simpan pengaturan', onclick: async () => {
    msg.className = 'err'; msg.textContent = ''; hasil.textContent = '';
    try { const r = await api('/api/admin/publish/settings', { method: 'POST', body: JSON.stringify({ repo: f.repo.value.trim(), branch: f.branch.value.trim(), token: f.token.value || null, clear_token: hapusToken, form_url: f.form.value.trim() }) }); catat(r); toast('Pengaturan disimpan.', 'good'); }
    catch (e) { msg.textContent = e.message; } } });
  const hapus = el('button', { class: 'btn small', type: 'button', text: 'Hapus token tersimpan', onclick: () => { hapusToken = true; f.token.value = ''; tokenHint.textContent = 'Token tersimpan akan dihapus saat Anda menekan Simpan pengaturan.'; } });
  const terbit = el('button', { class: 'btn primary', type: 'button', text: 'Terbitkan website sekarang', onclick: async () => {
    msg.className = 'err'; msg.textContent = ''; hasil.textContent = '';
    if (S.dirtyKeys.size) { msg.textContent = 'Ada perubahan isi yang belum disimpan. Simpan dulu di menu tempat Anda mengubahnya, supaya ikut terbit.'; return; }
    terbit.disabled = true; terbit.textContent = 'Menerbitkan…';
    try { const r = await api('/api/admin/publish', { method: 'POST' }); catat(r); hasil.textContent = r.message + ' Alamat: ' + r.url; toast('Website diterbitkan.', 'good'); }
    catch (e) { msg.textContent = e.message; }
    finally { terbit.disabled = false; terbit.textContent = 'Terbitkan website sekarang'; } } });
  root.append(
    el('div', { class: 'card' }, el('h3', { text: 'Terbitkan ke GitHub Pages' }),
      el('p', { class: 'hint', text: 'Website publik dihosting di GitHub Pages (gratis). Halaman admin ini tetap hanya di server Anda dan tidak ikut diterbitkan. Tombol di bawah mengirim isi website yang sekarang (sesuai yang Anda simpan di admin) ke GitHub sebagai satu pembaruan. Pesan dari formulir kontak, akun, dan pengaturan email tidak pernah ikut terkirim.' }),
      terakhir, terbit, hasil, msg),
    el('div', { class: 'card' }, el('h3', { text: 'Pengaturan GitHub' }),
      el('p', { class: 'hint', text: 'Dipakai sekali; sesudah tersimpan cukup tekan Terbitkan.' }),
      el('div', { class: 'grid' }, kolom('Repositori GitHub', f.repo, 'Bentuknya pemilik/nama. Contoh: rustamhidayatsimatupang/RHSTAM'), kolom('Branch tujuan', f.branch, 'Bawaan gh-pages. Dibuat otomatis bila belum ada. Pilih branch ini di GitHub: Settings, Pages.'),
        kolom('Token GitHub', f.token, tokenHint),
        kolom('Alamat penerima formulir (opsional)', f.form, 'Agar pesan dari website publik tetap masuk ke menu Pesan masuk. Isi alamat terowongan ke server ini, berbentuk https://.../api/contact. Kosong = formulir membuka aplikasi email pengunjung (atau layanan di Tujuan formulir).')),
      el('div', { class: 'row', style: 'margin-top:12px;flex-wrap:wrap' }, simpan, hapus)),
    el('div', { class: 'card' }, el('h3', { text: 'Cara membuat token (sekali saja)' }),
      el('ol', { class: 'hint' },
        el('li', { text: 'Buka github.com, lalu Settings, Developer settings, Personal access tokens, Fine-grained tokens, Generate new token.' }),
        el('li', { text: 'Pilih Only select repositories dan pilih repositori website ini. Beri masa berlaku yang wajar (misalnya 90 hari).' }),
        el('li', { text: 'Pada Repository permissions, atur Contents ke Read and write. Izin lain tidak perlu.' }),
        el('li', { text: 'Salin token, tempel di kolom Token GitHub di atas, lalu Simpan pengaturan. Token tidak akan ditampilkan lagi.' }),
        el('li', { text: 'Di GitHub, repositori, Settings, Pages: Source = Deploy from a branch, branch gh-pages, folder /(root).' }))),
    el('div', { class: 'card' }, el('h3', { text: 'Perlu diketahui' }),
      el('p', { class: 'hint', text: 'Repositori publik berarti isi website yang diterbitkan bisa dibaca siapa saja, dan itu memang tujuannya. Formulir kontak butuh server, jadi di GitHub Pages ia hanya berfungsi bila "Tujuan formulir" diisi layanan seperti Web3Forms atau Formspree (menu Kontak dan alamat); bila dikosongkan, formulir membuka aplikasi email pengunjung.' })));
}
