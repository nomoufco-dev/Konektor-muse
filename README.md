# Ruang Konektor Akun (APK Android — Flutter)

Aplikasi HP untuk menghubungkan **banyak akun Muse** ke satu **Muse Gateway**
(lynbyte/muse-gateway) dan mengelolanya dalam satu ruangan/pool.

## Fitur

- **Login & Hubungkan Akun** — aplikasi membuka muse.ai di dalam aplikasi,
  kamu login seperti biasa, lalu aplikasi mengambil cookie sesinya dan
  menghubungkannya ke gateway. Tidak perlu menyalin cookie manual.
- **Tempel Cookie** — cara manual cadangan (wajib memuat `hatch_sess`).
- **Daftar akun pool** — status tiap akun (siap / cooldown / nonaktif),
  jumlah request, tombol aktif/nonaktifkan per akun.
- **Strategi pool** — round-robin (bergantian), fallback (cadangan),
  fusion (gabungan).
- **Alamat gateway bisa diatur** — bawaan `https://gateway.kirashermes.my.id`,
  bisa diganti alamat lain (mis. gateway di PC satu Wi-Fi: `http://192.168.1.10:1412`).

Cookie hanya dikirim dari HP ke alamat gateway yang kamu atur sendiri.

## Build APK (GitHub Actions)

Repo ini sengaja hanya berisi file teks. Folder `android/` (termasuk file
biner seperti gradle wrapper dan ikon) dibuat otomatis oleh workflow
**Build APK** di GitHub Actions setiap ada push ke `main`:

1. Buka tab **Actions** → pilih run **Build APK** yang hijau.
2. Unduh artifact `ruang-konektor-apk` → berisi `app-release.apk`.
3. Install APK di HP Android (izinkan "install dari sumber tidak dikenal"
   bila diminta). APK ditandatangani kunci debug bawaan Flutter — cukup
   untuk pemakaian pribadi.

## Pengembangan lokal (opsional)

```bash
flutter create --project-name muse_konektor --org id.my.kirashermes --platforms android /tmp/gen
cp -r /tmp/gen/android ./android
python3 tool/patch_manifest.py
flutter pub get
flutter build apk --release
```
