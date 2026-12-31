# Dropboxink

**v0.5.9** · InkApp (`.xtapp`) en Lua para la **Xteink X4 Pro** (firmware stock XTOS Licorice). Tu caja de libros en el lector: explorador Dropbox/local, sincronización de un toque, copiar/mover/borrar, descarga de `.xtapp` para actualizar y conversión opcional PDF/CBZ → EPUB con tu propia clave gratuita de CloudConvert. Bilingüe ES/EN, todo dibujado con código salvo el icono generado por código.

Bilingual Dropbox client for the **Xteink X4 Pro** (stock XTOS Licorice): cloud/local explorer, one-tap sync, copy/move/delete, `.xtapp` update downloads, and optional PDF/CBZ → EPUB conversion with your own free CloudConvert key. Everything is drawn in code except the code-generated icon.

![Login QR](publish/screenshots/02-login-es.png) ![Explorador](publish/screenshots/36-encabezado-botones-es.png) ![PDF/CBZ sombreados](publish/screenshots/56-pdf-cbz-sombreados-es.png) ![Sincronizar](publish/screenshots/57-sync-pregunta-pendientes-es.png)

## Características / Features

- **Explorador nube/local** con ruta tocable, Inicio, historial Atrás/Adelante, recargar, filtros, orden y menús desplegables. / Cloud/local explorer with tappable path, Home, Back/Forward history, reload, filters, sorting and dropdown menus.
- **Descarga directa** de EPUB, TXT, XTC, XTCH y `.xtapp`; archivos grandes por rangos, con progreso y reintentos. PDF/CBZ y demás no directos van sombreados con trama gris. / Direct EPUB, TXT, XTC, XTCH and `.xtapp` downloads; large files in ranges with progress and retries. PDF/CBZ and other non-direct files are shaded with a gray pattern.
- **Sincronización de un toque** de la carpeta `Dropboxink`: pones archivos desde el móvil, entras a la app, tocas **Sincronizar** y baja/sube sin pasos extra. Nunca borra; los conflictos se reportan intactos. / One-tap sync of the `Dropboxink` folder: add files from your phone, open the app, tap **Sync**. It never deletes; conflicts are reported untouched.
- Si la sync trae PDF/CBZ, **pregunta antes** si convertirlos. Si no aceptas, falta la clave o se acaban los créditos, quedan pendientes persistentes y la siguiente sync reanuda sin bajar el original ni repetir lo ya hecho. / Sync asks before converting PDF/CBZ; declined, missing-key or out-of-credit items stay pending and resume on a later sync.
- **Copiar, mover y borrar** en nube y local, siempre con confirmación; selector libre de carpeta destino y de sincronización, con crear carpeta. / Copy, move and delete in cloud and local storage, always with confirmation; free destination/sync folder picker with folder creation.
- Actualizar instalando encima conserva sesión, clave y ajustes. Tema Auto/Claro/Oscuro/Sistema y bilingüe ES/EN. / Installing over a previous version keeps session, key and settings. Auto/Light/Dark/System theme, ES/EN.

## Instalación / Install

1. Descarga `dropboxink.xtapp` desde Releases (o usa `dist/dropboxink.xtapp`). / Download `dropboxink.xtapp` from Releases (or use `dist/dropboxink.xtapp`).
2. Conecta el lector por USB y copia el paquete a la raíz de la microSD. / Connect the reader over USB and copy the package to the microSD root.
3. Expulsa, abre **Archivos / All Files** con el filtro **Todo / All**, toca `dropboxink.xtapp` e instala. / Eject, open **Files / All Files** with the **All** filter, tap the package and install.
4. Ábrela desde **≡ → Ink App**. Las actualizaciones se instalan encima; no desinstales primero. / Open it from **≡ → Ink App**. Updates install over the app; do not uninstall first.

## Primera conexión a Dropbox / First Dropbox sign-in

La versión publicada usa la app de Dropbox **X4InkBox** con OAuth PKCE: su App key es pública y **no hay app secret en el paquete**. Cada persona autoriza su propio Dropbox.

1. Abre Dropboxink y escanea el QR grande con el móvil.
2. Autoriza en Dropbox. Como no hay navegador en el lector, Dropbox muestra un código largo para copiar.
3. Conecta la X4 Pro por USB y abre `AppFiles/dropboxink/codigo-dropbox.txt` (la app crea la carpeta y la plantilla al abrirse).
4. Pega el código en una línea nueva debajo de las instrucciones, guarda, vuelve a la app y toca **Leer código de archivo**.
5. La app canjea el código, borra el código del archivo dejando la plantilla limpia y guarda solo el token de renovación en el lector.

The published build uses the **X4InkBox** Dropbox app with OAuth PKCE: its App key is public and **no app secret is packaged**. Everyone authorizes their own Dropbox: scan the QR, approve, paste the long code Dropbox shows into `AppFiles/dropboxink/codigo-dropbox.txt` over USB, then tap **Read code file**. The code is removed from the file after exchange; only the refresh token stays on the reader.

> Nota: X4InkBox puede estar en estado Development en Dropbox. Si Dropbox no te deja conectar una cuenta distinta, el dueño debe pulsar **Enable additional users** (ver abajo) o puedes crear tu propia app de Dropbox y compilar tu versión.

## Crear tu propia app de Dropbox (opcional) / Create your own Dropbox app (optional)

Solo hace falta si quieres tu propia app, si X4InkBox no acepta tu cuenta, o si vas a publicar tu fork. / Only needed for your own app, if X4InkBox will not accept your account, or if you publish a fork.

1. Entra a la [Dropbox Developer Console](https://www.dropbox.com/developers/apps) con tu cuenta y pulsa **Create app**.
2. Elige **Scoped access**.
3. Elige **Full Dropbox** (Dropboxink explora todo tu Dropbox, no solo una carpeta de app).
4. Pon un nombre único que no use la marca Dropbox como si fuera oficial, por ejemplo `MiLectorInkBox`, y crea la app.
5. Abre la pestaña **Permissions** y marca exactamente:
   - `account_info.read`
   - `files.metadata.read`
   - `files.metadata.write`
   - `files.content.read`
   - `files.content.write`
6. Pulsa **Submit** para aplicar los permisos. Sin Submit, Dropbox rechazará la autorización o las operaciones de escritura.
7. En **Settings** copia la **App key**. Nunca copies ni compartas la **App secret**: Dropboxink usa OAuth PKCE y no la necesita.
8. En el código, reemplaza el valor de `APP_KEY` al inicio de `app/index.lua` por tu App key y reempaqueta (ver Compilar). No metas la App secret en el código ni en el `.xtapp`.
9. Si otras personas usarán tu app: en **Settings > Development users** pulsa **Enable additional users**. En Development pueden vincularse hasta 500 cuentas; al llegar a 50 usuarios vinculados hay dos semanas para obtener aprobación **Production** o se congela el enlace de nuevos usuarios. Para público ilimitado completa la aprobación de producción de Dropbox (icono en Branding, descripción de uso y privacidad; ver `publish/PRIVACY.md`).

In English: Dropbox Developer Console → **Create app** → **Scoped access** → **Full Dropbox** → unique non-official name → **Permissions**: enable `account_info.read`, `files.metadata.read`, `files.metadata.write`, `files.content.read`, `files.content.write` → **Submit** → copy the **App key** from Settings (never the App secret) → replace `APP_KEY` in `app/index.lua` and repackage. To let other people link, use **Settings > Development users > Enable additional users**; production approval is required for unlimited public use.

## Conversión PDF/CBZ gratis con CloudConvert / Free PDF/CBZ conversion

Opcional. Sin clave, Dropboxink sigue explorando, descargando directos y sincronizando; PDF/CBZ quedan pendientes o se bajan solo si pides el original desde el menú **...**. / Optional. Without a key, direct downloads and sync still work; PDF/CBZ stay pending unless you explicitly download the original from the **...** menu.

1. Crea una cuenta gratis en [cloudconvert.com](https://cloudconvert.com), sin tarjeta. El plan gratis da **10 créditos al día** con renovación diaria; una conversión típica usa 1 crédito.
2. Entra a **Dashboard, Authorization, API Keys, Create**.
3. Crea la clave marcando solo los scopes **`task.read`** y **`task.write`**.
4. En el lector, abre el menú **...** de un PDF o CBZ y toca **Convertir con CloudConvert**. La app crea `AppFiles/dropboxink/clave-cloudconvert.txt`.
5. La clave es gigante, así que va por archivo: conecta por USB y deja **solo la clave completa en una línea**, o deja las instrucciones que empiezan con `#` y pega la clave completa en una línea nueva debajo. No la cortes; no hacen falta comillas ni `Bearer`.
6. Guarda, vuelve a la app y toca **Leer archivo**. La clave queda guardada solo en el lector y se borra del archivo dejando la plantilla limpia. Nunca va en el paquete ni se sube a Dropbox.
7. Confirma **Convertir a EPUB**. Dropboxink envía a CloudConvert un enlace temporal de Dropbox del archivo elegido (no tu sesión) y el EPUB baja por rangos a tu carpeta destino. Si la descarga falla, **Reintentar** reanuda el mismo trabajo sin reconvertir ni gastar otro crédito.

In English: create a free CloudConvert account (no card, 10 credits/day), then **Dashboard, Authorization, API Keys, Create** with only `task.read` + `task.write`. In Dropboxink use **... > Convert with CloudConvert**, put the full key in `AppFiles/dropboxink/clave-cloudconvert.txt` over USB (key alone on one line, or below the `#` template lines), tap **Read file**, and confirm. The key stays on the reader and is removed from the file; CloudConvert receives only a temporary Dropbox link for the selected file.

## Privacidad / Privacy

Dropboxink no tiene servidor propio ni analítica. Tu token de Dropbox y tu clave de CloudConvert quedan en el lector. CloudConvert solo recibe un enlace temporal del PDF/CBZ que confirmes convertir. Detalle en [`publish/PRIVACY.md`](publish/PRIVACY.md).

No own server, no analytics. Your Dropbox token and CloudConvert key stay on the reader. CloudConvert only receives a temporary link for a file you confirm converting. See [`publish/PRIVACY.md`](publish/PRIVACY.md).

## Capturas / Screenshots

Capturas simuladas en emulador, como las de los juegos. / Simulated emulator screenshots, like the games.

![Cargando](publish/screenshots/35-cargando-es.png) ![Resumen sync](publish/screenshots/42-sync-resumen-es.png) ![Clave por archivo](publish/screenshots/52-instrucciones-clave-archivo-es.png) ![Cuota y pendientes](publish/screenshots/58-sync-cuota-pendientes-es.png)

## Compilar desde el código / Build from source

La app es `app/manifest.json` + `app/index.lua` (+ `app/icon.png`). Empaqueta con la herramienta comunitaria [xtpack](https://github.com/omer-faruq-xteink/touch-licorice-apps):

```
python3 xtpack.py app -o dist/dropboxink.xtapp
```

Pruebas en el emulador [inkemu](https://ermakov-oleg.github.io/inkemu/docs/), con red simulada y sin cuentas reales: `python3 tools/test_app.py` (requiere inkemu instalado).

## Licencia / License

MIT
