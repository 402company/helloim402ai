# CodeAgent

AI coding agent pribadi untuk Android — gaya OpenCode, tapi dengan **base URL & API key milikmu sendiri**.

## Fitur

- **Onboarding** — preset provider (OpenAI, DeepSeek, Groq, OpenRouter, NVIDIA, Ollama, Anthropic), isi Base URL + API Key, ambil daftar model dari server, pilih model.
- **Kontrol penuh AI** — system prompt bebas, toggle **Tanpa Batasan** (mematikan semua instruksi default aplikasi), temperature, max tokens, max langkah, auto-approve.
- **Plan Mode** — AI menyusun rencana dulu (checklist), kamu approve / edit / minta buat ulang / tolak sebelum eksekusi.
- **Chat agent dengan tools** — `list_files`, `read_file`, `write_file`, `edit_file`, `delete_file`, `create_folder`, `search_files` (cari teks), `find_files` (cari nama file).
- **Aman** — sebelum file ditulis/dihapus: kartu persetujuan + preview diff merah/hijau. File lama otomatis di-backup dan bisa dipulihkan (undo).
- **Streaming** — jawaban muncul real-time, markdown + code block dengan tombol salin, jumlah token per respons.
- **Lampiran** — kirim foto (galeri/kamera) dan lampirkan file (ikut ke prompt + disalin ke workspace).
- **Regenerate & edit pesan** — ulang jawaban atau edit pesan terakhir lalu kirim ulang.
- **Workspace** — file manager: buka, edit, buat, rename, hapus, import dari HP.
- **Riwayat sesi** — semua chat tersimpan lokal, bisa dilanjut / rename / hapus.
- **Template perintah cepat** — bisa kamu tambah sendiri di Pengaturan.
- **Log error** — lihat pesan error asli dari server untuk debug koneksi.
- Dark mode, bahasa Indonesia.

## Build APK

APK dibangun otomatis oleh **GitHub Actions**:

1. Push code ke branch `main`
2. Buka tab **Actions** di repo ini
3. Tunggu workflow **Build APK** selesai
4. Download artifact **CodeAgent-apk** (file `app-release.apk`)
5. Install di HP (izinkan install dari sumber tidak dikenal)

## Build lokal (opsional)

Butuh [Flutter SDK](https://docs.flutter.dev/get-started/install) terpasang:

```bash
flutter pub get
flutter test
flutter create . --org com.codeagent --project-name codeagent --platforms android
flutter build apk --release
```

APK ada di `build/app/outputs/flutter-apk/app-release.apk`.

## Struktur

```
lib/
  main.dart                # entry point
  theme.dart               # tema dark/light
  models/models.dart       # settings, sesi, pesan, tool, plan
  services/
    ai_service.dart        # adapter OpenAI-compatible + Anthropic (SSE streaming)
    protocol.dart          # format pesan & skema tool
    workspace_service.dart # operasi file + backup/restore + pencarian
    session_store.dart     # simpan/muat sesi (JSON lokal)
    settings_store.dart    # simpan/muat pengaturan
    diff.dart              # diff baris untuk preview persetujuan
  controllers/
    chat_controller.dart   # loop agent: streaming -> tool -> approval -> ulang
    chat_coordinator.dart  # penghubung layar riwayat <-> chat
  screens/                 # onboarding, chat, workspace, riwayat, pengaturan
  widgets/                 # bubble chat, code block, diff, kartu approval/rencana
```

## Catatan

- Semua data (API key, chat, file) disimpan **lokal di HP**.
- Aplikasi ini tidak menambahkan filter apa pun ke AI — yang menentukan perilaku AI adalah API key, provider, dan system prompt yang kamu masukkan.
