# Instruksi owner — repo build publik (nama samaran)

Dokumen ini hanya untuk owner. Jangan ikut di-upload ke repo publik bila tidak mau
mapping-nya ikut terlihat (workflow-nya sendiri memang sudah menyebut repo tujuan);
file-file yang wajib naik ke repo baru hanya `.github/workflows/*.yml` + `README.md`.

## Latar singkat (risiko disadari)

- Akun lama `Groxzzl`: GitHub Actions ke-block billing karena repo source
  `Groxzzl/opencode-r` PRIVAT — kuota compute dolar habis. Owner tidak mau bayar.
- Solusi yang disiapkan: akun BARU + satu repo build PUBLIK bernama samaran, isinya
  hanya workflow. Workflow men-checkout source privat saat run memakai PAT read-only,
  lalu hasil build hanya masuk ke **draft release** (tidak terlihat publik) di
  `Groxzzl/opencode-r-releases`.
- Kutipan singkat dasarnya (terverifikasi sesi sebelumnya dari docs): standard
  GitHub-hosted runners di repo publik gratis ($0) per docs billing GitHub Actions.
  Larger runners tetap berbayar — jangan ganti jenis runner di workflow.
- Desain mitigasi yang dipertahankan: (1) source code TIDAK dicopy ke repo publik;
  (2) hasil build HANYA ke draft release staging; (3) TANPA `actions/upload-artifact`
  sama sekali (artifact run publik bisa didownload siapa saja); (4) tidak ada
  secret/env sensitif yang di-echo/print di workflow (secret framework GitHub memang
  termasking, tapi workflow ini tetap tidak meng-echo env apa pun); (5) nama samaran
  hanya obscurity (sulit ditemukan), BUKAN jaminan compliant/privat — lihat risiko
  ToS di bagian aturan main.

## Asumsi pola draft (uji pada trial pertama)

Workflow memakai pola: `gh release create <tag> --draft ...` lebih dulu (draft kosong),
lalu `gh release upload <tag> ... --clobber` ke tag staging yang sama persis, dengan
`latest.yml` / `latest-linux.yml` di-upload paling terakhir. Pola create-draft +
upload ini meniru draft workflow Windows sesi sebelumnya. Asumsinya: token
`RELEASE_PAT` pemilik repo releases bisa melihat draft-nya sendiri sehingga upload ke
draft itu sah. Trial pertama di bawah wajib memverifikasi asumsi ini; bila `gh`
menolak upload ke draft hasil create kosong, laporkan log-nya ke agent untuk
penyesuaian (fallback: buat draft dengan aset pertama langsung pada perintah create,
seperti pola source uncensored).

## Langkah owner berurutan

### a. Bikin akun GitHub baru
1. Keluar dari akun `Groxzzl` di browser (atau pakai browser/profile terpisah).
2. Daftar akun baru dengan email baru. Username bebas — JANGAN pakai nama produk.
3. Selesai. Jangan hubungkan akun baru ini ke repo/akun lama mana pun.

### b. Bikin repo PUBLIC kosong dengan nama samaran
1. Masih login akun baru: New repository.
2. Nama repo publik samaran, contoh generik: `ci-cache-tools`, `build-utils-eu`,
   atau `x7-workflows`. Pilih salah satu (atau nama generik lain), JANGAN pakai
   nama produk apa pun.
3. Visibility: **Public**. Jangan centang/tambahkan file awal apa pun (repo kosong).

### c. PAT-1 `SOURCE_PAT` dari akun LAMA `Groxzzl`
1. Login sebagai `Groxzzl`.
2. Settings → Developer settings → Fine-grained tokens → Generate new token.
3. Resource owner: `Groxzzl`. Repository access: **Only select repositories** →
   hanya `opencode-r`.
4. Repository permissions: **Contents: Read-only**.
5. Expiration: **90 hari**.
6. Generate, lalu salin tokennya SEKALI (hanya tampil sekali). Simpan aman di luar
   repo ini; jangan commit/paste ke file mana pun di repo publik.

### d. PAT-2 `RELEASE_PAT` dari akun lama
1. Masih login `Groxzzl`, buat fine-grained token kedua tidak lama setelah c:
   owner `Groxzzl`, repository access **Only select repositories** → hanya
   `opencode-r-releases`.
2. Repository permissions: **Contents: Read and write**.
3. Expiration: **90 hari**. Salin sekali, simpan aman seperti PAT-1.

### e. Taruh kedua secret di repo baru
1. Login akun BARU, buka repo samaran baru.
2. Settings → Secrets and variables → Actions → New repository secret.
3. Buat secret `SOURCE_PAT` (nilai = PAT dari langkah c).
4. Buat secret `RELEASE_PAT` (nilai = PAT dari langkah d).
5. Jangan taruh secret lain di repo ini.

### f. Push isi `E:\opencode-build-repo\` ke repo baru
Pilih salah satu cara (file lokal sudah disiapkan agent; belum ada yang di-push):

(i) Web UI repo baru:
1. Di halaman repo baru: Add file → Upload files.
2. Upload folder `.github/workflows` (ketiga file build-*.yml) + `README.md`.
   File ini (`INSTRUCTIONS-OWNER.md`) tidak perlu ikut.
3. Commit langsung ke branch utama.

(ii) Terminal:
Staging sudah `git init` + ter-commit lokal (commit
`85ae193ea03cb7577c3ac226495b154690a13e3f`, pesan
`ci: build workflows windows/macos/linux (draft staging)`); tinggal push:
```powershell
cd E:\opencode-build-repo; git remote add origin https://github.com/<AKUNBARU>/<repo-samaran>.git; git push -u origin main
```
Login browser akun baru bila diminta. Catatan: commit lokal itu juga meng-commit
`INSTRUCTIONS-OWNER.md`; bila tidak ingin file itu ikut ter-push, hapus dari index
(`git rm --cached INSTRUCTIONS-OWNER.md`) lalu commit ulang sebelum push.
Sesudah trial, verifikasi draft + checksum memakai `VERIFY-TRIAL.ps1` di folder ini
(dipakai agent/owner, contoh: `.\VERIFY-TRIAL.ps1 -RepoSlug <AKUNBARU>/<repo-samaran>`).

### g. Trial PERTAMA yang aman
1. Tab Actions repo baru → workflow Windows (`build-windows.yml`, tampil sebagai
   `ci-windows`) → Run workflow.
2. Isi lane `core`, version `2.5.8`.
3. Pantau log sampai selesai (log repo publik terlihat siapa pun — workflow sudah
   didesain tidak meng-echo secret/env).
4. Draft staging harus muncul di `Groxzzl/opencode-r-releases`: hanya terlihat
   login owner lama, tag pola `staging-win-core-2.5.8-r<N>`. Draft tidak terlihat
   publik dan tidak menjadi Latest.
5. Setelah run selesai, bilang ke agent: **"cek draft"** (agent bisa memantau run
   publik itu dari luar + membaca draft staging via gh auth akun lama). Jangan
   publish draft itu manual dari web UI.

### h. Aturan main & risiko
- **Draft uncensored TIDAK PERNAH di-publish.** Alurnya: agent download draft ke PC,
  lalu hapus draft-nya. Publish ke feed rilis hanya lewat alur rilis normal terpisah,
  tidak pernah dari workflow build ini.
- Rotasi PAT tiap 90 hari: buat ulang `SOURCE_PAT`/`RELEASE_PAT` (langkah c/d/f
  secret), karena token kedaluwarsa pada expiration yang disetel.
- Jangan taruh secret lain di repo ini, dan jangan ubah workflow menjadi push/publish
  langsung.
- Risiko yang disadari: repo publik terlihat siapa pun yang menemukan linknya
  (isi workflow + log run ikut terlihat). Nama samaran hanya obscurity, bukan
  kerahasiaan dan bukan jaminan patuh ToS. Risiko ToS jujur: memakai runner publik
  gratis untuk build proyek yang terkait repo privat, ditambah klausul excessive
  usage — GitHub dapat membatasi kuota, menonaktifkan Actions, atau menonaktifkan
  akun bila menilai ini abuse. Konsekuensinya diterima owner secara sadar.
- Fallback bila dibatasi/dihentikan: kembali ke billing berbayar (sekitar $10–20
  sesuai pemakaian) atau build lokal di PC.

## Ringkasan mapping lane (untuk berjaga-jaga saat membaca log)

| Platform | Lane | Ref source | Edition (`EDITION`) | Token edition | Persona | Catatan |
|---|---|---|---|---|---|---|
| Windows | core | `fork/censored` | `public` | `standard` | `0` | update URL dari vars repo build (kosong = fallback config) |
| Windows | plus | `fork/mac-uncensored` | `private` | `uncensored` | `1` | termasuk paket zip + integrity check ala source uncensored |
| macOS | core | `fork/mac` | `private` | `standard` | `0` | job x64 `macos-26-intel`, arm64 `macos-15`; publish exp source TIDAK dibawa |
| macOS | plus | `fork/mac-uncensored` | `private` | `uncensored` | `1` | sama, beda ref+edition compiled-in |
| Linux | core | `wallpaper-win` | `public` | `standard` | `0` | update URL = `.../releases/download/linux-original/` |
| Linux | plus | `wallpaper-win` | `private` | `uncensored` | `1` | update URL = `https://127.0.0.1/opencode-r-linux-uncensored/` |

Tag draft staging: Windows `staging-win-<lane>-<version>-r<N>`; macOS terpisah per
arch `staging-mac-x64-<lane>-<version>-r<N>` dan `staging-mac-arm64-<lane>-<version>-r<N>`;
Linux `staging-linux-<lane>-<version>-r<N>`.
