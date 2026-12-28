# Claude Desktop MCP Setup

Skrip PowerShell (Windows) untuk memasang tiga MCP lokal di Claude Desktop: **Filesystem**, **Desktop Commander**, dan **Git**.

## Free vs Pro

Skrip ini **tidak mengubah akun Free menjadi Pro**. Skrip hanya menambah alat lokal; model, batas pemakaian, dan fitur paket tetap sama.

- MCP lokal dipakai lewat chat di aplikasi Claude Desktop.
- Claude Cowork hanya tersedia di paket berbayar, jadi pengaturan folder Cowork tidak berpengaruh di akun Free.

## Cara pakai

```powershell
powershell -ExecutionPolicy Bypass -File .\setup-claude.ps1
```

Perintah ini menjalankan skrip tanpa mengubah kebijakan eksekusi PowerShell secara permanen. Setelah selesai, tutup Claude Desktop sepenuhnya, lalu buka lagi.

## Perhatian

- Bagian `mcpServers` di konfigurasi **diganti seluruhnya**. Server MCP lain yang sudah ada akan hilang dari konfigurasi; salinannya ada di file backup.
- Desktop Commander dapat menjalankan perintah di komputer Anda, dan Git MCP tidak dibatasi ke folder tertentu. Periksa setiap izin sebelum menyetujui.
- Skrip memerlukan `winget`.
