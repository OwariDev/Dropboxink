# Dropboxink privacy / Privacidad

Dropboxink runs on your XTEINK X4 Pro. It has no server of its own and does not collect analytics.

- Dropbox: you authorize the X4InkBox Dropbox app with OAuth PKCE. The refresh token stays on your reader. The app reads and writes only files/folders you browse, download, upload, copy, move, delete or sync. Full Dropbox access is requested because the explorer can browse your whole Dropbox; delete/move/copy always ask first and sync never deletes.
- CloudConvert (optional): only if you add your own API key and confirm a conversion. The key stays on your reader. Dropboxink sends CloudConvert a temporary Dropbox link for the selected PDF/CBZ so it can download and convert that file to EPUB.
- No Dropbox app secret or CloudConvert key is included in the package. Do not share your code file or key file.

Dropboxink corre en tu XTEINK X4 Pro, sin servidor propio ni analítica. Autorizas tu Dropbox con OAuth PKCE y el token queda en el lector. CloudConvert es opcional, con tu clave propia guardada en el lector, y solo recibe un enlace temporal del PDF/CBZ que confirmes convertir.
