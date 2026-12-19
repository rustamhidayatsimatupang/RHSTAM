/* Uji website publik di browser nyata: tombol Lamar membuka formulir lamaran, CV (PDF) dipilih dan dikirim ke server,
   lalu hasilnya muncul di admin. Disisipkan ke halaman "/" oleh tests/browser/proxy.py (hanya server UJI).
   Hasil ditulis ke <pre id="hasil">. Lihat tests/README.md. */
(function () {
  const out = []; let pass = 0, fail = 0;
  const t = (n, c, x) => { if (c) { pass++; out.push('LULUS  ' + n); } else { fail++; out.push('GAGAL  ' + n + (x ? ' :: ' + x : '')); } };
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const $ = (s) => document.querySelector(s);
  const $$ = (s) => [...document.querySelectorAll(s)];
  async function until(f, ms = 6000) { const t0 = Date.now(); while (Date.now() - t0 < ms) { try { if (f()) return true; } catch (e) { /* tunggu */ } await sleep(50); } return false; }
  const errs = []; window.addEventListener('error', (e) => errs.push(e.message)); window.addEventListener('unhandledrejection', (e) => errs.push(String(e.reason)));
  const P = window.__UJI || {};
  const pilih = (input, nama, isi, jenis) => { const dt = new DataTransfer(); dt.items.add(new File([isi], nama, { type: jenis })); input.files = dt.files; };
  const pdf = '%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF\n';

  (async () => {
    try {
      await until(() => $$('.career-apply').length > 0);
      const tombol = $$('.career-apply');
      t('tombol Lamar berupa tombol (bukan tautan email) di setiap lowongan', tombol.length >= 1 && tombol.every((b) => b.tagName === 'BUTTON'), 'jumlah=' + tombol.length);
      t('tombol Lamar tidak lagi mengarah ke mailto:', $$('#careers-grid a[href^="mailto:"]').length === 0);
      const posisi = tombol[0].dataset.apply;
      tombol[0].click();
      await until(() => $('#apply-dialog').open);
      t('klik Lamar: jendela lamaran terbuka', $('#apply-dialog').open === true);
      t('judul memuat nama posisi', $('#apply-title').textContent.includes(posisi), $('#apply-title').textContent);
      t('ada kolom nama, email, telepon, pengantar, dan unggah CV', !!$('#a-name') && !!$('#a-email') && !!$('#a-phone') && !!$('#a-message') && $('#a-cv').type === 'file');
      t('pilihan berkas dibatasi PDF dan Word', /\.pdf/.test($('#a-cv').accept) && /\.docx/.test($('#a-cv').accept) && /\.doc/.test($('#a-cv').accept));
      t('label tidak berisi tanda kurung kurawal mentah', !/\{[a-z]+\}/i.test($('#apply-dialog').innerText));

      // kirim kosong
      $('#apply-form').requestSubmit();
      await until(() => $('#a-name-err').textContent.length > 0);
      t('kosong: pesan galat di nama, email, dan CV', $('#a-name-err').textContent.length > 0 && $('#a-email-err').textContent.length > 0 && $('#a-cv-err').textContent.length > 0);
      t('kosong: kolom ditandai tidak valid', $('#a-name').getAttribute('aria-invalid') === 'true' && $('#a-cv').getAttribute('aria-invalid') === 'true');

      // berkas salah jenis
      $('#a-name').value = 'Budi Browser'; $('#a-email').value = 'budi.browser@contoh.id'; $('#a-phone').value = '0812000111'; $('#a-message').value = 'Saya melamar lewat browser.';
      pilih($('#a-cv'), 'foto.png', 'bukan cv', 'image/png'); $('#apply-form').requestSubmit();
      await until(() => /PDF|Word/.test($('#a-cv-err').textContent));
      t('berkas .png ditolak di browser dengan pesan PDF/Word', /PDF|Word/.test($('#a-cv-err').textContent), $('#a-cv-err').textContent);
      t('berkas ditolak: tidak ada permintaan terkirim (status masih kosong)', $('#apply-status').textContent === '');

      // berkas terlalu besar
      pilih($('#a-cv'), 'besar.pdf', '%PDF-' + 'x'.repeat(5 * 1024 * 1024 + 10), 'application/pdf'); $('#apply-form').requestSubmit();
      await until(() => /5 MB/.test($('#a-cv-err').textContent));
      t('CV lebih dari 5 MB ditolak di browser', /5 MB/.test($('#a-cv-err').textContent), $('#a-cv-err').textContent);

      // kirim sungguhan
      pilih($('#a-cv'), 'CV Budi Browser.pdf', pdf, 'application/pdf');
      $('#apply-form').requestSubmit();
      t('tombol terkunci saat mengirim', $('#apply-form button[type=submit]').disabled === true);
      await until(() => $('#apply-status').classList.contains('is-ok') || $('#apply-status').classList.contains('is-err'));
      t('lamaran terkirim: pesan berhasil hijau', $('#apply-status').classList.contains('is-ok') && /Terima kasih/.test($('#apply-status').textContent), $('#apply-status').textContent);
      t('sesudah terkirim: formulir dikosongkan', $('#a-name').value === '' && $('#a-cv').value === '');
      t('tombol kirim aktif kembali', $('#apply-form button[type=submit]').disabled === false);
      $('#apply-close').click(); await sleep(150);
      t('tutup: jendela tertutup dan halaman bisa digulir lagi', !$('#apply-dialog').open && !document.body.classList.contains('no-scroll'));
      t('fokus kembali ke tombol Lamar', document.activeElement === tombol[0] || document.activeElement === $$('.career-apply')[0]);

      // buka lagi: formulir bersih, galat lama hilang
      $$('.career-apply')[0].click(); await until(() => $('#apply-dialog').open);
      t('buka lagi: isian dan pesan lama bersih', $('#a-name').value === '' && $('#apply-status').textContent === '' && $('#a-cv-err').textContent === '');
      // bahasa Inggris
      $('#apply-close').click(); await sleep(100);
      const en = $$('.lang-switch button, [data-lang]').find((b) => /^EN$/i.test(b.textContent.trim()) || b.dataset.lang === 'en'); if (en) en.click(); await sleep(400);
      $$('.career-apply')[0].click(); await until(() => $('#apply-dialog').open);
      t('bahasa Inggris: judul dan tombol berganti', /Apply for/.test($('#apply-title').textContent) && /Submit application/.test($('#apply-form button[type=submit]').textContent), $('#apply-title').textContent);
      $('#apply-close').click(); await sleep(100);

      // jebakan bot
      const hp = $('#apply-form input[name=website]'); t('kolom jebakan bot tidak terlihat pengunjung', hp.closest('.hp') !== null && hp.tabIndex === -1);

      // formulir kontak lewat server (bukan mailto)
      $('#f-name').value = 'Kontak Browser'; $('#f-email').value = 'kontak.browser@contoh.id'; $('#f-message').value = 'Pesan kontak lewat browser sungguhan.';
      $('#contact-form').requestSubmit();
      await until(() => $('#form-status').classList.contains('is-ok') || $('#form-status').classList.contains('is-err'));
      t('formulir kontak terkirim ke server (bukan membuka aplikasi email)', $('#form-status').classList.contains('is-ok'), $('#form-status').className + ' ' + $('#form-status').textContent);

      t('tidak ada galat JavaScript di halaman', errs.length === 0, errs.join(' | '));
    } catch (e) { fail++; out.push('GAGAL  uji berhenti karena galat: ' + e.message); }
    out.push('HASIL: ' + pass + ' lulus, ' + fail + ' gagal');
    const pre = document.createElement('pre'); pre.id = 'hasil'; pre.textContent = out.join('\n'); document.body.prepend(pre);
  })();
})();
