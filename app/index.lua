-- Dropboxink / X4InkBox para InkApp (Xteink X4 Pro, 480x800)
-- v0.5.8. Cuarta app de Romo y Yeudiel. Cliente de Dropbox:
-- explorador nube/local con historial, filtros y orden,
-- descargar libros, subir y sincronizar carpetas elegidas.
-- Identidad propia: caja abierta con
-- nube y flecha de descarga, grises y tramas, todo con codigo.
--
-- Autenticacion: OAuth 2.0 PKCE como cliente publico, sin
-- app secret. Sin redirect_uri Dropbox muestra el codigo de
-- autorizacion en su pagina (flujo oficial para apps sin
-- navegador); la app muestra un QR nativo (ctx.qr) con la URL
-- de autorizacion para escanear con el movil. Al abrir sin
-- sesion la app crea AppFiles/dropboxink/codigo-dropbox.txt con
-- una plantilla; el usuario pega ahi el codigo largo y la app
-- lo lee de ese archivo (ctx.files
-- no puede leer la raiz de la microSD: rutas absolutas o con ..
-- dan invalid_argument); teclearlo queda como respaldo.
-- Solo se guarda el refresh_token, ofuscado, en ctx.storage
-- de la app; el access_token vive en memoria y se renueva.
-- Nunca se escriben tokens en logs.
--
-- Red: ctx.net:request (permiso "net", API 2.18). Descargas
-- con save={to="files"} a AppFiles/dropboxink/ (en API 2.18
-- no hay permiso "folders"; si el firmware expone
-- ctx.files:folder("Downloads") se intenta esa carpeta).
-- Bilingue ES/EN, tema Auto/Claro/Oscuro/Sistema como
-- Buscaminas. Coordenadas enteras, primitivas muy por debajo
-- de 600, texto medido con font:measure.

local W, H = 480, 800
local APP_KEY = "5c264ul4722fapa" -- publica, de Yeudiel
local AUTH_URL = "https://www.dropbox.com/oauth2/authorize"
local TOKEN_URL = "https://api.dropboxapi.com/oauth2/token"
local API = "https://api.dropboxapi.com/2"
local CONTENT = "https://content.dropboxapi.com/2"
-- Licorice stock abre EPUB/TXT de forma fiable; XTC/XTCH y
-- .xtapp tambien se descargan directo. PDF/CBZ NO se bajan
-- directo por defecto (Yeudiel 2026-12-30, tras convertir
-- bien en hardware): se ven sombreados con trama gris como
-- todo lo no descargable directo, se convierten a EPUB con
-- CloudConvert y bajar el original solo es opcion explicita
-- en el menu ... . MOBI/AZW3 y demas quedan incompatibles.
local READABLE_EXT = { epub = true, txt = true }
local DIRECT_EXT = { epub = true, txt = true,
  xtc = true, xtch = true, xtapp = true }
local CONVERT_EXT = { pdf = true, cbz = true }
local PAGE = 8
-- Limite del host al descargar con save={to="files"}: en
-- hardware un manga grande dio limit_exceeded y un PDF
-- ligero bajo. Z-Books (API 2.18) documenta directo hasta
-- 7.5 MB y por partes arriba; Google Drive Sync declara
-- 8 MiB por archivo. Usamos 7.5 MiB como umbral seguro y
-- arriba descargamos por rangos de 256 KiB con append.
local DIRECT_MAX = 7864320 -- 7.5 MiB
local RANGE_CHUNK = 262144 -- 256 KiB, maximo de append
local READ_CHUNK = 65536 -- maximo de ctx.files:read/body
local MAX_FILE = 268435456 -- 256 MiB: arriba no se intenta
local SCOPES = "files.metadata.read files.content.read "
  .. "files.metadata.write files.content.write"

----------------------------------------------------------------------
-- Bilingue ES/EN
----------------------------------------------------------------------
local lang = "es"
local EN = {
  ["Tu caja de libros"] = "Your book box",
  ["Escanea con tu móvil"] = "Scan with your phone",
  ["Autoriza en Dropbox y copia el código"] =
    "Approve in Dropbox and copy the code",
  ["Ya tengo el código"] = "I have the code",
  ["Leer código de archivo"] = "Read code from file",
  ["Teclear código"] = "Type code",
  ["Nuevo QR"] = "New QR",
  ["1. Escanea/autoriza"] = "1. Scan and approve",
  ["2. Conecta por USB"] = "2. Connect by USB",
  ["3. Abre el archivo:"] = "3. Open the file:",
  ["pega código/guarda"] = "paste code, save",
  ["4. Toca Leer código"] = "4. Tap Read code",
  ["El archivo sigue con la plantilla"] =
    "The file still has the template",
  ["Pega tu código de Dropbox en el archivo"] =
    "Paste your Dropbox code into the file",
  ["No encontré el archivo"] = "File not found",
  ["Crea este archivo con el código:"] =
    "Create this file with the code:",
  ["Ya creé el archivo para ti"] =
    "I created the file for you",
  ["Archivo vacío o no válido"] = "Empty or invalid file",
  ["Debe contener solo el código de Dropbox"] =
    "It must contain only the Dropbox code",
  ["Borra el archivo del código"] = "Delete the code file",
  ["No pude borrarlo; bórralo tú de la microSD"] =
    "I could not delete it; delete it from the microSD",
  ["Continuar"] = "Continue",
  ["Salir"] = "Exit", ["Volver"] = "Back",
  ["Cancelar"] = "Cancel", ["Descargar"] = "Download",
  ["Reintentar"] = "Retry", ["Cerrar sesión"] = "Sign out",
  ["Conectando..."] = "Connecting...",
  ["Cargando carpeta..."] = "Loading folder...",
  ["Descargando..."] = "Downloading...",
  ["¡Descargado!"] = "Downloaded!",
  ["Quedó en la microSD"] = "Saved to the microSD",
  ["Ya existe en el lector"] = "Already on the reader",
  ["¿Sobrescribirlo?"] = "Overwrite it?",
  ["Sobrescribir"] = "Overwrite",
  ["Sin libros aquí"] = "No books here",
  ["Esta carpeta no tiene libros descargables"] =
    "This folder has no downloadable books",
  ["Sin conexión"] = "No connection",
  ["Revisa el Wi-Fi del lector"] = "Check the reader Wi-Fi",
  ["Código rechazado"] = "Code rejected",
  ["Revisa el código e inténtalo otra vez"] =
    "Check the code and try again",
  ["Genera uno nuevo con Nuevo QR"] =
    "Generate a new one with New QR",
  ["Read+Submit"] = "Read + Submit",
  ["Sesión vencida"] = "Session expired",
  ["Vuelve a autorizar la app"] = "Approve the app again",
  ["Error de Dropbox"] = "Dropbox error",
  ["Inténtalo de nuevo en un momento"] =
    "Try again in a moment",
  ["Error del lector"] = "Reader error",
  ["La app formó mal la petición"] =
    "The app built a bad request",
  ["Paso: enlace temporal"] = "Step: temporary link",
  ["Paso: descarga"] = "Step: download",
  ["Paso: carpeta destino"] = "Step: destination folder",
  ["Destino"] = "Destination",
  ["No pude crear la carpeta destino"] =
    "I could not create the destination folder",
  ["Carpeta"] = "Folder",
  ["Raíz de Dropbox"] = "Dropbox root",
  ["Tema: Auto"] = "Theme: Auto",
  ["Tema: Claro"] = "Theme: Light",
  ["Tema: Oscuro"] = "Theme: Dark",
  ["Tema: Sistema"] = "Theme: System",
  ["Pega o teclea el código de Dropbox"] =
    "Paste or type the Dropbox code",
  ["El teclado no se pudo abrir"] =
    "The keyboard could not open",
  ["Cerrar sesión borra el acceso guardado"] =
    "Signing out deletes the saved access",
  ["Sí, cerrar"] = "Yes, sign out",
  ["Anterior"] = "Prev", ["Siguiente"] = "Next",
  ["En este lector"] = "On this reader",
  ["Sincronizar"] = "Sync", ["Subir"] = "Upload",
  ["Subiendo..."] = "Uploading...",
  ["¡Subido!"] = "Uploaded!",
  ["No compatible"] = "Not compatible",
  ["La X4 no abre este formato"] = "The X4 cannot open this format",
  ["Archivo muy grande"] = "File too large",
  ["Se descargará por partes; puede tardar"] =
    "It will download in parts; it may take a while",
  ["Descargar por partes"] = "Download in parts",
  ["Supera el límite de la app"] = "Over the app limit",
  ["Descárgalo por USB"] = "Copy it by USB",
  ["por partes"] = "in parts",
  ["Permiso de escritura"] = "Write permission",
  ["Para subir hay que reautorizar una vez"] =
    "Uploading needs one more approval",
  ["Tu sesión y ajustes se conservan"] =
    "Your session and settings are kept",
  ["Reautorizar"] = "Approve again",
  ["¿Subir a Dropbox?"] = "Upload to Dropbox?",
  ["Ya existe en Dropbox"] = "Already in Dropbox",
  ["Sincronizar carpeta"] = "Sync folder",
  ["Sin cambios"] = "No changes",
  ["Nada que sincronizar"] = "Nothing to sync",
  ["Conflictos: no se tocan"] = "Conflicts: left untouched",
  ["Sincronizar ahora"] = "Sync now",
  ["¡Sincronizado!"] = "Synced!",
  ["bajar"] = "download", ["subir"] = "upload",
  ["conflictos"] = "conflicts", ["fallos"] = "failures",
  ["Paso: subida"] = "Step: upload",
  ["El archivo es demasiado grande para el lector"] =
    "The file is too large for the reader",
  ["Sin archivos locales"] = "No local files",
  ["Descarga un libro o cópialo por USB"] =
    "Download a book or copy one by USB",
  ["Nube"] = "Cloud", ["Inicio"] = "Home",
  ["Atrás"] = "Back", ["Adelante"] = "Forward",
  ["Opciones"] = "Options", ["Salir"] = "Exit",
  ["Ruta"] = "Path", ["Filtro"] = "Filter",
  ["Todos"] = "All", ["Libros"] = "Books",
  ["PDF"] = "PDF", ["Manga/CBZ"] = "Manga/CBZ",
  ["Orden"] = "Sort", ["Nombre"] = "Name",
  ["Tamaño"] = "Size", ["Fecha"] = "Date",
  ["No compatibles"] = "Incompatible",
  ["Mostrar"] = "Show", ["Ocultar"] = "Hide",
  ["Destino descarga"] = "Download destination",
  ["Automático"] = "Automatic",
  ["Solo app"] = "App only",
  ["Elegir carpeta de Dropbox"] = "Choose Dropbox folder",
  ["Elegir esta carpeta"] = "Choose this folder",
  ["Carpeta local"] = "Local folder",
  ["Cambiar local"] = "Change local",
  ["No disponible en este firmware"] =
    "Not available on this firmware",
  ["descargar · convertir"] = "download · convert",
  ["convertir"] = "convert",
  ["Licorice no lo abre directo"] =
    "Licorice cannot open it directly",
  ["Convierte PDF/CBZ a XTC o EPUB"] =
    "Convert PDF/CBZ to XTC or EPUB",
  ["Descargar igual"] = "Download anyway",
  ["Abrir libro"] = "Open book",
  ["Busca en Biblioteca o Archivos"] =
    "Check Library or All Files",
  ["Si no aparece: Archivos > AppFiles > dropboxink"] =
    "If missing: All Files > AppFiles > dropboxink",
  ["Ábrelo una vez y revisa Biblioteca"] =
    "Open it once, then check Library",
  ["O muévelo por USB a tu carpeta de libros"] =
    "Or move it by USB to your books folder",
  ["Este formato necesita conversión"] =
    "This format needs conversion",
  ["No aparecerá como libro legible"] =
    "It will not appear as a readable book",
  ["Guardado para convertir/mover por USB"] =
    "Saved to convert or move by USB",
  ["Sincronizar esta carpeta"] = "Sync this folder",
  ["Navega y elige la carpeta"] = "Browse and choose the folder",
  ["Destino local"] = "Local destination",
  ["Sin resultados con este filtro"] = "No results with this filter",
  ["Carpetas siempre visibles"] = "Folders always shown",
  ["Idioma"] = "Language",
  ["Ábrelo una vez o muévelo por USB"] = "Open it once or move it by USB",
  ["Elige AppFiles/dropboxink/"] = "Choose AppFiles/dropboxink/",
  ["Apps"] = "Apps", ["App · instalar"] = "App · install",
  ["Instalar app"] = "Install app",
  ["Ábrelo en Archivos > Todo e instala"] =
    "Open it in All Files > All and install",
  ["Actualiza sin perder sesión ni ajustes"] =
    "Updates keep your session and settings",
  ["Operaciones"] = "File actions", ["Copiar"] = "Copy",
  ["Mover"] = "Move", ["Borrar"] = "Delete",
  ["¿Borrar de Dropbox?"] = "Delete from Dropbox?",
  ["¿Borrar del lector?"] = "Delete from reader?",
  ["No se puede deshacer"] = "This cannot be undone",
  ["Sí, borrar"] = "Yes, delete",
  ["Copiar a..."] = "Copy to...", ["Mover a..."] = "Move to...",
  ["Elegir carpeta"] = "Choose folder",
  ["Elegir destino de descarga"] = "Choose download folder",
  ["Elegir carpeta local"] = "Choose local folder",
  ["Nueva carpeta"] = "New folder",
  ["Nombre de la carpeta"] = "Folder name",
  ["Crear"] = "Create", ["Creando..."] = "Creating...",
  ["No pude crear la carpeta"] = "I could not create the folder",
  ["Ya existe en destino"] = "Already at destination",
  ["¿Copiar aquí?"] = "Copy here?", ["¿Mover aquí?"] = "Move here?",
  ["¡Copiado!"] = "Copied!", ["¡Movido!"] = "Moved!",
  ["¡Borrado!"] = "Deleted!",
  ["Convertir en el lector no es viable"] =
    "Converting on the reader is not viable",
  ["Descarga y convierte en tu compu"] =
    "Download and convert on your computer",
  ["Destino de descarga"] = "Download destination",
  ["Cambiar destino"] = "Change destination",
  ["Carpeta de sincronización"] = "Sync folder",
  ["Raíz local"] = "Local root",
  ["Paso: operación"] = "Step: file operation",
  ["Recargar"] = "Reload", ["Ya está ahí"] = "Already there",
  ["Operación no disponible"] = "Operation not available",
  ["El firmware no expone esta carpeta"] =
    "The firmware does not expose this folder",
  ["Carpeta sync"] = "Sync folder",
  ["Convertir PDF al sincronizar"] =
    "Convert PDFs when syncing",
  ["Sí"] = "Yes", ["No"] = "No",
  ["Bajó"] = "Downloaded", ["Subió"] = "Uploaded",
  ["Convertidos"] = "Converted",
  ["PDF sin convertir"] = "PDF not converted",
  ["Sin cambios: ya estaba sincronizado"] =
    "No changes: already in sync",
  ["Cambiar carpeta"] = "Change folder",
  ["Convertir con CloudConvert"] = "Convert with CloudConvert",
  ["Convirtiendo con CloudConvert..."] =
    "Converting with CloudConvert...",
  ["Clave de CloudConvert"] = "CloudConvert API key",
  ["Pega tu clave de CloudConvert"] =
    "Paste your CloudConvert API key",
  ["Teclear clave"] = "Type API key",
  ["1. cloudconvert.com: cuenta gratis"] =
    "1. cloudconvert.com: free account",
  ["2. Dashboard, Authorization,"] =
    "2. Dashboard, Authorization,",
  ["API Keys, Create"] = "API Keys, Create",
  ["Leer archivo"] = "Read file",
  ["4. Pega la clave en el archivo:"] =
    "4. Paste the key into the file:",
  ["El archivo sigue con la plantilla (clave)"] =
    "The file still has the template",
  ["Pega tu clave en el archivo"] =
    "Paste your API key into the file",
  ["Clave no válida en el archivo"] =
    "Invalid key in the file",
  ["Debe contener solo la clave"] =
    "It must contain only the API key",
  ["Cambiar clave"] = "Replace API key",
  ["Encontré: solo la plantilla"] =
    "Found: template only",
  ["Encontré: ninguna clave"] = "Found: no API key",
  ["Encontré: varias claves posibles"] =
    "Found: several possible keys",
  ["Encontré: texto con caracteres raros"] =
    "Found: text with unusual characters",
  ["Encontré: texto demasiado corto"] =
    "Found: text is too short",
  ["Formato: solo la clave en una línea"] =
    "Format: key alone on one line",
  ["o instrucciones con # y clave debajo"] =
    "or # instructions, key below",
  ["Sin comillas ni la palabra Bearer"] =
    "No quotes or Bearer word needed",
  ["3. Scopes: task.read + task.write"] =
    "3. Scopes: task.read + task.write",
  ["o teclearla con Teclear clave"] = "or type it with Type API key",
  ["Sin tarjeta · 10 créditos/día gratis"] =
    "No card · 10 free credits/day",
  ["Gratis: 10 créditos/día"] = "Free: 10 credits/day",
  ["El archivo se envía a CloudConvert"] =
    "The file is sent to CloudConvert",
  ["Clave guardada solo en este lector"] =
    "API key kept only on this reader",
  ["Error de CloudConvert"] = "CloudConvert error",
  ["Revisa tu clave y scopes"] = "Check your key and scopes",
  ["Error al descargar el EPUB"] = "Error downloading the EPUB",
  ["La conversión terminó; reintenta la descarga"] =
    "Conversion finished; retry the download",
  ["No se gastará otro crédito"] = "No extra credit will be used",
  ["Paso: descarga del EPUB convertido"] =
    "Step: converted EPUB download",
  ["Paso: consultar la conversión"] =
    "Step: check the conversion",
  ["Paso: crear la conversión"] = "Step: create the conversion",
  ["Paso: exportar el EPUB"] = "Step: export the EPUB",
  ["Paso: buscar conversión anterior"] =
    "Step: look for a previous conversion",
  ["Reanudar descarga"] = "Resume download",
  ["Ya hay una conversión guardada"] =
    "A saved conversion already exists",
  ["Cuota gratis agotada hoy"] = "Free quota used up today",
  ["Vuelve mañana o revisa tu cuenta"] =
    "Try tomorrow or check your account",
  ["O usa ... > Convertir con CloudConvert"] =
    "Or use ... > Convert with CloudConvert",
  ["Convertir al sincronizar"] = "Convert when syncing",
  ["Sin convertir: falta clave CloudConvert"] =
    "Not converted: CloudConvert key missing",
  ["Descargar PDF directo"] = "Download PDF directly",
  ["Descargar CBZ directo"] = "Download CBZ directly",
  ["PDF · convertir"] = "PDF · convert",
  ["CBZ · convertir"] = "CBZ · convert",
  ["¿Convertir PDF/CBZ?"] = "Convert PDF/CBZ?",
  ["PDF/CBZ para convertir"] = "PDF/CBZ to convert",
  ["No se descarga el original"] =
    "The original is not downloaded",
  ["Dejar pendientes"] = "Leave pending",
  ["Falta clave CloudConvert"] = "CloudConvert key missing",
  ["Sincronizar sin convertir"] = "Sync without converting",
  ["Pendientes sin convertir"] = "Pending, not converted",
  ["Reanuda al sincronizar después"] =
    "Resume by syncing later",
  ["Queda pendiente para reanudar"] =
    "Left pending to resume later",
  ["Sin descargar el original"] =
    "Original not downloaded",
  ["Downloads no disponible: uso AppFiles"] =
    "Downloads unavailable: using AppFiles",
  ["Public no disponible: uso AppFiles"] =
    "Public unavailable: using AppFiles",
  ["Carpeta no disponible en este firmware"] =
    "Folder unavailable on this firmware",
  ["Uso AppFiles/dropboxink/"] = "Using AppFiles/dropboxink/",
}
local function tr(t)
  if lang == "en" and t then return EN[t] or t end
  return t
end
local function detect_lang(ctx)
  local saved = ctx.state and ctx.state.lang
  if saved == "es" or saved == "en" then lang = saved return end
  local loc = ctx.i18n and ctx.i18n.locale
  lang = (type(loc) == "string" and loc:sub(1, 2) == "en")
    and "en" or "es"
end
local function save_state(ctx)
  if ctx.save_state then pcall(function() ctx:save_state() end) end
end
local function set_lang(ctx, l)
  lang = l
  if ctx.state then ctx.state.lang = l save_state(ctx) end
  refresh(ctx, true)
end

----------------------------------------------------------------------
-- Tema claro/oscuro (patron Buscaminas v0.3.0)
----------------------------------------------------------------------
local dark, theme_setting, system_dark = false, "auto", nil
local PAPER, INK = 0, 15
local function detect_system_dark(ctx)
  local probes = {
    function() return ctx.device:display().dark end,
    function() return ctx.screen and ctx.screen.dark end,
    function() return ctx.display and ctx.display.dark end,
  }
  for _, probe in ipairs(probes) do
    local ok, v = pcall(probe)
    if ok and v ~= nil then return v and true or false end
  end
  return nil
end
local function apply_theme(ctx)
  local saved = ctx.state and ctx.state.theme
  if saved == "auto" or saved == "light" or saved == "dark"
     or saved == "sys" then
    theme_setting = saved
  else theme_setting = "auto" end
  system_dark = detect_system_dark(ctx)
  local want_dark, sys_dark
  if theme_setting == "dark" then
    want_dark, sys_dark = true, system_dark or false
  elseif theme_setting == "light" then
    want_dark, sys_dark = false, system_dark or false
  elseif theme_setting == "sys" then
    want_dark, sys_dark = true, true
  else
    sys_dark = system_dark or false
    want_dark = sys_dark
  end
  dark = want_dark ~= sys_dark
  if dark then PAPER, INK = 15, 0 else PAPER, INK = 0, 15 end
end
local THEME_CYCLE = { "auto", "light", "dark", "sys" }
local function cycle_theme(ctx)
  local nxt = "auto"
  for i, v in ipairs(THEME_CYCLE) do
    if v == theme_setting then
      nxt = THEME_CYCLE[i % #THEME_CYCLE + 1]
    end
  end
  if ctx.state then ctx.state.theme = nxt save_state(ctx) end
  apply_theme(ctx)
  refresh(ctx, true)
end
local function theme_label()
  if theme_setting == "light" then return "Tema: Claro" end
  if theme_setting == "dark" then return "Tema: Oscuro" end
  if theme_setting == "sys" then return "Tema: Sistema" end
  return "Tema: Auto"
end

----------------------------------------------------------------------
-- Texto que cabe
----------------------------------------------------------------------
local FONT_ORDER = { "large", "medium", "small" }
local function text_width(font, t)
  if font and font.measure then
    local ok, w = pcall(function() return font:measure(t) end)
    if ok and type(w) == "number" and w > 0 then return w end
  end
  return #t * 12
end
local function draw_fit(ctx, g, cx, y, t, level, max_w, opts)
  opts = opts or {}
  local start = (level == "large" and 1)
    or (level == "medium" and 2) or 3
  local chosen = 3
  for i = start, 3 do
    if text_width(ctx.fonts[FONT_ORDER[i]], t) * 1.08 <= max_w then
      chosen = i break
    end
  end
  g:text(cx, y + (chosen - start) * 3, t,
         { font = ctx.fonts[FONT_ORDER[chosen]], align = "center",
           bold = opts.bold, color = opts.color or INK })
end
local function draw_left(ctx, g, x, y, t, level, max_w, opts)
  opts = opts or {}
  local start = (level == "large" and 1)
    or (level == "medium" and 2) or 3
  local chosen, txt = 3, t
  for i = start, 3 do
    if text_width(ctx.fonts[FONT_ORDER[i]], txt) * 1.08 <= max_w then
      chosen = i break
    end
    chosen = i
  end
  -- recortar con puntos suspensivos si aun no cabe
  while #txt > 4 and
      text_width(ctx.fonts[FONT_ORDER[chosen]], txt) * 1.08 > max_w do
    txt = txt:sub(1, #txt - 4) .. "..."
  end
  g:text(x, y, txt,
         { font = ctx.fonts[FONT_ORDER[chosen]], align = "left",
           bold = opts.bold, color = opts.color or INK })
end

----------------------------------------------------------------------
-- Estado
----------------------------------------------------------------------
local screen = "login" -- login|browse|local|confirm|busy|error|done|logout|reauth|syncplan
local busy_msg, err_title, err_msg, err_retry = nil, nil, nil, nil
local access_token, refresh_token = nil, nil
local pkce_verifier, pkce_created = nil, nil
local login_url, qr_img, qr_for = nil, nil, nil
local qr_w, qr_scale, qr_size, qr_box = 0, 0, 0, 0
local PKCE_TTL = 3600 -- 1 h: el codigo de Dropbox vence antes
local path_stack = {}        -- {path=, name=}
local entries, page = {}, 1
local pending_book = nil
local confirm_kind, confirm_title, confirm_lines = nil, nil, {}
local confirm_yes = "Sobrescribir"
local confirm_no = "Cancelar"
local local_entries, local_page = {}, 1
local pending_local = nil
-- Estado v0.4 agrupado: el chunk principal tiene limite de
-- 200 locales en Lua.
local X = { raw_entries = {}, local_raw = {}, pending_dest = nil,
  filter_type = "all", sort_mode = "name", show_incompat = true,
  dest_pref = "auto", nav_history = {}, nav_index = 0,
  sync_stack = {}, sync_entries = {}, sync_page = 1,
  sync_local_dest = "appfiles", dl_book = nil,
  sync_pending_count = 0, sync_pending_names = "",
  sync_convert_pdf = false, sync_auto = false,
  dl_dest_label = "AppFiles/dropboxink/", dl_public_ok = false,
  dl_open_id = nil, fake_public = nil,
  download_dest = { store = "appfiles", path = "" },
  sync_dest = { store = "appfiles", path = "" },
  local_dest = { store = "appfiles", path = "" },
  local_stack = {}, menu_kind = nil, menu_title = "",
  menu_items = {}, menu_return = "options",
  picker_kind = nil, picker_side = "cloud", picker_stack = {},
  picker_entries = {}, picker_page = 1, picker_return = "browse",
  picker_cloud_path = "", picker_local = nil,
  op_kind = nil, op_entry = nil, op_view = nil,
  op_dest_cloud = nil, op_dest_local = nil,
  crumb_rects = {}, last_op = "" }
local granted_scopes = ""
local pending_write_action = nil -- descriptor serializable
local attempt_scope, attempt_return = nil, nil
local execute_pending, ask_upload, plan_sync, do_upload_checked, current_path, push_history -- forward
local sync_plan, sync_result = nil, nil
local up_name, up_size, up_sent, up_job = nil, 0, 0, nil
local dl_cancelled = false
local dl_name, dl_size, dl_got, dl_job = nil, 0, 0, nil
local last_timeout, last_save_name = 0, "" -- solo diagnostico
local dest_ok = false
local code_source, code_file_clean = nil, nil
local CODE_FILE = "codigo-dropbox.txt"
local CODE_PATH = "AppFiles/dropboxink/" .. CODE_FILE
local CODE_MARKER = "DROPBOXINK-PEGA-TU-CODIGO-AQUI"
local CODE_TEMPLATE = table.concat({
  "# Dropboxink / X4InkBox",
  "# Pega tu codigo de Dropbox en una linea nueva debajo",
  "# de estas instrucciones y guarda el archivo.",
  "# Paste your Dropbox code on a new line below these",
  "# instructions and save the file.",
  "# " .. CODE_MARKER,
  "",
}, "\n")
local ensure_code_file -- forward
local mock_queue = nil       -- solo pruebas: respuestas inyectadas

-- global a proposito: el chunk principal roza el limite de
-- 200 locales de Lua
function refresh(ctx, force_full)
  _partial_count = (_partial_count or 0) + 1
  if force_full or _partial_count >= 6 then
    _partial_count = 0
    refresh(ctx)
  else
    ctx:invalidate()
  end
end
local function b64url(ctx, raw)
  local s = ctx.base64:encode(raw)
  return (s:gsub("%+", "-"):gsub("/", "_"):gsub("=+$", ""))
end
local function urlenc(ctx, s)
  local ok, v = pcall(function() return ctx.url:encode(s) end)
  if ok and v then return v end
  return (s:gsub("[^%w%-_%.~]", function(c)
    return string.format("%%%02X", string.byte(c)) end))
end

-- Ofuscacion simple del refresh_token en storage (no es
-- cifrado fuerte; evita que quede en claro en la microSD).
local SCRAMBLE_KEY = "dropboxink/x4"
local function scramble(v)
  local out = {}
  for i = 1, #v do
    local k = SCRAMBLE_KEY:byte((i - 1) % #SCRAMBLE_KEY + 1)
    local b = v:byte(i)
    local x, bit = 0, 1
    local bb, kk = b, k
    while bb > 0 or kk > 0 do
      if bb % 2 ~= kk % 2 then x = x + bit end
      bb, kk, bit = bb // 2, kk // 2, bit * 2
    end
    out[#out + 1] = string.format("%02x", x)
  end
  return "x1:" .. table.concat(out)
end
local function unscramble(v)
  if type(v) ~= "string" or v:sub(1, 3) ~= "x1:" then return nil end
  local hex, out = v:sub(4), {}
  for i = 1, #hex, 2 do
    local b = tonumber(hex:sub(i, i + 1), 16)
    if not b then return nil end
    local k = SCRAMBLE_KEY:byte((#out) % #SCRAMBLE_KEY + 1)
    local x, bit, bb, kk = 0, 1, b, k
    while bb > 0 or kk > 0 do
      if bb % 2 ~= kk % 2 then x = x + bit end
      bb, kk, bit = bb // 2, kk // 2, bit * 2
    end
    out[#out + 1] = string.char(x)
  end
  return table.concat(out)
end
local function store_refresh(ctx)
  pcall(function()
    if refresh_token then
      ctx.storage:write("auth.txt", scramble(refresh_token))
    else
      ctx.storage:remove("auth.txt")
    end
  end)
end
local function load_refresh(ctx)
  local ok, text = pcall(function()
    return ctx.storage:read("auth.txt") end)
  if ok and type(text) == "string" then
    refresh_token = unscramble(text)
  end
  return refresh_token
end
local function store_scopes(ctx)
  pcall(function() ctx.storage:write("scopes.txt", granted_scopes) end)
end
local function load_scopes(ctx)
  local ok, text = pcall(function()
    return ctx.storage:read("scopes.txt") end)
  if ok and type(text) == "string" then
    granted_scopes = text:gsub("%s+$", "")
  end
  return granted_scopes
end
local function has_write()
  return granted_scopes:find("files.content.write", 1, true) ~= nil
    and granted_scopes:find("files.metadata.write", 1, true) ~= nil
end
-- El flujo exige salir a USB entre escanear el QR y leer el
-- archivo; si la app se cierra, el verifier debe sobrevivir o
-- ya no coincide con el challenge del codigo pegado.
local function now_sec(ctx)
  local v = 0
  pcall(function() v = ctx.clock:now().epoch_sec end)
  return tonumber(v) or 0
end
local function store_pkce(ctx)
  pcall(function()
    if pkce_verifier then
      ctx.storage:write("pkce.txt",
        tostring(pkce_created or now_sec(ctx)) .. "\n"
        .. scramble(pkce_verifier))
    else
      ctx.storage:remove("pkce.txt")
    end
  end)
end
local function load_pkce(ctx)
  local ok, text = pcall(function()
    return ctx.storage:read("pkce.txt") end)
  if not ok or type(text) ~= "string" then return nil end
  local ts, enc = text:match("^(%d+)\n(.+)$")
  local verifier = enc and unscramble(enc:gsub("%s+$", ""))
  if not verifier or #verifier < 43 then return nil end
  local now = now_sec(ctx)
  if now > 0 and (tonumber(ts) or 0) > 0
     and now - tonumber(ts) > PKCE_TTL then
    pkce_verifier, pkce_created = nil, nil
    store_pkce(ctx)
    return nil
  end
  pkce_verifier, pkce_created = verifier, tonumber(ts)
  return verifier
end
local function clear_pkce(ctx)
  pkce_verifier, pkce_created = nil, nil
  store_pkce(ctx)
end
-- Estado completo del intento de (re)autorizacion: verifier,
-- scope, accion pendiente, carpeta y pantalla de retorno.
-- Sobrevive a cerrar la app / salir a USB; sin esto la
-- reautorizacion generaba otro verifier y el codigo pegado
-- ya no coincidia (hardware v0.3.0).
local function store_attempt(ctx)
  pcall(function()
    if not pkce_verifier then
      ctx.storage:remove("attempt.txt") return
    end
    local data = {
      verifier = scramble(pkce_verifier),
      created = pkce_created or now_sec(ctx),
      scope = attempt_scope or SCOPES,
      action = pending_write_action,
      path_stack = path_stack,
      return_screen = attempt_return or "browse",
    }
    ctx.storage:write("attempt.txt", ctx.json:encode(data))
  end)
end
local function clear_attempt(ctx)
  pending_write_action, attempt_scope, attempt_return = nil, nil, nil
  pcall(function() ctx.storage:remove("attempt.txt") end)
  clear_pkce(ctx)
end
local function load_attempt(ctx)
  local ok, text = pcall(function()
    return ctx.storage:read("attempt.txt") end)
  if not ok or type(text) ~= "string" or text == "" then
    return false
  end
  local data = nil
  pcall(function() data = ctx.json:decode(text) end)
  if type(data) ~= "table" then return false end
  local verifier = unscramble(data.verifier or "")
  if not verifier or #verifier < 43 then return false end
  local created = tonumber(data.created) or 0
  local now = now_sec(ctx)
  if now > 0 and created > 0 and now - created > PKCE_TTL then
    clear_attempt(ctx) return false
  end
  pkce_verifier, pkce_created = verifier, created
  attempt_scope = data.scope or SCOPES
  attempt_return = data.return_screen or "browse"
  pending_write_action = data.action
  if type(data.path_stack) == "table" then
    path_stack = data.path_stack
  end
  return true
end

----------------------------------------------------------------------
-- Transporte HTTP (ctx.net; cola mock solo para pruebas)
----------------------------------------------------------------------
local function http(ctx, req, cb)
  -- Contrato del host: timeout_ms solo acepta 1000..60000.
  -- Pedir 180000 al descargar devolvia invalid_argument en
  -- hardware (v0.2.3) y se disfrazaba de error de Wi-Fi.
  local t = tonumber(req.timeout_ms) or 30000
  if t < 1000 then t = 1000 end
  if t > 60000 then t = 60000 end
  req.timeout_ms = math.floor(t)
  last_timeout = req.timeout_ms
  last_save_name = (req.save and req.save.name) or ""
  if mock_queue and #mock_queue > 0 then
    local resp = table.remove(mock_queue, 1)
    if req.save and resp.saved_body ~= nil then
      pcall(function()
        ctx.files:write(req.save.name, resp.saved_body) end)
      resp.saved = true
    end
    if ctx.after then
      ctx:after(10, function() cb(ctx, resp) end)
    else cb(ctx, resp) end
    return { cancel = function() end }
  end
  local ok, job, err = pcall(ctx.net.request, ctx.net, req,
    function(_, resp) cb(ctx, resp) end)
  if not ok or not job then
    if err == "busy" and ctx.after then
      ctx:after(300, function() http(ctx, req, cb) end)
      return { cancel = function() end }
    end
    cb(ctx, { ok = false, err = tostring(err or job) })
    return nil
  end
  return job
end

local err_lines = nil
local function show_error(ctx, title, msg, retry, lines)
  screen, err_title, err_msg, err_retry =
    "error", title, msg, retry
  err_lines = lines
  refresh(ctx)
end
local function back_to_login(ctx)
  screen = "login"
  refresh(ctx)
end
local function show_busy(ctx, msg)
  screen, busy_msg = "busy", msg
  refresh(ctx)
end

-- Clasifica una respuesta: nil si ok, o titulo/mensaje de error
local function resp_error(ctx, resp)
  if not resp or resp.ok == false or resp.err then
    local d = resp and (resp.err or resp.error)
    local detail = nil
    if d then detail = { tostring(d):sub(1, 110) } end
    if resp and tonumber(resp.status)
       and tonumber(resp.status) >= 400 then
      detail = detail or {}
      table.insert(detail, 1, "HTTP " .. tostring(resp.status))
    end
    -- invalid_argument es el host rechazando la peticion
    -- (timeout fuera de rango, nombre/ruta invalida), no
    -- la red ni Dropbox: no mandar a revisar el Wi-Fi.
    if d and tostring(d):find("limit_exceeded", 1, true) then
      return "Archivo muy grande",
        "El archivo es demasiado grande para el lector", detail
    end
    if d and tostring(d):find("invalid_argument", 1, true) then
      return "Error del lector",
        "La app formó mal la petición", detail
    end
    return "Sin conexión", "Revisa el Wi-Fi del lector", detail
  end
  local st = tonumber(resp.status) or 0
  if st >= 200 and st < 300 then return nil end
  -- Detalle que devuelve Dropbox (sin codigo ni tokens),
  -- para diagnosticar en hardware: error + descripcion.
  local detail = nil
  if type(resp.body) == "string" and resp.body ~= "" then
    local ok, data = pcall(function()
      return ctx.json:decode(resp.body) end)
    if ok and type(data) == "table" then
      local e = data.error
      if type(e) == "table" then e = e[".tag"] end
      local d = data.error_description or data.error_summary
      if type(e) == "string" and e ~= "" then
        detail = { e }
        if type(d) == "string" and d ~= "" then
          detail[#detail + 1] = d:sub(1, 110)
        end
      elseif type(d) == "string" and d ~= "" then
        detail = { d:sub(1, 110) }
      end
    end
  end
  if not detail then detail = { "HTTP " .. st } end
  if st == 400 or st == 401 then
    return "Código rechazado",
      "Genera uno nuevo con Nuevo QR", detail
  end
  return "Error de Dropbox",
    "Inténtalo de nuevo en un momento", detail
end
local function decode_json(ctx, body)
  if type(body) ~= "string" or body == "" then return nil end
  local ok, v = pcall(function() return ctx.json:decode(body) end)
  if ok and type(v) == "table" then return v end
  return nil
end

----------------------------------------------------------------------
-- OAuth PKCE
----------------------------------------------------------------------
local function new_login(ctx, force_new)
  if force_new then clear_pkce(ctx) end
  if not pkce_verifier then load_pkce(ctx) end
  if not pkce_verifier then
    local raw = nil
    pcall(function() raw = ctx.random:bytes(32) end)
    if not raw or #raw < 16 then
      raw = tostring(now_sec(ctx)) .. tostring(math.random(1e9))
    end
    pkce_verifier = b64url(ctx, raw)
    pkce_created = now_sec(ctx)
    store_pkce(ctx)
  end
  local challenge = b64url(ctx, ctx.hash:sha256(pkce_verifier))
  login_url = AUTH_URL
    .. "?client_id=" .. APP_KEY
    .. "&response_type=code"
    .. "&token_access_type=offline"
    -- Solo los permisos activados en la consola; si falta
    -- alguno o no se pulso Submit, Dropbox lo dira al
    -- autorizar en el movil en vez de fallar al listar.
    .. "&scope=" .. urlenc(ctx, attempt_scope or SCOPES)
    .. "&code_challenge=" .. challenge
    .. "&code_challenge_method=S256"
  qr_img, qr_for = nil, nil
  store_attempt(ctx)
  if ensure_code_file then ensure_code_file(ctx) end
  screen = "login"
  refresh(ctx)
end

local list_folder -- forward
local function token_request(ctx, form, cb)
  http(ctx, {
    url = TOKEN_URL, method = "POST",
    headers = { ["Content-Type"] =
      "application/x-www-form-urlencoded" },
    body = form,
  }, function(_, resp)
    local title, msg, detail = resp_error(ctx, resp)
    if title then return cb(nil, title, msg, detail) end
    local data = decode_json(ctx, resp.body)
    if not data or not data.access_token then
      return cb(nil, "Error de Dropbox",
        "Inténtalo de nuevo en un momento")
    end
    access_token = data.access_token
    if type(data.scope) == "string" and data.scope ~= "" then
      granted_scopes = data.scope
      store_scopes(ctx)
    end
    if data.refresh_token then
      refresh_token = data.refresh_token
      store_refresh(ctx)
    end
    cb(data)
  end)
end

local function clean_code_file(ctx)
  code_file_clean = true
  if not code_source then
    -- Tecleado: tambien dejar la plantilla limpia lista.
    if ensure_code_file then ensure_code_file(ctx, true) end
    return
  end
  local store = code_source.kind == "storage"
    and ctx.storage or ctx.files
  -- Borrar el codigo dejando la plantilla para la proxima vez.
  pcall(function() store:write(CODE_FILE, CODE_TEMPLATE) end)
  local ok, text = pcall(function()
    return store:read(CODE_FILE) end)
  code_file_clean = ok and type(text) == "string"
    and text:find(CODE_MARKER, 1, true) ~= nil
  if not code_file_clean then
    pcall(function() store:remove(CODE_FILE) end)
    ok, text = pcall(function() return store:read(CODE_FILE) end)
    code_file_clean = not (ok and type(text) == "string"
      and text ~= "")
    if code_file_clean and ensure_code_file then
      ensure_code_file(ctx)
    end
  end
  code_source = nil
end

local function exchange_code(ctx, code, source)
  code_source = source
  show_busy(ctx, "Conectando...")
  local form = "code=" .. urlenc(ctx, code)
    .. "&grant_type=authorization_code"
    .. "&client_id=" .. APP_KEY
    .. "&code_verifier=" .. urlenc(ctx, pkce_verifier or "")
  token_request(ctx, form, function(data, title, msg, detail)
    if not data then
      -- No regenerar PKCE: el mismo QR/verifier sigue valido
      -- para corregir el archivo o autorizar de nuevo.
      local retry = source
        and function() read_code_file(ctx) end
        or function() back_to_login(ctx) end
      return show_error(ctx, title, msg, retry, detail)
    end
    local action = pending_write_action
    local ret_stack = path_stack
    clear_attempt(ctx)
    clean_code_file(ctx)
    if action and has_write() then
      pending_write_action = action -- para notice/execute
      path_stack = ret_stack
      if code_file_clean == false then
        screen = "notice"
        refresh(ctx)
      else
        execute_pending(ctx)
      end
      return
    end
    pending_write_action = nil
    if code_file_clean == false then
      screen = "notice"
      refresh(ctx)
    else
      list_folder(ctx, current_path())
    end
  end)
end

local function valid_code(code)
  return type(code) == "string" and #code >= 10
    and #code <= 200 and code:match("^[%w%-%._~]+$") ~= nil
end

-- Acepta el codigo en cualquier linea que no sea comentario
-- (# o //) ni la plantilla. Devuelve codigo, o nil+estado:
-- "template" (solo plantilla/comentarios), "empty", "invalid".
local function parse_code_text(text)
  if type(text) ~= "string" then return nil, "empty" end
  text = text:gsub("^\239\187\191", "")
  local saw_template, saw_invalid = false, false
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local t = line:gsub("^%s+", ""):gsub("%s+$", "")
      :gsub("\r$", "")
    if t ~= "" then
      if t:find(CODE_MARKER, 1, true) then
        saw_template = true
      elseif t:sub(1, 1) == "#" or t:sub(1, 2) == "//" then
        -- comentario de la plantilla o del usuario: ignorar
      elseif valid_code(t) then
        return t
      else
        saw_invalid = true
      end
    end
  end
  if saw_invalid then return nil, "invalid" end
  if saw_template then return nil, "template" end
  return nil, "empty"
end

-- Crea carpeta/archivo plantilla si falta. Nunca sobrescribe
-- un codigo valido esperando lectura. Con force_template solo
-- limpia si no hay codigo valido (tras teclearlo).
ensure_code_file = function(ctx, force_template)
  local ok, text = pcall(function()
    return ctx.files:read(CODE_FILE) end)
  if ok and type(text) == "string" then
    local code = parse_code_text(text)
    if code then return false end -- codigo esperando: intacto
    if not force_template then return false end
  end
  local wok = pcall(function()
    ctx.files:write(CODE_FILE, CODE_TEMPLATE) end)
  return wok
end

function read_code_file(ctx)
  local stores = {
    { kind = "files", store = ctx.files },
    { kind = "storage", store = ctx.storage },
  }
  local saw_template, saw_empty, saw_invalid = false, false, false
  for _, item in ipairs(stores) do
    local ok, text = pcall(function()
      return item.store:read(CODE_FILE) end)
    if ok and type(text) == "string" then
      local code, state = parse_code_text(text)
      if code then
        return exchange_code(ctx, code, { kind = item.kind })
      elseif state == "template" then saw_template = true
      elseif state == "invalid" then saw_invalid = true
      else saw_empty = true end
    end
  end
  if saw_template then
    return show_error(ctx, "El archivo sigue con la plantilla",
      "Pega tu código de Dropbox en el archivo",
      function() read_code_file(ctx) end, { CODE_PATH })
  end
  if saw_invalid or saw_empty then
    return show_error(ctx, "Archivo vacío o no válido",
      "Debe contener solo el código de Dropbox",
      function() read_code_file(ctx) end, { CODE_PATH })
  end
  -- No existia (borrado con la app abierta): crearlo ahora.
  ensure_code_file(ctx)
  show_error(ctx, "Ya creé el archivo para ti",
    "Pega tu código de Dropbox en el archivo",
    function() read_code_file(ctx) end, { CODE_PATH })
end

local function refresh_access(ctx, cb)
  if not refresh_token then return cb(false) end
  local form = "grant_type=refresh_token"
    .. "&refresh_token=" .. urlenc(ctx, refresh_token)
    .. "&client_id=" .. APP_KEY
  token_request(ctx, form, function(data)
    cb(data ~= nil)
  end)
end

local function api_call(ctx, endpoint, arg, cb, retried)
  local function send()
    http(ctx, {
      url = API .. endpoint, method = "POST",
      headers = {
        ["Authorization"] = "Bearer " .. (access_token or ""),
        ["Content-Type"] = "application/json",
      },
      body = ctx.json:encode(arg),
    }, function(_, resp)
      local st = resp and tonumber(resp.status) or 0
      if st == 401 and not retried and refresh_token then
        return refresh_access(ctx, function(ok)
          if ok then api_call(ctx, endpoint, arg, cb, true)
          else cb(nil, "Sesión vencida",
            "Vuelve a autorizar la app") end
        end)
      end
      local title, msg, detail = resp_error(ctx, resp)
      if title then return cb(nil, title, msg, detail) end
      cb(decode_json(ctx, resp.body) or {})
    end)
  end
  if access_token then send()
  else refresh_access(ctx, function(ok)
    if ok then send()
    else cb(nil, "Sesión vencida",
      "Vuelve a autorizar la app") end
  end) end
end

----------------------------------------------------------------------
-- Listar carpeta (con continue) y filtrar libros
----------------------------------------------------------------------
local function ext_of(name)
  return tostring(name or ""):lower():match("%.([%w]+)$") or ""
end
local function is_readable(name)
  return READABLE_EXT[ext_of(name)] or false
end
local function is_book(name) -- descargable directo
  return DIRECT_EXT[ext_of(name)] or false
end
local function is_convertible(name)
  return CONVERT_EXT[ext_of(name)] or false
end
local function passes_filter(e)
  if e.folder then return true end
  local ext = ext_of(e.name)
  if X.filter_type == "books" and not READABLE_EXT[ext] then
    return false end
  if X.filter_type == "pdf" and ext ~= "pdf" then return false end
  if X.filter_type == "manga" and ext ~= "cbz" and ext ~= "cbr"
     and ext ~= "xtc" and ext ~= "xtch" then return false end
  if X.filter_type == "apps" and ext ~= "xtapp" then return false end
  -- Ocultar incompatibles esconde lo no descargable directo
  -- (PDF/CBZ incluidos), salvo filtro PDF/Manga explicito.
  if not X.show_incompat and not DIRECT_EXT[ext]
      and X.filter_type ~= "pdf"
      and X.filter_type ~= "manga" then
    return false end
  return true
end
local function sorted_filtered(raw)
  local out = {}
  for _, e in ipairs(raw or {}) do
    if passes_filter(e) then out[#out + 1] = e end
  end
  table.sort(out, function(a, b)
    if a.folder ~= b.folder then return a.folder end
    if X.sort_mode == "size" and not a.folder then
      if (a.size or 0) ~= (b.size or 0) then
        return (a.size or 0) > (b.size or 0) end
    elseif X.sort_mode == "date" and not a.folder then
      local da, db = tostring(a.modified or ""),
        tostring(b.modified or "")
      if da ~= db then return da > db end
    end
    return tostring(a.name):lower() < tostring(b.name):lower()
  end)
  return out
end
local function apply_filters()
  entries = sorted_filtered(X.raw_entries)
  local_entries = sorted_filtered(X.local_raw)
  page = math.max(1, math.min(page,
    math.max(1, math.ceil(#entries / PAGE))))
  local_page = math.max(1, math.min(local_page,
    math.max(1, math.ceil(#local_entries / PAGE))))
end
X.dest_label = function(dest)
  dest = dest or X.download_dest
  local root = dest.store == "downloads" and "Downloads/Dropboxink/"
    or dest.store == "public" and "Public/Dropboxink/"
    or "AppFiles/dropboxink/"
  if dest.path and dest.path ~= "" then
    return root .. dest.path .. "/" end
  return root
end

X.known_local = {}
X.load_known_local = function(ctx)
  X.known_local = {}
  local raw = ctx.state and ctx.state.known_local
  if type(raw) == "string" then
    for path in string.gmatch(raw, "[^|]+") do
      X.known_local[path] = true end
  end
end
X.remember_local = function(ctx, path)
  if not path or path == "" then return end
  X.known_local[path] = true
  local parts = {}
  for k in pairs(X.known_local) do parts[#parts + 1] = k end
  table.sort(parts)
  if ctx.state then ctx.state.known_local = table.concat(parts, "|") end
end
local function save_explorer_state(ctx)
  if not ctx.state then return end
  ctx.state.filter_type = X.filter_type
  ctx.state.sort_mode = X.sort_mode
  ctx.state.show_incompat = X.show_incompat
  ctx.state.dest_pref = X.dest_pref
  ctx.state.sync_local_dest = X.sync_dest.store
  ctx.state.download_dest_store = X.download_dest.store
  ctx.state.download_dest_path = X.download_dest.path
  ctx.state.sync_dest_store = X.sync_dest.store
  ctx.state.sync_dest_path = X.sync_dest.path
  ctx.state.sync_convert_pdf = X.sync_convert_pdf
  save_state(ctx)
end
local function load_explorer_state(ctx)
  local s = ctx.state or {}
  if s.filter_type == "all" or s.filter_type == "books"
     or s.filter_type == "pdf" or s.filter_type == "manga"
     or s.filter_type == "apps" then
    X.filter_type = s.filter_type end
  if s.sort_mode == "name" or s.sort_mode == "size"
     or s.sort_mode == "date" then X.sort_mode = s.sort_mode end
  if type(s.show_incompat) == "boolean" then
    X.show_incompat = s.show_incompat end
  if s.dest_pref == "auto" or s.dest_pref == "appfiles" then
    X.dest_pref = s.dest_pref end
  if s.sync_local_dest == "appfiles"
     or s.sync_local_dest == "downloads"
     or s.sync_local_dest == "public" then
    X.sync_local_dest = s.sync_local_dest
    X.sync_dest.store = s.sync_local_dest end
  if s.download_dest_store == "appfiles"
     or s.download_dest_store == "downloads"
     or s.download_dest_store == "public" then
    X.download_dest.store = s.download_dest_store end
  if type(s.download_dest_path) == "string" then
    X.download_dest.path = s.download_dest_path end
  if s.sync_dest_store == "appfiles"
     or s.sync_dest_store == "downloads"
     or s.sync_dest_store == "public" then
    X.sync_dest.store = s.sync_dest_store
    X.sync_local_dest = s.sync_dest_store end
  if type(s.sync_dest_path) == "string" then
    X.sync_dest.path = s.sync_dest_path end
  -- ctx.files no acepta "/" en nombres: AppFiles es raiz unica.
  if X.download_dest.store == "appfiles" then
    X.download_dest.path = "" end
  if X.sync_dest.store == "appfiles" then
    X.sync_dest.path = "" end
  if type(s.sync_convert_pdf) == "boolean" then
    X.sync_convert_pdf = s.sync_convert_pdf end
end
local function human_size(n)
  n = tonumber(n) or 0
  if n < 1024 then return n .. " B" end
  if n < 1048576 then
    return string.format("%.0f KB", n / 1024) end
  return string.format("%.1f MB", n / 1048576)
end

list_folder = function(ctx, path, keep_page)
  show_busy(ctx, "Cargando carpeta...")
  local collected = {}
  local function absorb(data)
    for _, e in ipairs(data.entries or {}) do
      local tag = e[".tag"]
      if tag == "folder" then
        collected[#collected + 1] = { folder = true,
          name = e.name, path = e.path_lower }
      elseif tag == "file" then
        -- Se ven todos: los incompatibles atenuados con
        -- motivo, para que Yeudiel sepa que estan ahi.
        collected[#collected + 1] = { folder = false,
          name = e.name, path = e.path_lower, id = e.id,
          size = tonumber(e.size) or 0,
          book = is_book(e.name or ""),
          convertible = is_convertible(e.name or ""),
          readable = is_readable(e.name or ""),
          app = ext_of(e.name or "") == "xtapp",
          modified = e.server_modified or e.client_modified }
      end
    end
  end
  local function finish()
    X.raw_entries = collected
    if not keep_page then page = 1 end
    apply_filters()
    if #X.nav_history == 0 then push_history("cloud") end
    screen = "browse"
    refresh(ctx)
  end
  local function more(cursor)
    api_call(ctx, "/files/list_folder/continue",
      { cursor = cursor }, function(data, title, msg, detail)
        if not data then
          return show_error(ctx, title, msg,
            function() list_folder(ctx, path) end, detail)
        end
        absorb(data)
        if data.has_more and #collected < 1000 then
          more(data.cursor)
        else finish() end
      end)
  end
  api_call(ctx, "/files/list_folder",
    { path = path, recursive = false, limit = 200 },
    function(data, title, msg, detail)
      if not data then
        if title == "Sesión vencida" then
          -- No borrar la sesion guardada: un fallo de red al
          -- renovar no debe obligar a reautorizar. Solo
          -- Cerrar sesion borra el refresh_token.
          access_token = nil
          return show_error(ctx, title, msg,
            function() list_folder(ctx, path) end, detail)
        end
        return show_error(ctx, title, msg,
          function() list_folder(ctx, path) end, detail)
      end
      absorb(data)
      if data.has_more and #collected < 1000 then
        more(data.cursor)
      else finish() end
    end)
end

----------------------------------------------------------------------
-- Descarga
----------------------------------------------------------------------
-- Nombre destino seguro para save={to="files"} y ctx.files:
-- sin rutas, sin caracteres de control ni <>:"/\|?*, acentos
-- transliterados, espacios colapsados y base recortada a 80
-- caracteres conservando la extension. El nombre visible en
-- la lista sigue siendo el original de Dropbox.
local ACCENTS = {
  ["á"]="a", ["à"]="a", ["ä"]="a", ["â"]="a",
  ["é"]="e", ["è"]="e", ["ë"]="e", ["ê"]="e",
  ["í"]="i", ["ì"]="i", ["ï"]="i", ["î"]="i",
  ["ó"]="o", ["ò"]="o", ["ö"]="o", ["ô"]="o",
  ["ú"]="u", ["ù"]="u", ["ü"]="u", ["û"]="u",
  ["ñ"]="n", ["ç"]="c",
  ["Á"]="A", ["À"]="A", ["Ä"]="A", ["Â"]="A",
  ["É"]="E", ["È"]="E", ["Ë"]="E", ["Ê"]="E",
  ["Í"]="I", ["Ì"]="I", ["Ï"]="I", ["Î"]="I",
  ["Ó"]="O", ["Ò"]="O", ["Ö"]="O", ["Ô"]="O",
  ["Ú"]="U", ["Ù"]="U", ["Ü"]="U", ["Û"]="U",
  ["Ñ"]="N", ["Ç"]="C",
}
local function safe_name(name)
  local s = tostring(name or ""):gsub(".*[/\\]", "")
  for k, v in pairs(ACCENTS) do s = s:gsub(k, v) end
  s = s:gsub("[%z\1-\31\127]", " ")
  s = s:gsub('[<>:"/\\|%?%*]', "_")
  s = s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  local base, ext = s:match("^(.*)(%.[%w]+)$")
  if not base then base, ext = s, "" end
  base = base:gsub("^[%.%s]+", ""):gsub("[%.%s]+$", "")
  if #base > 80 then
    base = base:sub(1, 80):gsub("[%.%s]+$", "")
  end
  if base == "" then base = "libro" end
  return base .. ext:lower()
end
-- Carpeta destino por defecto: AppFiles/dropboxink/, que es
-- la raiz de ctx.files. No hay seleccion del usuario: la app
-- la verifica/crea antes de descargar escribiendo un marcador
-- (escribir en ctx.files crea la carpeta si faltaba) y la
-- muestra en pantalla. Si ni eso se puede, error claro en
-- el paso carpeta destino, nunca un Wi-Fi generico.
local DEST_DIR = "AppFiles/dropboxink/"
local public_folder -- forward
local function ensure_dest(ctx, dest)
  dest = dest or X.download_dest
  if ensure_code_file then ensure_code_file(ctx) end
  if dest.store ~= "appfiles" then
    -- La descarga aterriza en AppFiles y luego se copia a la
    -- carpeta publica elegida; verificar ambas.
    local folder = public_folder(ctx,
      dest.store == "downloads" and "Downloads" or "Public")
    if not folder then dest_ok = false return false end
  end
  if dest.store == "appfiles" and dest.path ~= "" then
    X.remember_local(ctx, dest.path) end
  local marker = (dest.store == "appfiles"
      and dest.path ~= "" and (dest.path .. "/") or "")
    .. "destino.txt"
  local wok = pcall(function()
    ctx.files:write(marker,
      "Dropboxink descarga aqui / downloads here:\n"
      .. X.dest_label(dest) .. "\n") end)
  local exists = false
  pcall(function() exists = ctx.files:exists(marker) end)
  dest_ok = wok and exists and true or false
  return dest_ok
end
X.dest_file_path = function(dest, file_name)
  if dest and dest.path and dest.path ~= "" then
    return dest.path .. "/" .. file_name end
  return file_name
end
X.dest_exists = function(ctx, dest, file_name)
  dest = dest or X.download_dest
  local found = false
  if dest.store == "appfiles" then
    pcall(function()
      found = ctx.files:exists(X.dest_file_path(dest, file_name))
    end)
  else
    local folder = public_folder(ctx,
      dest.store == "downloads" and "Downloads" or "Public")
    if folder then pcall(function()
      found = folder:exists("Dropboxink/"
        .. X.dest_file_path(dest, file_name)) end) end
  end
  return found and true or false
end
-- API 2.31+ puede exponer carpetas publicas con permiso
-- folders. El manifest sigue en 2.18 para no dejar fuera el
-- firmware actual: se prueba en runtime y, si el host no lo
-- expone o el permiso lo bloquea, se queda en AppFiles.
public_folder = function(ctx, name)
  if X.fake_public and X.fake_public[name] then
    return X.fake_public[name] end
  if not ctx.files or not ctx.files.folder then return nil end
  local ok, folder = pcall(function()
    return ctx.files:folder(name) end)
  if not ok or not folder then return nil end
  local has_write = false
  pcall(function()
    has_write = folder.write ~= nil and folder.append ~= nil
      and folder.exists ~= nil end)
  return has_write and folder or nil
end
-- Si Downloads/Public no estan expuestos por el firmware
-- (manifest 2.18), nunca callejón: se cae a AppFiles.
X.resolve_dest = function(ctx, dest)
  dest = dest or { store = "appfiles", path = "" }
  if dest.store == "downloads" or dest.store == "public" then
    local folder = public_folder(ctx,
      dest.store == "downloads" and "Downloads" or "Public")
    if not folder then
      return { store = "appfiles", path = "" }, dest.store
    end
  end
  return { store = dest.store or "appfiles",
           path = dest.path or "" }, nil
end
local function public_label(dest)
  if type(dest) == "table" then return X.dest_label(dest) end
  if dest == "downloads" then return "Downloads/Dropboxink/" end
  if dest == "public" then return "Public/Dropboxink/" end
  return DEST_DIR
end
local function copy_to_public(ctx, dest, file_name, src_name)
  local store = type(dest) == "table" and dest.store or dest
  local folder_name = store == "downloads" and "Downloads"
    or store == "public" and "Public" or nil
  if not folder_name then return false end
  local folder = public_folder(ctx, folder_name)
  if not folder then return false end
  src_name = src_name or file_name
  local target = "Dropboxink/"
    .. (type(dest) == "table"
      and X.dest_file_path(dest, file_name) or file_name)
  local size = 0
  pcall(function() size = tonumber(ctx.files:size(src_name)) or 0 end)
  local pos, first = 0, true
  if size == 0 then
    local ok = pcall(function() folder:write(target, "") end)
    return ok
  end
  while pos < size do
    local parts, got = {}, 0
    while got < RANGE_CHUNK and pos + got < size do
      local ok, chunk = pcall(function()
        return ctx.files:read(src_name, pos + got, READ_CHUNK)
      end)
      if not ok or type(chunk) ~= "string" or chunk == "" then
        return false end
      parts[#parts + 1] = chunk
      got = got + #chunk
    end
    local data = table.concat(parts)
    local ok = pcall(function()
      if first then folder:write(target, data)
      else folder:append(target, data) end
    end)
    if not ok then return false end
    first, pos = false, pos + got
  end
  local copied = nil
  pcall(function() copied = tonumber(folder:size(target)) end)
  return copied == nil or copied == size
end
local function find_library_book(ctx, book)
  if not book or not is_readable(book.name) then return nil end
  local reader = ctx.reader
  if not reader then return nil end
  local lists = {}
  for _, key in ipairs({ "all_books", "library", "books" }) do
    local ok, value = pcall(function()
      local v = reader[key]
      if type(v) == "function" then return v(reader) end
      return v end)
    if ok and type(value) == "table" then lists[#lists + 1] = value end
  end
  local wanted = safe_name(book.name):lower()
  local base = wanted:gsub("%.[%w]+$", "")
  for _, list in ipairs(lists) do
    for _, item in ipairs(list) do
      if type(item) == "table" and item.id then
        local hay = table.concat({
          tostring(item.name or ""), tostring(item.title or ""),
          tostring(item.path or ""), tostring(item.file or "") },
          " "):lower()
        if hay:find(wanted, 1, true)
           or hay:find(base, 1, true) then
          return item.id end
      end
    end
  end
  return nil
end
local function download(ctx, book, on_done, opts)
  opts = opts or {}
  X.dl_book = book
  local dest = opts.dest_obj
    or (opts.public_dest and { store = opts.public_dest, path = "" })
    or X.download_dest
  local fellback
  dest, fellback = X.resolve_dest(ctx, dest)
  if fellback then X.dl_fallback = fellback end
  X.dl_dest_obj = dest
  local file_name = safe_name(book.name)
  dl_name = dest.store == "appfiles"
    and X.dest_file_path(dest, file_name) or file_name
  X.dl_dest_label, X.dl_public_ok, X.dl_open_id =
    X.dest_label(dest), false, nil
  dl_cancelled = false
  if not ensure_dest(ctx, dest) then
    if on_done then return on_done(false) end
    return show_error(ctx, "Error del lector",
      "No pude crear la carpeta destino",
      function() download(ctx, book) end,
      { tr("Paso: carpeta destino"), X.dest_label(dest) })
  end
  dl_size, dl_got = book.size or 0, 0
  show_busy(ctx, "Descargando...")
  local function poll()
    if screen ~= "busy" or busy_msg ~= "Descargando..." then
      return
    end
    local ok, n = pcall(function()
      return ctx.files:size(dl_name) end)
    if ok and tonumber(n) and (book.size or 0) <= DIRECT_MAX then
      dl_got = tonumber(n)
      ctx:invalidate()
    end
    if ctx.after then ctx:after(600, poll) end
  end
  if ctx.after then ctx:after(600, poll) end
  local function fail(step, title, msg, detail)
    pcall(function() ctx.files:remove(dl_name) end)
    pcall(function() ctx.files:remove("parte-dropbox.tmp") end)
    if on_done then return on_done(false) end
    detail = detail or {}
    table.insert(detail, 1, tr(step))
    return show_error(ctx, title or "Error de Dropbox",
      msg or "Inténtalo de nuevo en un momento",
      function() download(ctx, book) end, detail)
  end
  local function finish_ok()
    pcall(function() ctx.files:remove("parte-dropbox.tmp") end)
    local ok, n = pcall(function()
      return ctx.files:size(dl_name) end)
    dl_got = (ok and tonumber(n)) or dl_size
    -- Destino publico elegido: copiar desde el aterrizaje en
    -- AppFiles. Sin eleccion publica y en Automatico se sigue
    -- intentando Downloads/Public para la biblioteca.
    if dest.store ~= "appfiles" then
      X.dl_public_ok = copy_to_public(ctx, dest, file_name, dl_name)
      if not X.dl_public_ok and on_done then
        return on_done(false)
      end
    elseif X.dest_pref == "auto" and not opts.dest_obj then
      if copy_to_public(ctx, "downloads", file_name, dl_name) then
        X.dl_public_ok, X.dl_dest_label = true,
          public_label("downloads")
      elseif copy_to_public(ctx, "public", file_name, dl_name) then
        X.dl_public_ok, X.dl_dest_label = true, public_label("public")
      end
    end
    X.dl_open_id = find_library_book(ctx, book)
    if on_done then return on_done(true) end
    screen = "done"
    refresh(ctx)
  end
  api_call(ctx, "/files/get_temporary_link",
    { path = book.id or book.path },
    function(data, title, msg, detail)
      if not data or not data.link then
        return fail("Paso: enlace temporal", title, msg, detail)
      end
      if (book.size or 0) <= DIRECT_MAX then
        dl_job = http(ctx, {
          url = data.link, method = "GET",
          save = { to = "files", name = dl_name },
          timeout_ms = 60000,
        }, function(_, resp)
          dl_job = nil
          if dl_cancelled then return end
          local t2, m2, d2 = resp_error(ctx, resp)
          if t2 or resp.saved == false then
            if resp.saved == false and not d2 then
              d2 = { "save failed" }
            end
            return fail("Paso: descarga", t2, m2, d2)
          end
          finish_ok()
        end)
        return
      end
      -- Grande: rangos de 256 KiB a un temporal y append al
      -- destino en lecturas de 64 KiB (limites del host).
      -- Cada rango tiene su propio timeout de 60000.
      pcall(function() ctx.files:remove(dl_name) end)
      pcall(function() ctx.files:write(dl_name, "") end)
      local offset = 0
      local function next_range()
        if dl_cancelled then return end
        if offset >= (book.size or 0) then
          return finish_ok()
        end
        local last = math.min(offset + RANGE_CHUNK,
          book.size or 0) - 1
        dl_job = http(ctx, {
          url = data.link, method = "GET",
          headers = { ["Range"] = string.format(
            "bytes=%d-%d", offset, last) },
          save = { to = "files", name = "parte-dropbox.tmp" },
          timeout_ms = 60000,
        }, function(_, resp)
          dl_job = nil
          if dl_cancelled then return end
          local t2, m2, d2 = resp_error(ctx, resp)
          if t2 or resp.saved == false then
            return fail("Paso: descarga", t2, m2, d2)
          end
          local ok, part_size = pcall(function()
            return ctx.files:size("parte-dropbox.tmp") end)
          part_size = (ok and tonumber(part_size)) or 0
          if part_size <= 0 then
            return fail("Paso: descarga", "Archivo muy grande",
              "El archivo es demasiado grande para el lector",
              { "limit_exceeded" })
          end
          local pos = 0
          while pos < part_size do
            local rok, chunk = pcall(function()
              return ctx.files:read("parte-dropbox.tmp",
                pos, READ_CHUNK) end)
            if not rok or type(chunk) ~= "string"
               or chunk == "" then
              return fail("Paso: descarga", "Error del lector",
                "La app formó mal la petición",
                { "read part" })
            end
            local aok = pcall(function()
              ctx.files:append(dl_name, chunk) end)
            if not aok then
              return fail("Paso: descarga", "Error del lector",
                "La app formó mal la petición",
                { "append" })
            end
            pos = pos + #chunk
          end
          offset = offset + part_size
          dl_got = offset
          ctx:invalidate()
          if part_size < (last - (offset - part_size) + 1)
             and offset < (book.size or 0) then
            return finish_ok() -- EOF antes de lo anunciado
          end
          next_range()
        end)
      end
      next_range()
    end)
end

local proceed_download
proceed_download = function(ctx, book)
  if (book.size or 0) > DIRECT_MAX then
    confirm_kind = "large"
    confirm_title = "Archivo muy grande"
    confirm_lines = { book.name, human_size(book.size),
      tr("Se descargará por partes; puede tardar"),
      tr("Destino") .. ": " .. X.dest_label(X.download_dest) }
    confirm_yes = "Descargar por partes"
    screen = "confirm"
    refresh(ctx)
    return
  end
  local exists = X.dest_exists(ctx, X.download_dest,
    safe_name(book.name))
  if exists then
    confirm_kind = "overwrite_dl"
    confirm_title = "Ya existe en el lector"
    confirm_lines = { book.name, tr("¿Sobrescribirlo?"),
      tr("Destino") .. ": " .. X.dest_label(X.download_dest) }
    confirm_yes = "Sobrescribir"
    screen = "confirm"
    refresh(ctx)
  else
    download(ctx, book)
  end
end

----------------------------------------------------------------------
-- Conversion gratuita PDF/CBZ -> EPUB con CloudConvert.
-- Verificado 2026-12-30 en la API oficial
-- GET /v2/operations: pdf->epub y cbz->epub, motor calibre,
-- 1 credito base. Plan gratis: 10 creditos/dia, sin tarjeta,
-- max 1 GB y 5 min. Job async import/url (enlace temporal
-- de Dropbox) -> convert -> export/url, polling corto.
-- La clave la teclea Yeudiel (scopes minimos task.read +
-- task.write), se guarda ofuscada solo en este lector y
-- nunca va en el paquete.
----------------------------------------------------------------------
X.cc_key = function(ctx)
  local ok, raw = pcall(function()
    return ctx.storage:read("cloudconvert.txt") end)
  if ok and type(raw) == "string" and raw ~= "" then
    return unscramble(raw) end
  return nil
end
-- Clave gigante: mismo patron que el codigo de Dropbox.
-- Archivo fijo en AppFiles/dropboxink/, plantilla creada por
-- la app, parser ignora comentarios, al guardarla ofuscada
-- local se borra del archivo dejando la plantilla limpia.
X.CC_KEY_FILE = "clave-cloudconvert.txt"
X.CC_KEY_PATH = "AppFiles/dropboxink/" .. X.CC_KEY_FILE
X.CC_KEY_MARKER = "DROPBOXINK-PEGA-TU-CLAVE-AQUI"
X.CC_KEY_TEMPLATE = table.concat({
  "# Dropboxink / CloudConvert",
  "# 1. cloudconvert.com: cuenta gratis (10 creditos/dia)",
  "# 2. Dashboard, Authorization, API Keys, Create",
  "# 3. Scopes: task.read + task.write",
  "# 4. Formato valido, elige UNA opcion:",
  "#    A) Borra todo y deja SOLO la clave en una linea.",
  "#    B) Deja estas instrucciones con # y pega la clave",
  "#       completa en una linea nueva debajo.",
  "# La clave puede ser muy larga: no la cortes.",
  "# Sin comillas y sin la palabra Bearer.",
  "# Valid: key alone on one line, or these # instructions",
  "# with the complete key on a new line below. Do not",
  "# shorten a long key; no quotes or Bearer word needed.",
  "# The app deletes it from this file after saving it.",
  "# " .. X.CC_KEY_MARKER,
  "",
}, "\n")
-- Parser tolerante para claves/JWT muy largos. No hay tope
-- practico de longitud: v0.5.5 rechazaba >500 caracteres y
-- el teclado cortaba a 300, causa del error en hardware.
-- Acepta solo-clave, plantilla+clave, BOM, CRLF, espacios,
-- comillas, Bearer/etiqueta opcional y clave partida en
-- lineas contiguas. Elige el candidato valido mas largo;
-- si hay dos JWT distintos, avisa en vez de adivinar.
X.cc_parse_key = function(text)
  if type(text) ~= "string" then return nil, "empty" end
  text = text:gsub("^\239\187\191", "")
    :gsub("\239\187\191", ""):gsub("\r\n", "\n")
    :gsub("\r", "\n")
  local candidates, seen = {}, {}
  local saw_template, saw_text = false, false
  local saw_weird, saw_short = false, false
  local function clean(v)
    v = v:gsub("^%s+", ""):gsub("%s+$", "")
    v = v:gsub("^[%[%(%{<'\"]+", "")
      :gsub("[%]%)%}>,'\";]+$", "")
    return v
  end
  local function add(v)
    v = clean(v or ""):gsub("%s+", "")
    v = clean(v)
    if v == "" or v:find(X.CC_KEY_MARKER, 1, true) then
      return end
    if #v < 20 then saw_short = true return end
    if not v:match("^[%w%-%._~%+/=]+$") then
      saw_weird = true return end
    -- Una clave real mezcla letras y digitos o es JWT;
    -- esto evita tomar nombres de archivo/instrucciones.
    local jwt = v:match("^[%w%-_]+%.[%w%-_]+%.[%w%-_]+$")
    if not jwt and not (v:find("%a") and v:find("%d")) then
      return end
    if not seen[v] then
      seen[v] = true
      candidates[#candidates + 1] = v
    end
  end
  local run = {}
  local function flush_run()
    if #run > 1 then add(table.concat(run)) end
    run = {}
  end
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local raw = clean(line)
    if raw:find(X.CC_KEY_MARKER, 1, true) then
      saw_template = true flush_run()
    elseif raw == "" then
      flush_run()
    elseif raw:sub(1, 1) == "#" or raw:sub(1, 2) == "//" then
      saw_template = true flush_run()
    else
      saw_text = true
      local v = raw
      -- Etiquetas frecuentes al copiar de un panel/JSON.
      v = v:gsub("^[Aa]uthorization%s*:%s*", "")
      v = v:gsub("^[Bb]earer%s+", "")
      v = v:gsub("^[\"']?[Aa][Pp][Ii][_%- ]?[Kk]ey[\"']?%s*[:=]%s*", "")
      v = v:gsub("^[\"']?[Kk]ey[\"']?%s*[:=]%s*", "")
      v = v:gsub("^[\"']?[Tt]oken[\"']?%s*[:=]%s*", "")
      v = v:gsub("^[\"']?[Cc]lave[\"']?%s*[:=]%s*", "")
      v = clean(v)
      local pure = v:gsub("%s+", "")
      if pure:match("^[%w%-%._~%+/=]+$") and #pure >= 8 then
        local complete = #pure > 120 or pure:match(
          "^[%w%-_]+%.[%w%-_]+%.[%w%-_]+$")
        if complete then flush_run() else
          run[#run + 1] = pure end
        add(pure)
      else
        flush_run()
        if v:find("[^%w%s%-%._~%+/=:'\",;]") then
          saw_weird = true end
        -- Rescata el token mas largo dentro de una linea
        -- con texto, sin confundir palabras de instrucciones.
        for token in v:gmatch("[%w%-%._~%+/=]+") do
          if #token >= 40 then add(token) end
        end
        if #pure < 20 then saw_short = true end
      end
    end
  end
  flush_run()
  -- Si un candidato contiene a otro (clave partida y sus
  -- pedazos), conserva solo el completo/mas largo.
  local kept = {}
  for _, v in ipairs(candidates) do
    local contained = false
    for _, other in ipairs(candidates) do
      if other ~= v and #other > #v
          and other:find(v, 1, true) then
        contained = true break end
    end
    if not contained then kept[#kept + 1] = v end
  end
  table.sort(kept, function(a, b) return #a > #b end)
  if #kept == 0 then
    if saw_template and not saw_text then
      return nil, "template" end
    if saw_weird then return nil, "invalid" end
    if saw_short or saw_text then return nil, "short" end
    return nil, "empty"
  end
  -- Dos JWT distintos no se resuelven por longitud.
  local jwts = 0
  for _, v in ipairs(kept) do
    if v:match("^[%w%-_]+%.[%w%-_]+%.[%w%-_]+$") then
      jwts = jwts + 1 end
  end
  if jwts > 1 then return nil, "multiple" end
  return kept[1]
end
X.ensure_cc_key_file = function(ctx, force_template)
  local ok, text = pcall(function()
    return ctx.files:read(X.CC_KEY_FILE) end)
  if ok and type(text) == "string" then
    if X.cc_parse_key(text) then return false end
    if not force_template then return false end
  end
  return pcall(function()
    ctx.files:write(X.CC_KEY_FILE, X.CC_KEY_TEMPLATE) end)
end
X.read_cc_key_file = function(ctx, book)
  local ok, text = pcall(function()
    return ctx.files:read(X.CC_KEY_FILE) end)
  if ok and type(text) == "string" then
    local key, state = X.cc_parse_key(text)
    if key then
      pcall(function()
        ctx.storage:write("cloudconvert.txt", scramble(key)) end)
      -- Borrar la clave del archivo: plantilla limpia.
      pcall(function()
        ctx.files:write(X.CC_KEY_FILE, X.CC_KEY_TEMPLATE) end)
      return X.ask_convert_cc(ctx, book)
    else
      local found = "Encontré: ninguna clave"
      if state == "template" then
        found = "Encontré: solo la plantilla"
      elseif state == "multiple" then
        found = "Encontré: varias claves posibles"
      elseif state == "invalid" then
        found = "Encontré: texto con caracteres raros"
      elseif state == "short" then
        found = "Encontré: texto demasiado corto"
      end
      return show_error(ctx, "Clave no válida en el archivo",
        "Pega tu clave en el archivo",
        function() X.read_cc_key_file(ctx, book) end,
        { tr(found), X.CC_KEY_PATH,
          tr("Formato: solo la clave en una línea"),
          tr("o instrucciones con # y clave debajo"),
          tr("Sin comillas ni la palabra Bearer") })
    end
  end
  X.ensure_cc_key_file(ctx)
  show_error(ctx, "Ya creé el archivo para ti",
    "Pega tu clave en el archivo",
    function() X.read_cc_key_file(ctx, book) end,
    { X.CC_KEY_PATH })
end
X.cc_error = function(ctx, resp)
  local st = resp and tonumber(resp.status) or 0
  if st >= 200 and st < 300 and resp.ok ~= false then
    return nil end
  local detail = { "HTTP " .. st }
  local data = decode_json(ctx, resp and resp.body)
  local msg = data and (data.message
    or (type(data.error) == "table" and data.error.message)
    or data.error)
  if msg then detail[#detail + 1] = tostring(msg):sub(1, 110)
  elseif resp and resp.err then
    detail[#detail + 1] = tostring(resp.err):sub(1, 110) end
  return detail, st
end
X.cc_call = function(ctx, key, method, url, body, cb)
  local headers = { ["Authorization"] = "Bearer " .. key }
  if body then headers["Content-Type"] = "application/json" end
  http(ctx, { url = url, method = method, headers = headers,
    body = body and ctx.json:encode(body) or nil,
    timeout_ms = 60000 }, function(_, resp)
    local detail, st = X.cc_error(ctx, resp)
    if detail then return cb(nil, detail, st) end
    cb(decode_json(ctx, resp.body) or {})
  end)
end
X.cc_cancelled = false
X.cc_downloading = false
X.cc_job_id, X.cc_offset = nil, 0
-- Job persistido: si la descarga del EPUB falla, se reanuda
-- el MISMO job (re-poll + rangos), sin reconvertir ni gastar
-- otro credito. No se guarda la URL firmada: caduca; se
-- vuelve a pedir con GET /jobs/{id}.
X.cc_save_job = function(ctx, book, job_id, offset, size,
    epub_name, dest)
  X.cc_job_id, X.cc_offset = job_id, offset or 0
  local data = { job_id = job_id, offset = offset or 0,
    size = size or 0, epub_name = epub_name,
    created = now_sec(ctx),
    book = { name = book.name, id = book.id,
      path = book.path, size = book.size },
    dest = dest or X.cc_sync_dest or X.download_dest }
  pcall(function() ctx.storage:write("cloudconvert-job.txt",
    ctx.json:encode(data)) end)
end
X.cc_load_job = function(ctx)
  local ok, text = pcall(function()
    return ctx.storage:read("cloudconvert-job.txt") end)
  if not ok or type(text) ~= "string" or text == "" then
    return nil end
  local data = decode_json(ctx, text)
  if type(data) ~= "table" or not data.job_id
      or type(data.book) ~= "table" or not data.book.name then
    return nil end
  X.cc_job_id = data.job_id
  X.cc_offset = tonumber(data.offset) or 0
  return data
end
X.cc_clear_job = function(ctx)
  X.cc_job_id, X.cc_offset = nil, 0
  pcall(function()
    ctx.storage:remove("cloudconvert-job.txt") end)
end
X.cc_same_book = function(a, b)
  if not a or not b then return false end
  if a.id and b.id then return a.id == b.id end
  if a.path and b.path then return a.path == b.path end
  return a.name == b.name
    and (tonumber(a.size) or 0) == (tonumber(b.size) or 0)
end
-- Pendientes de conversion persistentes: si Yeudiel deja
-- PDF/CBZ sin convertir en una sync, falta la clave o se
-- acaban los creditos del dia, quedan guardados (sin bajar
-- el original) y la siguiente sync/conversion los retoma.
-- No se guarda ningun secreto: solo nombre/id/ruta/tamano,
-- carpeta sync, destino local y motivo.
X.cc_pending_key = function(item)
  if item.id then return "id:" .. tostring(item.id) end
  if item.path then return "path:" .. tostring(item.path) end
  return "name:" .. tostring(item.name or "")
    .. ":" .. tostring(item.size or 0)
end
X.cc_pending_cache = function(list)
  local names = {}
  for _, item in ipairs(list or {}) do
    names[#names + 1] = item.name end
  X.sync_pending_count = #names
  X.sync_pending_names = table.concat(names, ",")
end
X.cc_pending_load = function(ctx)
  local ok, text = pcall(function()
    return ctx.storage:read("sync-convert-pending.txt") end)
  local list = {}
  if ok and type(text) == "string" and text ~= "" then
    local data = decode_json(ctx, text)
    if type(data) == "table" then
      for _, item in ipairs(data) do
        if type(item) == "table" and item.name then
          list[#list + 1] = item end
      end
    end
  end
  X.cc_pending_cache(list)
  return list
end
X.cc_pending_save = function(ctx, list)
  X.cc_pending_cache(list)
  if #list == 0 then
    pcall(function()
      ctx.storage:remove("sync-convert-pending.txt") end)
  else
    pcall(function() ctx.storage:write(
      "sync-convert-pending.txt", ctx.json:encode(list)) end)
  end
  return list
end
X.cc_pending_add = function(ctx, book, dest, reason, folder)
  if not book or not book.name then return end
  local list = X.cc_pending_load(ctx)
  local key = X.cc_pending_key(book)
  local entry = { name = book.name, id = book.id,
    path = book.path, size = book.size or 0,
    folder = folder or (book.path
      and book.path:match("^(.*)/[^/]+$") or ""),
    dest = dest or X.cc_sync_dest or X.download_dest,
    reason = reason or "pending" }
  for i, item in ipairs(list) do
    if X.cc_pending_key(item) == key then
      list[i] = entry
      return X.cc_pending_save(ctx, list) end
  end
  list[#list + 1] = entry
  return X.cc_pending_save(ctx, list)
end
X.cc_pending_remove = function(ctx, book)
  if not book then return end
  local list, key = X.cc_pending_load(ctx),
    X.cc_pending_key(book)
  local out = {}
  for _, item in ipairs(list) do
    if X.cc_pending_key(item) ~= key then
      out[#out + 1] = item end
  end
  if #out ~= #list then X.cc_pending_save(ctx, out) end
end
-- stage: create|poll|export|download|recover|auth.
-- HTTP 200 con timeout del host NO es error de clave: la
-- clave solo se culpa con 401/403.
X.cc_fail = function(ctx, book, detail, st, stage, retry)
  X.cc_downloading = false
  if X.cc_sync_cb then
    local cb = X.cc_sync_cb X.cc_sync_cb = nil
    return cb(false, detail, st, stage) end
  local title, msg = "Error de CloudConvert",
    "Inténtalo de nuevo en un momento"
  detail = detail or {}
  if st == 402 or st == 429 then
    msg = "Cuota gratis agotada hoy"
    -- Queda pendiente persistente: reanudar despues sin
    -- repetir lo ya hecho ni bajar el original.
    X.cc_pending_add(ctx, book, X.download_dest, "quota")
    detail[#detail + 1] = tr("Gratis: 10 créditos/día")
    detail[#detail + 1] = tr("Queda pendiente para reanudar")
    detail[#detail + 1] = tr("Vuelve mañana o revisa tu cuenta")
  elseif st == 401 or st == 403 then
    msg = "Revisa tu clave y scopes"
  elseif stage == "download" then
    title = "Error al descargar el EPUB"
    msg = "La conversión terminó; reintenta la descarga"
    table.insert(detail, 1,
      tr("Paso: descarga del EPUB convertido"))
    detail[#detail + 1] = tr("No se gastará otro crédito")
  elseif stage == "poll" then
    msg = "La conversión terminó; reintenta la descarga"
    table.insert(detail, 1,
      tr("Paso: consultar la conversión"))
    detail[#detail + 1] = tr("No se gastará otro crédito")
  elseif stage == "export" then
    msg = "La conversión terminó; reintenta la descarga"
    table.insert(detail, 1, tr("Paso: exportar el EPUB"))
    detail[#detail + 1] = tr("No se gastará otro crédito")
  elseif stage == "recover" then
    table.insert(detail, 1,
      tr("Paso: buscar conversión anterior"))
  elseif stage == "create" then
    table.insert(detail, 1, tr("Paso: crear la conversión"))
  end
  return show_error(ctx, title, msg,
    retry or function() X.ask_convert_cc(ctx, book) end,
    detail)
end
X.cc_epub_name = function(book)
  local name = safe_name(book.name)
    :gsub("%.[Pp][Dd][Ff]$", ".epub")
    :gsub("%.[Cc][Bb][Zz]$", ".epub")
  if name == safe_name(book.name) then name = name .. ".epub" end
  return name
end
X.cc_tag = function(ctx, book)
  local seed = table.concat({ tostring(book.id or ""),
    tostring(book.path or ""), tostring(book.name or ""),
    tostring(book.size or 0) }, "|")
  local ok, digest = pcall(function()
    return ctx.hash:sha256(seed) end)
  if ok and digest then
    return "dropboxink-" .. b64url(ctx, digest):sub(1, 32) end
  return "dropboxink-" .. safe_name(book.name):sub(1, 40)
end
-- Descarga SIEMPRE por rangos de 256 KiB, tambien EPUB
-- pequenos: en hardware v0.5.6 la descarga directa de un
-- solo bloque dio HTTP 200 + timeout del host tras convertir
-- y gastar el credito. Cada rango: timeout 60000 (maximo del
-- host), hasta 4 intentos; si el enlace exportado caduco
-- (401/403/404/410) o falla repetido, se re-pide con
-- GET /jobs/{id} y se sigue en el mismo offset. El progreso
-- se persiste tras cada rango.
X.cc_download_epub = function(ctx, book, file, job_id, state)
  local url = file and file.url
  local size = tonumber(file and file.size)
    or tonumber(state and state.size) or 0
  local epub_name = (state and state.epub_name)
    or X.cc_epub_name(book)
  local dest = X.resolve_dest(ctx,
    (state and state.dest) or X.cc_sync_dest
    or X.download_dest)
  if not url then
    return X.cc_fail(ctx, book, { "sin EPUB en la salida" },
      nil, "export",
      function() X.cc_resume(ctx, book) end) end
  dl_name, dl_size = epub_name, size
  X.dl_book = { name = epub_name, readable = true, app = false }
  X.dl_dest_label = X.dest_label(dest)
  X.dl_public_ok, X.dl_open_id = false, nil
  if not ensure_dest(ctx, dest) then
    return X.cc_fail(ctx, book,
      { tr("Paso: carpeta destino") }, nil, "download",
      function() X.cc_resume(ctx, book) end)
  end
  -- Reanudar: el parcial en AppFiles manda si es coherente.
  local offset = tonumber(state and state.offset) or 0
  local ok_sz, have = pcall(function()
    return ctx.files:size(epub_name) end)
  have = (ok_sz and tonumber(have)) or nil
  -- Solo un offset guardado >0 reanuda. Con offset 0 un
  -- EPUB anterior completo NO es un parcial: se trunca y
  -- se descarga de verdad (fallo cazado en pruebas v0.5.7).
  if offset > 0 and (not have or have < offset
      or (size > 0 and have > size)) then
    offset = 0
  elseif offset > 0 and have and have > offset
      and (size == 0 or have <= size) then
    offset = have
  end
  if offset == 0 then
    pcall(function() ctx.files:remove(epub_name) end)
    pcall(function() ctx.files:write(epub_name, "") end)
  end
  dl_got = offset
  X.cc_downloading = true
  X.cc_save_job(ctx, book, job_id, offset, size, epub_name,
    dest)
  show_busy(ctx, "Descargando...")
  local refreshes = 0
  local function finish()
    X.cc_downloading = false
    pcall(function()
      ctx.files:remove("parte-dropbox.tmp") end)
    if dest.store ~= "appfiles" then
      X.dl_public_ok = copy_to_public(ctx, dest,
        epub_name, epub_name)
    end
    X.cc_clear_job(ctx)
    X.cc_pending_remove(ctx, book)
    if X.cc_sync_cb then
      local cb = X.cc_sync_cb X.cc_sync_cb = nil
      X.cc_sync_dest = nil
      return cb(true, epub_name) end
    screen = "done"
    refresh(ctx)
  end
  local function fail(detail, st)
    X.cc_save_job(ctx, book, job_id, offset, size,
      epub_name, dest)
    return X.cc_fail(ctx, book, detail, st, "download",
      function() X.cc_resume(ctx, book) end)
  end
  local next_range
  local function refresh_url(detail, st)
    -- Re-pedir export/url del mismo job: enlace nuevo sin
    -- reconvertir. Tope para no ciclar si el host falla.
    refreshes = refreshes + 1
    if refreshes > 3 or not job_id then
      return fail(detail, st) end
    local key = X.cc_key(ctx)
    if not key then return fail(detail, st) end
    X.cc_call(ctx, key, "GET",
      "https://api.cloudconvert.com/v2/jobs/" .. job_id, nil,
      function(data, d2, st2)
        if X.cc_cancelled then return end
        local job = data and (data.data or data)
        if job and job.status == "finished" then
          for _, task in ipairs(job.tasks or {}) do
            if task.operation == "export/url"
                and task.status == "finished"
                and task.result and task.result.files
                and task.result.files[1]
                and task.result.files[1].url then
              url = task.result.files[1].url
              size = tonumber(task.result.files[1].size)
                or size
              dl_size = size
              return next_range(1)
            end
          end
        end
        return fail(d2 or detail, st2 or st)
      end)
  end
  next_range = function(attempt)
    attempt = attempt or 1
    if X.cc_cancelled then
      X.cc_downloading = false return end
    if size > 0 and offset >= size then return finish() end
    local last = offset + RANGE_CHUNK - 1
    if size > 0 then last = math.min(last, size - 1) end
    local expected = last - offset + 1
    dl_job = http(ctx, { url = url, method = "GET",
      headers = { ["Range"] = string.format(
        "bytes=%d-%d", offset, last) },
      save = { to = "files", name = "parte-dropbox.tmp" },
      timeout_ms = 60000 }, function(_, resp)
      dl_job = nil
      if X.cc_cancelled then
        X.cc_downloading = false return end
      local st = tonumber(resp and resp.status) or 0
      -- 416 con offset>0 y tamano desconocido: ya era todo.
      if st == 416 and offset > 0 and size == 0 then
        size, dl_size = offset, offset
        return finish() end
      local detail = nil
      if not resp or resp.ok == false or resp.err
          or resp.saved == false
          or not (st == 200 or st == 206) then
        local d
        d, st = X.cc_error(ctx, resp)
        detail = d or { "save failed" }
        if st == 401 or st == 403 or st == 404
            or st == 410 then
          return refresh_url(detail, st) end
        if attempt < 4 then
          if ctx.after then
            ctx:after(1000 * attempt, function()
              next_range(attempt + 1) end)
          else next_range(attempt + 1) end
          return
        end
        -- Agotados los intentos del rango: un enlace nuevo
        -- del mismo job y a seguir en este offset.
        return refresh_url(detail, st)
      end
      local ok, part = pcall(function()
        return ctx.files:size("parte-dropbox.tmp") end)
      part = (ok and tonumber(part)) or 0
      if part <= 0 then
        if attempt < 4 then
          return next_range(attempt + 1) end
        return refresh_url({ "rango vacio" }, st)
      end
      -- Servidor que ignora Range y manda el archivo entero:
      -- solo se acepta si es exactamente el EPUB completo.
      local whole = false
      if part > expected then
        if offset == 0 and (size == 0 or part == size) then
          whole = true
        else
          return fail({ "rango inesperado" }, st)
        end
      end
      local take = whole and part
        or math.min(part, expected)
      local pos = 0
      while pos < take do
        local rok, chunk = pcall(function()
          return ctx.files:read("parte-dropbox.tmp",
            pos, math.min(READ_CHUNK, take - pos)) end)
        if not rok or type(chunk) ~= "string"
            or chunk == "" then
          return fail({ "read part" }, st) end
        local aok = pcall(function()
          ctx.files:append(epub_name, chunk) end)
        if not aok then return fail({ "append" }, st) end
        pos = pos + #chunk
      end
      offset = offset + take
      dl_got = offset
      if whole then size, dl_size = offset, offset end
      X.cc_save_job(ctx, book, job_id, offset, size,
        epub_name, dest)
      ctx:invalidate()
      if size > 0 and offset >= size then
        return finish() end
      if size == 0 and part < RANGE_CHUNK then
        size, dl_size = offset, offset
        return finish() end
      next_range(1)
    end)
  end
  next_range(1)
end
X.cc_poll = function(ctx, key, book, job_id, tries, state)
  if X.cc_cancelled then return end
  X.cc_save_job(ctx, book, job_id,
    tonumber(state and state.offset) or X.cc_offset or 0,
    tonumber(state and state.size) or 0,
    (state and state.epub_name) or X.cc_epub_name(book),
    (state and state.dest) or X.cc_sync_dest
      or X.download_dest)
  X.cc_call(ctx, key, "GET",
    "https://api.cloudconvert.com/v2/jobs/" .. job_id, nil,
    function(data, detail, st)
      if X.cc_cancelled then return end
      if not data then
        -- Timeout/5xx consultando: reintentar el poll, el
        -- job sigue existiendo y ya se pago.
        if (st == 0 or st >= 500) and tries < 5 then
          if ctx.after then
            ctx:after(3000, function()
              X.cc_poll(ctx, key, book, job_id,
                tries + 1, state) end)
          else
            X.cc_poll(ctx, key, book, job_id,
              tries + 1, state) end
          return
        end
        return X.cc_fail(ctx, book, detail, st, "poll",
          function() X.cc_resume(ctx, book) end) end
      local job = data.data or data
      local status = job.status or ""
      if status == "finished" then
        for _, task in ipairs(job.tasks or {}) do
          if task.operation == "export/url"
              and task.status == "finished"
              and task.result and task.result.files
              and task.result.files[1] then
            return X.cc_download_epub(ctx, book,
              task.result.files[1], job_id, state)
          end
        end
        return X.cc_fail(ctx, book, { "sin export/url" },
          nil, "export",
          function() X.cc_resume(ctx, book) end)
      elseif status == "error" then
        local d = { "job error" }
        for _, task in ipairs(job.tasks or {}) do
          if task.message then
            d[#d + 1] = tostring(task.message):sub(1, 110)
          end
        end
        X.cc_clear_job(ctx)
        return X.cc_fail(ctx, book, d, nil, "create")
      elseif tries > 120 then
        return X.cc_fail(ctx, book, { "10 min" }, nil, "poll",
          function() X.cc_resume(ctx, book) end)
      end
      if ctx.after then
        ctx:after(5000, function()
          X.cc_poll(ctx, key, book, job_id, tries + 1, state)
        end)
      end
    end)
end
-- Reanudar el job guardado: re-poll y descarga por rangos,
-- sin crear job nuevo ni gastar credito.
X.cc_resume = function(ctx, book)
  local key = X.cc_key(ctx)
  if not key then return X.ask_cc_help(ctx, book) end
  local state = X.cc_load_job(ctx)
  if not state then return X.ask_convert_cc(ctx, book) end
  book = book or state.book
  X.cc_cancelled = false
  show_busy(ctx, "Descargando...")
  X.cc_poll(ctx, key, book, state.job_id, 0, state)
end
-- Recuperar la conversion ya pagada si una version anterior
-- no guardo el job id (caso hardware v0.5.6): listar jobs
-- terminados recientes (CloudConvert los borra a las 24 h)
-- y reusar el export del mismo EPUB antes de crear otro.
X.cc_recover = function(ctx, key, book, cb)
  local want = X.cc_epub_name(book):lower()
  local tag = X.cc_tag(ctx, book)
  X.cc_call(ctx, key, "GET",
    "https://api.cloudconvert.com/v2/jobs"
    .. "?filter%5Bstatus%5D=finished"
    .. "&include%5B%5D=tasks&per_page=20", nil,
    function(data, detail, st)
      if not data then return cb(false, detail, st) end
      local best, best_file = nil, nil
      for _, job in ipairs(data.data or {}) do
        if job.status == "finished" and job.id
            and (not job.tag
              or job.tag == tag
              or not tostring(job.tag):find(
                "^dropboxink%-")) then
          for _, task in ipairs(job.tasks or {}) do
            if task.operation == "export/url"
                and task.status == "finished"
                and task.result and task.result.files then
              for _, file in ipairs(task.result.files) do
                if file.url and file.filename
                    and file.filename:lower() == want then
                  if not best
                      or tostring(job.created_at or "")
                        > tostring(best.created_at or "") then
                    best, best_file = job, file
                  end
                end
              end
            end
          end
        end
      end
      if best then return cb(true, best, best_file) end
      cb(false)
    end)
end
X.cc_create = function(ctx, key, book)
  show_busy(ctx, "Convirtiendo con CloudConvert...")
  api_call(ctx, "/files/get_temporary_link",
    { path = book.id or book.path },
    function(data, title, msg, detail)
      if not data or not data.link then
        if X.cc_sync_cb then
          return X.cc_fail(ctx, book, detail) end
        return show_error(ctx, title or "Error de Dropbox",
          msg or "Inténtalo de nuevo en un momento",
          function() X.cc_create(ctx, key, book) end, detail)
      end
      local ext = ext_of(book.name)
      X.cc_call(ctx, key, "POST",
        "https://api.cloudconvert.com/v2/jobs",
        { tag = X.cc_tag(ctx, book), tasks = {
          ["import-file"] = { operation = "import/url",
            url = data.link, filename = safe_name(book.name) },
          ["convert-file"] = { operation = "convert",
            input = "import-file", input_format = ext,
            output_format = "epub" },
          ["export-file"] = { operation = "export/url",
            input = "convert-file" },
        } },
        function(job_data, d2, st)
          if not job_data then
            return X.cc_fail(ctx, book, d2, st, "create") end
          local job = job_data.data or job_data
          if not job.id then
            return X.cc_fail(ctx, book, { "sin job id" },
              nil, "create") end
          -- Persistir ANTES de esperar: desde aqui el credito
          -- ya se gasto y cualquier fallo reanuda este job.
          X.cc_save_job(ctx, book, job.id, 0, 0,
            X.cc_epub_name(book),
            X.cc_sync_dest or X.download_dest)
          X.cc_poll(ctx, key, book, job.id, 0)
        end)
    end)
end
X.cc_run_impl = function(ctx, book)
  local key = X.cc_key(ctx)
  if not key then return X.ask_cc_help(ctx, book) end
  X.cc_cancelled = false
  -- Job guardado de este mismo libro: reanudar, no reconvertir.
  local state = X.cc_load_job(ctx)
  if state and X.cc_same_book(state.book, book) then
    return X.cc_resume(ctx, book) end
  if X.cc_sync_cb then
    return X.cc_create(ctx, key, book) end
  -- Manual sin job guardado: buscar primero una conversion
  -- terminada reciente del mismo EPUB (p. ej. la de v0.5.6
  -- que fallo al descargar) para no gastar otro credito.
  show_busy(ctx, "Convirtiendo con CloudConvert...")
  X.cc_recover(ctx, key, book,
    function(found, job_or_detail, file_or_st)
      if X.cc_cancelled then return end
      if found then
        local job, file = job_or_detail, file_or_st
        X.cc_save_job(ctx, book, job.id, 0,
          tonumber(file.size) or 0, X.cc_epub_name(book),
          X.download_dest)
        show_busy(ctx, "Descargando...")
        return X.cc_download_epub(ctx, book, file, job.id,
          X.cc_load_job(ctx))
      end
      if job_or_detail then
        return X.cc_fail(ctx, book, job_or_detail,
          file_or_st, "recover",
          function() X.cc_run_impl(ctx, book) end)
      end
      X.cc_create(ctx, key, book)
    end)
end
X.ask_cc_key = function(ctx, book)
  local ok, ed = pcall(function()
    return ctx.input:edit({
      rect = { x = 40, y = 60, w = W - 80, h = 48 },
      text = "", multiline = false,
      enter = "done",
      placeholder = tr("Pega tu clave de CloudConvert"),
      on_end = function(_, v, how)
        local parsed = type(v) == "string"
          and X.cc_parse_key(v) or nil
        if how == "enter" and parsed then
          pcall(function()
            ctx.storage:write("cloudconvert.txt",
              scramble(parsed)) end)
          X.ensure_cc_key_file(ctx, true)
          return X.ask_convert_cc(ctx, book)
        end
        screen = "browse" refresh(ctx)
      end,
    })
  end)
  if not ok or not ed then
    show_error(ctx, "El teclado no se pudo abrir",
      "Inténtalo de nuevo en un momento",
      function() screen = "browse" refresh(ctx) end)
  end
end
X.ask_cc_help = function(ctx, book)
  pending_book = book
  X.ensure_cc_key_file(ctx)
  confirm_kind = "cc_help"
  confirm_title = "Clave de CloudConvert"
  confirm_lines = {
    tr("1. cloudconvert.com: cuenta gratis"),
    tr("2. Dashboard, Authorization,"),
    tr("API Keys, Create"),
    tr("3. Scopes: task.read + task.write"),
    tr("4. Pega la clave en el archivo:"),
    X.CC_KEY_PATH,
    tr("Sin tarjeta · 10 créditos/día gratis") }
  confirm_yes = "Leer archivo"
  confirm_no = "Teclear clave"
  screen = "confirm"
  refresh(ctx)
end
X.ask_convert_cc = function(ctx, book)
  pending_book = book
  if not X.cc_key(ctx) then
    return X.ask_cc_help(ctx, book) end
  local state = X.cc_load_job(ctx)
  if state and X.cc_same_book(state.book, book) then
    confirm_kind = "cloudconvert"
    confirm_title = "Reanudar descarga"
    confirm_lines = { book.name,
      tr("Ya hay una conversión guardada"),
      tr("No se gastará otro crédito") }
    confirm_yes = "Reanudar descarga"
    confirm_no = "Cambiar clave"
    screen = "confirm"
    refresh(ctx)
    return
  end
  confirm_kind = "cloudconvert"
  confirm_title = "Convertir con CloudConvert"
  confirm_lines = { book.name,
    tr("Gratis: 10 créditos/día"),
    tr("El archivo se envía a CloudConvert"),
    tr("Clave guardada solo en este lector") }
  confirm_yes = "Convertir a EPUB"
  confirm_no = "Cambiar clave"
  screen = "confirm"
  refresh(ctx)
end
X.cc_run = X.cc_run_impl
X.cc_cancel = function() X.cc_cancelled = true end
X.cc_convert_sync = function(ctx, book, dest, cb)
  X.cc_sync_dest = dest
  X.cc_sync_cb = cb
  X.cc_run_impl(ctx, book)
end

local function ask_download(ctx, book, force_direct)
  pending_book = book
  -- PDF/CBZ: tocar la fila convierte, no baja el original
  -- de forma confusa. Bajarlo directo solo desde el menu
  -- ... con opcion explicita (force_direct).
  if is_convertible(book.name) and not force_direct then
    return X.ask_convert_cc(ctx, book)
  end
  if not book.book and not force_direct then
    return show_error(ctx, "No compatible",
      "La X4 no abre este formato",
      function() screen = "browse" refresh(ctx) end,
      { book.name, human_size(book.size) })
  end
  if (book.size or 0) > MAX_FILE then
    return show_error(ctx, "Archivo muy grande",
      "Supera el límite de la app",
      function() screen = "browse" refresh(ctx) end,
      { book.name, human_size(book.size),
        tr("Descárgalo por USB") })
  end
  if book.app then
    confirm_kind = "download_warn"
    confirm_title = "Instalar app"
    confirm_lines = { book.name, human_size(book.size),
      tr("Ábrelo en Archivos > Todo e instala"),
      tr("Actualiza sin perder sesión ni ajustes"),
      tr("Destino") .. ": " .. X.dest_label(X.download_dest) }
    confirm_yes = "Descargar"
    screen = "confirm"
    refresh(ctx)
    return
  end
  if is_convertible(book.name) then
    -- Solo se llega con force_direct desde el menu ... .
    confirm_kind = "download_warn"
    confirm_title = "Licorice no lo abre directo"
    confirm_lines = { book.name .. " · " .. human_size(book.size),
      tr("Este formato necesita conversión"),
      tr("O usa ... > Convertir con CloudConvert"),
      tr("Destino") .. ": " .. X.dest_label(X.download_dest) }
    confirm_yes = "Descargar igual"
    confirm_no = "Cancelar"
    screen = "confirm"
    refresh(ctx)
    return
  end
  proceed_download(ctx, book)
end


----------------------------------------------------------------------
-- Vista local, subida y sincronizacion
----------------------------------------------------------------------
current_path = function()
  local top = path_stack[#path_stack]
  return top and top.path or ""
end
local function current_name()
  local top = path_stack[#path_stack]
  return top and top.name or tr("Raíz de Dropbox")
end
local function copy_stack(stack)
  local out = {}
  for _, item in ipairs(stack or {}) do
    out[#out + 1] = { path = item.path, name = item.name }
  end
  return out
end
local load_local -- forward
local function snapshot(view)
  return { view = view, stack = copy_stack(path_stack),
    page = page, local_page = local_page,
    local_dest = { store = X.local_dest.store,
      path = X.local_dest.path },
    local_stack = copy_stack(X.local_stack) }
end
push_history = function(view)
  while #X.nav_history > X.nav_index do
    table.remove(X.nav_history) end
  X.nav_history[#X.nav_history + 1] = snapshot(view)
  X.nav_index = #X.nav_history
  if #X.nav_history > 50 then
    table.remove(X.nav_history, 1)
    nav_index = X.nav_index - 1
  end
end
local function restore_history(ctx, delta)
  local target = X.nav_index + delta
  local item = X.nav_history[target]
  if not item then return false end
  X.nav_index = target
  path_stack = copy_stack(item.stack)
  if item.local_dest then X.local_dest = item.local_dest end
  X.local_stack = copy_stack(item.local_stack or {})
  page, local_page = item.page or 1, item.local_page or 1
  if item.view == "local" then
    load_local(ctx, true)
  else
    list_folder(ctx, current_path(), true)
  end
  return true
end
local function go_home(ctx)
  if screen == "local" then
    local_page = 1
    X.local_dest = { store = "appfiles", path = "" }
    X.local_stack = {}
    push_history("local")
    load_local(ctx, true)
  else
    path_stack, page = {}, 1
    push_history("cloud")
    list_folder(ctx, "")
  end
end
local function content_call(ctx, endpoint, arg, body, cb)
  local function send()
    http(ctx, {
      url = CONTENT .. endpoint, method = "POST",
      headers = {
        ["Authorization"] = "Bearer " .. (access_token or ""),
        ["Content-Type"] = "application/octet-stream",
        ["Dropbox-API-Arg"] = ctx.json:encode(arg),
      },
      body = body, timeout_ms = 60000,
    }, function(_, resp)
      local title, msg, detail = resp_error(ctx, resp)
      if title then return cb(nil, title, msg, detail) end
      cb(decode_json(ctx, resp.body) or {})
    end)
  end
  if access_token then send()
  else refresh_access(ctx, function(ok)
    if ok then send()
    else cb(nil, "Sesión vencida",
      "Vuelve a autorizar la app") end
  end) end
end

local function ensure_write(ctx, descriptor, action)
  if has_write() then return action() end
  pending_write_action = descriptor
  attempt_scope = SCOPES
  attempt_return = screen
  screen = "reauth"
  refresh(ctx)
end
execute_pending = function(ctx)
  local a = pending_write_action
  pending_write_action = nil
  if not a then return list_folder(ctx, current_path()) end
  if a.kind == "upload" then
    local item = { name = a.name, size = a.size or 0,
      path = a.path or a.name, store = a.store or "appfiles" }
    pending_local, X.pending_dest = item, a.dest or current_path()
    return do_upload_checked(ctx, item, X.pending_dest)
  elseif a.kind == "op" or a.kind == "create_folder" then
    if X.execute_op_descriptor then
      return X.execute_op_descriptor(ctx, a) end
    return list_folder(ctx, current_path())
  elseif a.kind == "sync" then
    return plan_sync(ctx, a.dest or current_path(),
      a.dest_name or current_name(),
      { store = a.local_store or X.sync_dest.store,
        path = a.local_path or X.sync_dest.path }, a.auto)
  end
  return list_folder(ctx, current_path())
end

-- Archivos internos nunca se listan ni se sincronizan: el
-- de la clave CloudConvert podria contener la clave si el
-- usuario sincroniza antes de leerla.
local LOCAL_SKIP = { [CODE_FILE] = true, ["destino.txt"] = true,
  ["parte-dropbox.tmp"] = true,
  ["clave-cloudconvert.txt"] = true }
X.local_folder_obj = function(ctx, store)
  if store == "downloads" then return public_folder(ctx, "Downloads") end
  if store == "public" then return public_folder(ctx, "Public") end
  return nil
end
X.local_raw_names = function(ctx, dest)
  local out = {}
  if dest.store == "appfiles" then
    local ok, list = pcall(function() return ctx.files:list() end)
    if ok and type(list) == "table" then
      for _, it in ipairs(list) do
        local name = type(it) == "table" and (it.name or it.path) or it
        if type(name) == "string" then
          out[#out + 1] = { path = name,
            size = type(it) == "table" and tonumber(it.size) or nil,
            modified = type(it) == "table"
              and (it.modified or it.date or it.mtime) or nil }
        end
      end
    end
    if dest.path ~= "" then
      local ok2, sub = pcall(function()
        return ctx.files:list(dest.path) end)
      if ok2 and type(sub) == "table" then
        for _, it in ipairs(sub) do
          local nm = type(it) == "table" and (it.name or it.path) or it
          if type(nm) == "string" and nm ~= ""
              and not string.find(nm, "/", 1, true) then
            out[#out + 1] = { path = dest.path .. "/" .. nm,
              size = type(it) == "table"
                and tonumber(it.size) or nil }
          end
        end
      end
    end
    for known in pairs(X.known_local) do
      out[#out + 1] = { path = known .. "/destino.txt", size = 0 }
    end
  else
    local folder = X.local_folder_obj(ctx, dest.store)
    if not folder or not folder.list then return nil end
    local ok, list = pcall(function() return folder:list() end)
    if not ok or type(list) ~= "table" then
      ok, list = pcall(function()
        return folder:list("Dropboxink") end)
    end
    if not ok or type(list) ~= "table" then return nil end
    for _, it in ipairs(list) do
      local raw = type(it) == "table" and (it.name or it.path) or it
      if type(raw) == "string" then
        local name = raw:gsub("^Dropboxink/", "")
        if name ~= "" then
          out[#out + 1] = { path = name,
            size = type(it) == "table" and tonumber(it.size) or nil,
            modified = type(it) == "table" and it.modified or nil }
        end
      end
    end
  end
  return out
end
X.local_file_size = function(ctx, dest, path)
  local n = nil
  if dest.store == "appfiles" then
    pcall(function() n = tonumber(ctx.files:size(path)) end)
  else
    local folder = X.local_folder_obj(ctx, dest.store)
    if folder then pcall(function()
      n = tonumber(folder:size("Dropboxink/" .. path)) end) end
  end
  return n or 0
end
X.local_items_at = function(ctx, dest)
  dest = dest or X.local_dest
  local raw = X.local_raw_names(ctx, dest)
  if not raw then return nil end
  local prefix = dest.path ~= "" and (dest.path .. "/") or ""
  local items, seen_folder = {}, {}
  for _, it in ipairs(raw) do
    local path = it.path
    if prefix == "" or path:sub(1, #prefix) == prefix then
      local rest = path:sub(#prefix + 1)
      local folder_name = rest:match("^([^/]+)/")
      if folder_name then
        if not seen_folder[folder_name] then
          seen_folder[folder_name] = true
          items[#items + 1] = { folder = true, name = folder_name,
            path = prefix .. folder_name, store = dest.store,
            size = 0, book = false, readable = false }
        end
      elseif rest ~= "" and not LOCAL_SKIP[rest] then
        items[#items + 1] = { folder = false, name = rest,
          path = path, store = dest.store,
          size = it.size or X.local_file_size(ctx, dest, path),
          book = is_book(rest),
          convertible = is_convertible(rest),
          readable = is_readable(rest),
          app = ext_of(rest) == "xtapp", modified = it.modified }
      end
    end
  end
  return items
end
local function local_items(ctx)
  return X.local_items_at(ctx, X.local_dest) or {}
end
local function public_items(ctx, dest)
  if type(dest) == "table" then return X.local_items_at(ctx, dest) end
  return X.local_items_at(ctx, { store = dest, path = "" })
end
load_local = function(ctx, keep_page)
  X.local_raw = X.local_items_at(ctx, X.local_dest) or {}
  if not keep_page then local_page = 1 end
  apply_filters()
  screen = "local"
  refresh(ctx)
end
local upload_file
upload_file = function(ctx, local_item, dest_dir, mode, on_done)
  up_name, up_size, up_sent = local_item.name,
    local_item.size or 0, 0
  show_busy(ctx, "Subiendo...")
  local dest = (dest_dir or "") .. "/" .. local_item.name
  local function fail(title, msg, detail)
    if on_done then return on_done(false) end
    detail = detail or {}
    table.insert(detail, 1, tr("Paso: subida"))
    return show_error(ctx, title or "Error de Dropbox",
      msg or "Inténtalo de nuevo en un momento",
      function() load_local(ctx) end, detail)
  end
  local function finish_ok()
    up_sent = up_size
    if on_done then return on_done(true) end
    screen = "updone"
    refresh(ctx)
  end
  local function read_at(pos)
    local ok, chunk
    if local_item.store == "downloads"
       or local_item.store == "public" then
      local folder = public_folder(ctx,
        local_item.store == "downloads" and "Downloads" or "Public")
      if not folder or not folder.read then return nil end
      ok, chunk = pcall(function()
        return folder:read("Dropboxink/"
          .. (local_item.path or local_item.name),
          pos, READ_CHUNK) end)
    else
      ok, chunk = pcall(function()
        return ctx.files:read(local_item.path or local_item.name,
          pos, READ_CHUNK)
      end)
    end
    if ok and type(chunk) == "string" then return chunk end
    return nil
  end
  if up_size <= READ_CHUNK then
    local body = read_at(0) or ""
    return content_call(ctx, "/files/upload", {
      path = dest, mode = mode or "add", autorename = false,
      mute = false }, body, function(data, title, msg, detail)
        if not data then return fail(title, msg, detail) end
        finish_ok()
      end)
  end
  -- Grande: upload_session por chunks de 64 KiB (limite de
  -- body del host), con progreso y cancelar entre chunks.
  local first = read_at(0)
  if not first or first == "" then
    return fail("Error del lector",
      "La app formó mal la petición", { "read local" })
  end
  content_call(ctx, "/files/upload_session/start",
    { close = false }, first,
    function(data, title, msg, detail)
      if not data or not data.session_id then
        return fail(title, msg, detail)
      end
      local sid, offset = data.session_id, #first
      up_sent = offset
      ctx:invalidate()
      local function step()
        if screen ~= "busy" then return end -- cancelado
        if offset >= up_size then
          return content_call(ctx,
            "/files/upload_session/finish", {
              cursor = { session_id = sid, offset = offset },
              commit = { path = dest,
                mode = mode or "add", autorename = false,
                mute = false } }, "",
            function(d2, t2, m2, dt2)
              if not d2 then return fail(t2, m2, dt2) end
              finish_ok()
            end)
        end
        local chunk = read_at(offset)
        if not chunk or chunk == "" then
          return fail("Error del lector",
            "La app formó mal la petición", { "read local" })
        end
        content_call(ctx, "/files/upload_session/append_v2", {
          cursor = { session_id = sid, offset = offset },
          close = false }, chunk,
          function(d2, t2, m2, dt2)
            if not d2 then return fail(t2, m2, dt2) end
            offset = offset + #chunk
            up_sent = offset
            ctx:invalidate()
            step()
          end)
      end
      step()
    end)
end

ask_upload = function(ctx, item)
  pending_local, X.pending_dest = item, current_path()
  ensure_write(ctx, { kind = "upload", name = item.name,
      size = item.size or 0, dest = X.pending_dest,
      path = item.path or item.name,
      store = item.store or "appfiles" },
    function()
    confirm_kind = "upload"
    confirm_title = "¿Subir a Dropbox?"
    confirm_lines = { item.name, human_size(item.size),
      (current_path() == "" and tr("Raíz de Dropbox")
        or current_path()) }
    confirm_yes = "Subir"
    screen = "confirm"
    refresh(ctx)
  end)
end

do_upload_checked = function(ctx, item, dest_dir)
  pending_local, X.pending_dest = item, dest_dir or current_path()
  local dest = X.pending_dest .. "/" .. item.name
  api_call(ctx, "/files/get_metadata", { path = dest },
    function(data, title, msg, detail)
      if data then
        confirm_kind = "overwrite_up"
        confirm_title = "Ya existe en Dropbox"
        confirm_lines = { item.name, tr("¿Sobrescribirlo?") }
        confirm_yes = "Sobrescribir"
        screen = "confirm"
        refresh(ctx)
      else
        upload_file(ctx, item, X.pending_dest, "add")
      end
    end)
end

local function sync_current_path()
  local top = X.sync_stack[#X.sync_stack]
  return top and top.path or ""
end
local function sync_current_name()
  local top = X.sync_stack[#X.sync_stack]
  return top and top.name or tr("Raíz de Dropbox")
end
local list_sync_folder
list_sync_folder = function(ctx)
  show_busy(ctx, "Cargando carpeta...")
  api_call(ctx, "/files/list_folder",
    { path = sync_current_path(), recursive = false, limit = 200 },
    function(data, title, msg, detail)
      if not data then
        return show_error(ctx, title, msg,
          function() list_sync_folder(ctx) end, detail)
      end
      local folders = {}
      for _, e in ipairs(data.entries or {}) do
        if e[".tag"] == "folder" then
          folders[#folders + 1] = { folder = true,
            name = e.name, path = e.path_lower }
        end
      end
      table.sort(folders, function(a, b)
        return a.name:lower() < b.name:lower() end)
      X.sync_entries, X.sync_page = folders, 1
      screen = "syncpick"
      refresh(ctx)
    end)
end
local function start_sync_selector(ctx)
  load_explorer_state(ctx)
  X.load_known_local(ctx)
  if screen == "browse" then
    X.sync_stack = copy_stack(path_stack)
  elseif ctx.state and type(ctx.state.sync_path) == "string"
      and ctx.state.sync_path ~= "" then
    X.sync_stack = { { path = ctx.state.sync_path,
      name = ctx.state.sync_name or ctx.state.sync_path } }
  else
    X.sync_stack = copy_stack(path_stack)
  end
  list_sync_folder(ctx)
end
plan_sync = function(ctx, folder_path, folder_name, local_dest, auto)
  folder_path = folder_path or sync_current_path()
  folder_name = folder_name or sync_current_name()
  -- La carpeta sync vive en la raiz de Dropbox (Dropboxink
  -- por defecto): nunca sincronizar la raiz misma, para que
  -- los archivos queden dentro de su carpeta y no botados.
  if folder_path == "" or folder_path == "/" then
    folder_path, folder_name = "/dropboxink", "Dropboxink"
  end
  if not folder_path:match("^/") then
    folder_path = "/" .. folder_path end
  if type(local_dest) == "string" then
    local_dest = { store = local_dest, path = "" } end
  local_dest = local_dest or X.sync_dest
  local sync_fellback
  local_dest, sync_fellback = X.resolve_dest(ctx, local_dest)
  ensure_write(ctx, { kind = "sync", dest = folder_path,
      dest_name = folder_name, local_store = local_dest.store,
      local_path = local_dest.path, auto = auto },
    function()
    show_busy(ctx, "Cargando carpeta...")
    local remote = {}
    local function absorb(data)
      for _, e in ipairs(data.entries or {}) do
        if e[".tag"] == "file" then
          remote[#remote + 1] = { folder = false,
            name = e.name, path = e.path_lower, id = e.id,
            size = tonumber(e.size) or 0,
            book = is_book(e.name or ""),
            convertible = is_convertible(e.name or ""),
            readable = is_readable(e.name or ""),
            app = ext_of(e.name or "") == "xtapp",
            modified = e.server_modified or e.client_modified }
        end
      end
    end
    local function build()
      local locals = X.local_items_at(ctx, local_dest)
      if locals then
        local files_only = {}
        for _, l in ipairs(locals) do
          if not l.folder then files_only[#files_only + 1] = l end
        end
        locals = files_only
      end
      if not locals then
        -- Nunca callejón: cae a AppFiles y sigue la sync.
        local_dest = { store = "appfiles", path = "" }
        sync_fellback = sync_fellback or "downloads"
        locals = X.local_items_at(ctx, local_dest) or {}
        local files_only = {}
        for _, l in ipairs(locals) do
          if not l.folder then files_only[#files_only + 1] = l end
        end
        locals = files_only
      end
      local local_by_safe, remote_by_safe = {}, {}
      for _, l in ipairs(locals) do
        local_by_safe[safe_name(l.name):lower()] = l
      end
      for _, r in ipairs(remote) do
        remote_by_safe[safe_name(r.name):lower()] = r
      end
      local plan = { downloads = {}, uploads = {},
        converts = {}, conflicts = {}, skipped = 0,
        folder = folder_path, folder_name = folder_name,
        local_dest = local_dest,
        local_label = X.dest_label(local_dest),
        local_fallback = sync_fellback }
      -- Pendientes de sync anteriores: si el EPUB ya esta
      -- local o el original ya no esta en esta carpeta, el
      -- pendiente se limpia; si sigue, vuelve a preguntar.
      local pending_before = X.cc_pending_load(ctx)
      local pending_keep = {}
      for _, item in ipairs(pending_before) do
        if item.folder ~= folder_path then
          pending_keep[#pending_keep + 1] = item end
      end
      X.cc_pending_save(ctx, pending_keep)
      for _, r in ipairs(remote) do
        local l = local_by_safe[safe_name(r.name):lower()]
        local epub_local = is_convertible(r.name) and
          local_by_safe[safe_name(r.name):lower()
            :gsub("%.pdf$", ".epub"):gsub("%.cbz$", ".epub")]
        if epub_local then
          -- Ya convertido antes: no repetir ni gastar credito.
          X.cc_pending_remove(ctx, r)
        elseif is_convertible(r.name) then
          -- PDF/CBZ nunca bajan directo en sync: quedan como
          -- candidatos a convertir y se pregunta antes.
          if r.size > MAX_FILE then
            plan.skipped = plan.skipped + 1
          else
            plan.converts[#plan.converts + 1] = r
          end
        elseif not r.book or r.size > MAX_FILE then
          plan.skipped = plan.skipped + 1
        elseif not l then
          plan.downloads[#plan.downloads + 1] = r
        elseif l.size ~= r.size then
          plan.conflicts[#plan.conflicts + 1] = r.name
        end
      end
      for _, l in ipairs(locals) do
        if not remote_by_safe[safe_name(l.name):lower()] then
          plan.uploads[#plan.uploads + 1] = l
        end
      end
      sync_plan = plan
      X.sync_dest = local_dest
      X.sync_local_dest = local_dest.store
      if ctx.state then
        ctx.state.sync_path = plan.folder
        ctx.state.sync_name = plan.folder_name
        ctx.state.sync_configured = true
      end
      save_explorer_state(ctx)
      if auto then return X.run_sync(ctx) end
      screen = "syncplan"
      refresh(ctx)
    end
    local function more(cursor)
      api_call(ctx, "/files/list_folder/continue",
        { cursor = cursor }, function(data, title, msg, detail)
          if not data then
            return show_error(ctx, title, msg,
              function() plan_sync(ctx, folder_path,
                folder_name, local_dest) end, detail)
          end
          absorb(data)
          if data.has_more then more(data.cursor)
          else build() end
        end)
    end
    api_call(ctx, "/files/list_folder",
      { path = folder_path, recursive = false, limit = 200 },
      function(data, title, msg, detail)
        if not data then
          if folder_path ~= "" and folder_path ~= "/"
              and not X.sync_create_tried then
            -- Crear la carpeta sync (en la raiz si es
            -- /Dropboxink) y reintentar: archivos dentro.
            X.sync_create_tried = true
            local create_path = folder_path == "/dropboxink"
              and "/Dropboxink" or folder_path
            return api_call(ctx, "/files/create_folder_v2",
              { path = create_path, autorename = false },
              function()
                plan_sync(ctx, folder_path, folder_name,
                  local_dest, auto) end)
          end
          return show_error(ctx, title, msg,
            function() plan_sync(ctx, folder_path,
              folder_name, local_dest, auto) end, detail)
        end
        absorb(data)
        if data.has_more then more(data.cursor)
        else build() end
      end)
  end)
end

-- Sincronizacion de un toque (idea de Yeudiel): la carpeta
-- Dropboxink de la nube <-> carpeta local guardada. El pone
-- archivos desde el movil en Dropbox, entra a la app, toca
-- Sincronizar y baja/sube sin pasos extra. Primera vez usa
-- /Dropboxink (se crea si falta); la carpeta se cambia en
-- Opciones. Sin borrados automaticos, conflictos intactos.
X.quick_sync = function(ctx)
  load_explorer_state(ctx)
  X.load_known_local(ctx)
  X.sync_create_tried = false
  local st = ctx.state or {}
  if st.sync_configured
      and type(st.sync_path) == "string" then
    return plan_sync(ctx, st.sync_path,
      st.sync_name or st.sync_path, X.sync_dest, true)
  end
  if type(st.sync_path) == "string" and st.sync_path ~= "" then
    return plan_sync(ctx, st.sync_path,
      st.sync_name or st.sync_path, X.sync_dest, true)
  end
  plan_sync(ctx, "/dropboxink", "Dropboxink", X.sync_dest, true)
end

-- Antes de sincronizar, si hay PDF/CBZ se pregunta si
-- convertirlos con CloudConvert. Si no (o falta la clave),
-- quedan pendientes persistentes y NO baja el original; el
-- resto de la sync (directos y subidas) sigue igual.
X.ask_sync_convert = function(ctx)
  local plan = sync_plan
  local names = {}
  for _, r in ipairs(plan.converts) do
    names[#names + 1] = r.name end
  confirm_kind = "sync_convert"
  confirm_title = "¿Convertir PDF/CBZ?"
  if X.cc_key(ctx) then
    confirm_lines = {
      tr("PDF/CBZ para convertir") .. ": " .. #names,
      table.concat(names, ", "),
      tr("Gratis: 10 créditos/día"),
      tr("No se descarga el original") }
    confirm_yes = "Convertir a EPUB"
    confirm_no = "Dejar pendientes"
  else
    confirm_lines = {
      tr("PDF/CBZ para convertir") .. ": " .. #names,
      table.concat(names, ", "),
      tr("Falta clave CloudConvert"),
      tr("Queda pendiente para reanudar") }
    confirm_yes = "Sincronizar sin convertir"
    confirm_no = "Cancelar"
  end
  screen = "confirm"
  refresh(ctx)
end

X.run_sync = function(ctx)
  local plan = sync_plan
  if not plan then return end
  if #(plan.converts or {}) > 0
      and plan.convert_decision == nil then
    return X.ask_sync_convert(ctx) end
  local queue = {}
  for _, r in ipairs(plan.downloads) do
    queue[#queue + 1] = { kind = "dl", item = r }
  end
  if plan.convert_decision then
    for _, r in ipairs(plan.converts or {}) do
      queue[#queue + 1] = { kind = "convert", item = r }
    end
  end
  for _, l in ipairs(plan.uploads) do
    queue[#queue + 1] = { kind = "up", item = l }
  end
  local dl_names, up_names, conv_names = {}, {}, {}
  local pending_names, failures = {}, 0
  local quota, no_key = false, false
  if #(plan.converts or {}) > 0
      and not plan.convert_decision then
    -- Dejados pendientes (o sin clave): persistir y avisar,
    -- sin descargar el original.
    no_key = not X.cc_key(ctx)
    for _, r in ipairs(plan.converts) do
      X.cc_pending_add(ctx, r, plan.local_dest,
        no_key and "no_key" or "declined", plan.folder)
      pending_names[#pending_names + 1] = r.name
    end
  end
  local function finish()
    sync_result = { dl = #dl_names, up = #up_names,
      converted = #conv_names,
      dl_names = dl_names, up_names = up_names,
      conv_names = conv_names,
      pending = #pending_names,
      pending_names = pending_names,
      quota = quota, no_key = no_key,
      pdf_warn = #pending_names,
      conflicts = #plan.conflicts,
      conflict_names = plan.conflicts,
      failures = failures, skipped = plan.skipped or 0,
      local_fallback = plan.local_fallback,
      folder_name = plan.folder_name,
      local_label = plan.local_label }
    screen = "syncdone"
    refresh(ctx, true)
  end
  local step
  step = function(i)
    local job = queue[i]
    if not job then return finish() end
    if job.kind == "dl" then
      download(ctx, job.item, function(ok)
        if ok then dl_names[#dl_names + 1] = job.item.name
        else failures = failures + 1 end
        step(i + 1)
      end, { dest_obj = plan.local_dest })
    elseif job.kind == "convert" then
      if quota then
        -- Creditos agotados: este y los demas quedan
        -- pendientes, sin intentar ni gastar de mas.
        X.cc_pending_add(ctx, job.item, plan.local_dest,
          "quota", plan.folder)
        pending_names[#pending_names + 1] = job.item.name
        return step(i + 1)
      end
      show_busy(ctx, "Convirtiendo con CloudConvert...")
      return X.cc_convert_sync(ctx, job.item,
        plan.local_dest, function(ok, name, st)
          if ok then
            conv_names[#conv_names + 1] = name
          elseif st == 402 or st == 429 then
            quota = true
            X.cc_pending_add(ctx, job.item,
              plan.local_dest, "quota", plan.folder)
            pending_names[#pending_names + 1] = job.item.name
          else
            failures = failures + 1
            X.cc_pending_add(ctx, job.item,
              plan.local_dest, "error", plan.folder)
            pending_names[#pending_names + 1] = job.item.name
          end
          step(i + 1)
        end)
    else
      upload_file(ctx, job.item, plan.folder, "add",
        function(ok)
          if ok then up_names[#up_names + 1] = job.item.name
          else failures = failures + 1 end
          step(i + 1)
        end)
    end
  end
  if #queue == 0 then return finish() end
  step(1)
end
local function logout(ctx)
  local function wipe()
    clear_attempt(ctx)
    access_token, refresh_token = nil, nil
    granted_scopes = ""
    store_scopes(ctx)
    store_refresh(ctx)
    path_stack, entries, X.raw_entries, page = {}, {}, {}, 1
    X.nav_history, X.nav_index = {}, 0
    new_login(ctx)
  end
  if access_token then
    http(ctx, {
      url = API .. "/auth/token/revoke", method = "POST",
      headers = { ["Authorization"] =
        "Bearer " .. access_token },
    }, function() wipe() end)
  else wipe() end
end


----------------------------------------------------------------------
-- Menus desplegables, selector libre y operaciones (v0.5.0)
----------------------------------------------------------------------
X.open_menu = function(ctx, kind, title, items, return_screen)
  X.menu_kind, X.menu_title = kind, title
  X.menu_items, X.menu_return = items, return_screen or screen
  screen = "menu"
  refresh(ctx)
end
X.picker_cloud_path = function()
  local top = X.picker_stack[#X.picker_stack]
  return top and top.path or ""
end
X.picker_cloud_name = function()
  local top = X.picker_stack[#X.picker_stack]
  return top and top.name or tr("Raíz de Dropbox")
end
X.picker_label = function()
  if X.picker_side == "cloud" then
    local path = X.picker_cloud_path()
    return path == "" and "/" or path
  end
  return X.dest_label(X.picker_local or X.local_dest)
end
X.picker_load = function(ctx)
  X.picker_page = 1
  if X.picker_side == "cloud" then
    show_busy(ctx, "Cargando carpeta...")
    api_call(ctx, "/files/list_folder",
      { path = X.picker_cloud_path(), recursive = false, limit = 200 },
      function(data, title, msg, detail)
        if not data then
          return show_error(ctx, title, msg,
            function() X.picker_load(ctx) end, detail)
        end
        local folders = {}
        for _, e in ipairs(data.entries or {}) do
          if e[".tag"] == "folder" then
            folders[#folders + 1] = { folder = true,
              name = e.name, path = e.path_lower }
          end
        end
        table.sort(folders, function(a, b)
          return a.name:lower() < b.name:lower() end)
        X.picker_entries = folders
        screen = "picker"
        refresh(ctx)
      end)
  else
    local dest = X.picker_local or { store = "appfiles", path = "" }
    local fellback
    dest, fellback = X.resolve_dest(ctx, dest)
    if fellback then
      X.picker_notice = fellback
      X.picker_local, X.picker_stack = dest, {}
    end
    local items = X.local_items_at(ctx, dest)
    if not items then
      -- Nunca callejón: selector en AppFiles con aviso.
      X.picker_notice = X.picker_notice or "downloads"
      dest = { store = "appfiles", path = "" }
      X.picker_local, X.picker_stack = dest, {}
      items = X.local_items_at(ctx, dest) or {}
    end
    local folders = {}
    -- Raices alternativas siempre a mano en el nivel superior:
    -- asi se puede saltar AppFiles <-> Downloads/Public libre.
    if dest.path == "" then
      for _, root in ipairs({ "appfiles", "downloads", "public" }) do
        if root ~= dest.store then
          folders[#folders + 1] = { folder = true, root = root,
            unavailable = root ~= "appfiles"
              and not X.local_folder_obj(ctx, root),
            name = root == "appfiles" and "AppFiles/dropboxink"
              or root == "downloads" and "Downloads/Dropboxink"
              or "Public/Dropboxink",
            path = "" }
        end
      end
    end
    for _, e in ipairs(items) do
      if e.folder then folders[#folders + 1] = e end
    end
    X.picker_entries = folders
    screen = "picker"
    refresh(ctx)
  end
end
X.start_picker = function(ctx, kind, side, return_screen, initial)
  X.picker_notice = nil
  X.picker_kind, X.picker_side = kind, side
  X.picker_return = return_screen or screen
  if side == "cloud" then
    X.picker_stack = initial and copy_stack(initial)
      or copy_stack(path_stack)
  else
    local d = initial or X.download_dest
    local fellback
    d, fellback = X.resolve_dest(ctx, d)
    if fellback then X.picker_notice = fellback end
    X.picker_local = { store = d.store, path = d.path or "" }
    X.picker_stack = {}
    if X.picker_local.path ~= "" then
      local acc = ""
      for part in X.picker_local.path:gmatch("[^/]+") do
        acc = acc == "" and part or (acc .. "/" .. part)
        X.picker_stack[#X.picker_stack + 1] =
          { path = acc, name = part }
      end
    end
  end
  X.picker_load(ctx)
end
X.start_sync_selector_v5 = function(ctx)
  local initial = copy_stack(path_stack)
  if #initial == 0 and ctx.state
      and type(ctx.state.sync_path) == "string"
      and ctx.state.sync_path ~= "" then
    initial = { { path = ctx.state.sync_path,
      name = ctx.state.sync_name or ctx.state.sync_path } }
  end
  X.start_picker(ctx, "sync_cloud", "cloud", screen, initial)
end
-- Operaciones locales genericas por store/ruta
X.local_exists = function(ctx, store, path)
  local found = false
  if store == "appfiles" then
    pcall(function() found = ctx.files:exists(path) end)
  else
    local folder = X.local_folder_obj(ctx, store)
    if folder then pcall(function()
      found = folder:exists("Dropboxink/" .. path) end) end
  end
  return found and true or false
end
X.local_read = function(ctx, store, path, pos)
  local ok, chunk
  if store == "appfiles" then
    ok, chunk = pcall(function()
      return ctx.files:read(path, pos, READ_CHUNK) end)
  else
    local folder = X.local_folder_obj(ctx, store)
    if not folder then return nil end
    ok, chunk = pcall(function()
      return folder:read("Dropboxink/" .. path, pos, READ_CHUNK)
    end)
  end
  if ok and type(chunk) == "string" then return chunk end
  return nil
end
X.local_write = function(ctx, store, path, data, append)
  local ok
  if store == "appfiles" then
    ok = pcall(function()
      if append then ctx.files:append(path, data)
      else ctx.files:write(path, data) end
    end)
  else
    local folder = X.local_folder_obj(ctx, store)
    if not folder then return false end
    ok = pcall(function()
      if append then folder:append("Dropboxink/" .. path, data)
      else folder:write("Dropboxink/" .. path, data) end
    end)
  end
  return ok and true or false
end
X.local_remove = function(ctx, store, path)
  local obj, rel = ctx.files, path
  if store ~= "appfiles" then
    obj = X.local_folder_obj(ctx, store)
    rel = "Dropboxink/" .. path
    if not obj then X.last_local_err = "carpeta no expuesta" return false end
  end
  local last_err = "sin metodo remove/delete"
  for _, m in ipairs({ "remove", "delete", "unlink" }) do
    if obj[m] then
      local ok, err = pcall(function() return obj[m](obj, rel) end)
      if ok and not X.local_exists(ctx, store, path) then
        return true
      end
      last_err = ok and "sigue existiendo" or tostring(err)
    end
  end
  X.last_local_err = last_err
  return false
end
X.unique_local_path = function(ctx, store, path)
  if not X.local_exists(ctx, store, path) then return path end
  local dir, name = path:match("^(.*/)([^/]+)$")
  dir, name = dir or "", name or path
  local base, ext = name:match("^(.*)(%.[^%.]+)$")
  base, ext = base or name, ext or ""
  for i = 1, 99 do
    local cand = dir .. base .. " (copia"
      .. (i > 1 and " " .. i or "") .. ")" .. ext
    if not X.local_exists(ctx, store, cand) then return cand end
  end
  return path
end
X.local_copy_file = function(ctx, src_store, src, dst_store, dst)
  local size = X.local_file_size(ctx, { store = src_store }, src)
  if size == 0 then
    return X.local_write(ctx, dst_store, dst, "", false) end
  local pos, first = 0, true
  while pos < size do
    local chunk = X.local_read(ctx, src_store, src, pos)
    if not chunk or chunk == "" then return false end
    if not X.local_write(ctx, dst_store, dst, chunk, not first) then
      return false end
    first, pos = false, pos + #chunk
  end
  local got = X.local_file_size(ctx, { store = dst_store }, dst)
  if got ~= size then
    X.last_local_err = "tamano destino " .. got .. "/" .. size
    return false
  end
  return true
end
X.local_paths_under = function(ctx, store, path)
  local raw = X.local_raw_names(ctx, { store = store, path = "" })
  local out = {}
  if not raw then return out end
  local prefix = path .. "/"
  for _, it in ipairs(raw) do
    if it.path == path or it.path:sub(1, #prefix) == prefix then
      out[#out + 1] = it.path
    end
  end
  table.sort(out)
  return out
end
X.op_done = function(ctx, title)
  X.last_op = title
  confirm_title = title
  confirm_lines = { X.op_entry and X.op_entry.name or "" }
  confirm_yes = "Volver"
  confirm_kind = "op_done"
  screen = "confirm"
  refresh(ctx)
end
X.op_error = function(ctx, title, msg, detail)
  detail = detail or {}
  table.insert(detail, 1, tr("Paso: operación"))
  show_error(ctx, title or "Error de Dropbox",
    msg or "Inténtalo de nuevo en un momento",
    function()
      if X.op_view == "local" then load_local(ctx, true)
      else list_folder(ctx, current_path(), true) end
    end, detail)
end
X.execute_cloud_op = function(ctx, a)
  local endpoint = a.op == "copy" and "/files/copy_v2"
    or a.op == "move" and "/files/move_v2" or "/files/delete_v2"
  local from = a.from_id or a.from_path
  local arg = { path = from }
  if a.op ~= "delete" then
    local same = a.to_path:lower() == a.from_path:lower()
    if same and a.op == "move" then
      return X.op_error(ctx, "Ya está ahí",
        "Elige otra carpeta destino", { a.name or "" })
    end
    arg = { from_path = from, to_path = a.to_path,
      autorename = same }
  end
  show_busy(ctx, "Conectando...")
  api_call(ctx, endpoint, arg, function(data, title, msg, detail)
    if not data then
      detail = detail or {}
      detail[#detail + 1] = endpoint .. " " .. a.from_path
        .. (a.to_path and (" -> " .. a.to_path) or "")
      return X.op_error(ctx, title, msg, detail)
    end
    X.op_entry = { name = a.name }
    X.op_done(ctx, a.op == "copy" and "¡Copiado!"
      or a.op == "move" and "¡Movido!" or "¡Borrado!")
  end)
end
X.execute_local_op = function(ctx, a)
  show_busy(ctx, "Conectando...")
  local ok = true
  if a.op ~= "delete" then
    if a.dest_store == "appfiles" then
      a.to_path = a.to_path:match("([^/]+)$") or a.to_path
    end
    if a.op == "move" and a.store == a.dest_store
        and a.from_path == a.to_path then
      return X.op_error(ctx, "Ya está ahí",
        "Elige otra carpeta destino", { a.name or "" })
    end
    if not a.folder then
      a.to_path = X.unique_local_path(ctx, a.dest_store, a.to_path)
    end
  end
  if a.op == "delete" then
    if a.folder then
      for _, path in ipairs(
          X.local_paths_under(ctx, a.store, a.from_path)) do
        if not X.local_remove(ctx, a.store, path) then ok = false end
      end
      X.local_remove(ctx, a.store, a.from_path)
    else
      ok = X.local_remove(ctx, a.store, a.from_path)
    end
  elseif a.folder then
    for _, path in ipairs(
        X.local_paths_under(ctx, a.store, a.from_path)) do
      local rel = path:sub(#a.from_path + 2)
      local dst = rel == "" and a.to_path
        or (a.to_path .. "/" .. rel)
      if not X.local_copy_file(ctx, a.store, path,
          a.dest_store, dst) then ok = false end
      if ok and a.op == "move" then
        X.local_remove(ctx, a.store, path) end
    end
    if ok and a.op == "move" then
      X.local_remove(ctx, a.store, a.from_path) end
  else
    ok = X.local_copy_file(ctx, a.store, a.from_path,
      a.dest_store, a.to_path)
    if ok and a.op == "move" then
      ok = X.local_remove(ctx, a.store, a.from_path) end
  end
  if not ok then
    return X.op_error(ctx, "Error del lector",
      "Operación no disponible",
      { a.name or "", a.op .. " " .. tostring(a.from_path)
        .. " -> " .. tostring(a.to_path),
        tostring(X.last_local_err or "") })
  end
  X.op_entry = { name = a.name }
  X.op_done(ctx, a.op == "copy" and "¡Copiado!"
    or a.op == "move" and "¡Movido!" or "¡Borrado!")
end
X.execute_op_descriptor = function(ctx, a)
  if a.kind == "create_folder" then
    show_busy(ctx, "Creando...")
    return api_call(ctx, "/files/create_folder_v2",
      { path = a.path, autorename = false },
      function(data, title, msg, detail)
        if not data then return X.op_error(ctx, title, msg, detail) end
        X.picker_stack[#X.picker_stack + 1] =
          { path = a.path:lower(), name = a.name }
        X.picker_load(ctx)
      end)
  end
  X.op_view = a.view
  if a.view == "local" then return X.execute_local_op(ctx, a) end
  return X.execute_cloud_op(ctx, a)
end
X.confirm_op = function(ctx, a)
  X.op_pending = a
  confirm_kind = "op"
  confirm_title = a.op == "delete"
    and (a.view == "local" and "¿Borrar del lector?"
      or "¿Borrar de Dropbox?")
    or a.op == "copy" and "¿Copiar aquí?" or "¿Mover aquí?"
  confirm_lines = { a.name,
    a.op == "delete" and tr("No se puede deshacer")
      or (a.dest_label or "") }
  confirm_yes = a.op == "delete" and "Sí, borrar"
    or a.op == "copy" and "Copiar" or "Mover"
  screen = "confirm"
  refresh(ctx)
end
X.picker_choose = function(ctx)
  local kind = X.picker_kind
  if kind == "download_dest" then
    X.download_dest = { store = X.picker_local.store,
      path = X.picker_local.path }
    save_explorer_state(ctx)
    screen = X.picker_return == "browse" and "browse" or "options"
    refresh(ctx)
  elseif kind == "sync_cloud" then
    X.chosen_cloud_path = X.picker_cloud_path()
    X.picker_cloud_name = X.picker_cloud_name()
    if X.chosen_cloud_path == "" or X.chosen_cloud_path == "/" then
      -- Elegir la raiz = carpeta Dropboxink en la raiz.
      X.chosen_cloud_path, X.picker_cloud_name =
        "/dropboxink", "Dropboxink"
    end
    if ctx.state then
      ctx.state.sync_path = X.chosen_cloud_path
      ctx.state.sync_name = X.picker_cloud_name
    end
    save_explorer_state(ctx)
    X.start_picker(ctx, "sync_local", "local", X.picker_return,
      X.sync_dest)
  elseif kind == "sync_local" then
    X.sync_dest = { store = X.picker_local.store,
      path = X.picker_local.path }
    X.sync_local_dest = X.sync_dest.store
    save_explorer_state(ctx)
    X.sync_create_tried = false
    plan_sync(ctx, X.chosen_cloud_path or sync_current_path(),
      X.picker_cloud_name or sync_current_name(), X.sync_dest)
  elseif kind == "upload_dest" then
    X.pending_dest = X.picker_cloud_path()
    pending_local = X.op_entry
    ensure_write(ctx, { kind = "upload",
        name = X.op_entry.name, size = X.op_entry.size or 0,
        path = X.op_entry.path or X.op_entry.name,
        store = X.op_entry.store or "appfiles",
        dest = X.pending_dest },
      function()
        confirm_kind = "upload"
        confirm_title = "¿Subir a Dropbox?"
        confirm_lines = { X.op_entry.name,
          human_size(X.op_entry.size),
          X.pending_dest == "" and tr("Raíz de Dropbox")
            or X.pending_dest }
        confirm_yes = "Subir"
        screen = "confirm"
        refresh(ctx)
      end)
  elseif kind == "copy_dest" or kind == "move_dest" then
    local e, op = X.op_entry,
      kind == "copy_dest" and "copy" or "move"
    local a
    if X.op_view == "local" then
      local dest = X.picker_local
      local to_path = dest.path ~= ""
        and (dest.path .. "/" .. e.name) or e.name
      a = { kind = "op", op = op, view = "local", name = e.name,
        folder = e.folder or false, store = e.store or "appfiles",
        from_path = e.path or e.name, dest_store = dest.store,
        to_path = to_path, dest_label = X.dest_label(dest) }
      if X.local_exists(ctx, dest.store, to_path) then
        a.dest_label = tr("Ya existe en destino")
          .. " · " .. a.dest_label
      end
    else
      local dir = X.picker_cloud_path()
      a = { kind = "op", op = op, view = "cloud", name = e.name,
        folder = e.folder or false, from_path = e.path, from_id = e.id,
        to_path = dir .. "/" .. e.name,
        dest_label = dir == "" and "/" or dir }
    end
    X.confirm_op(ctx, a)
  end
end
X.picker_create = function(ctx)
  if X.picker_side == "local"
      and X.picker_local.store == "appfiles" then
    return show_error(ctx, "AppFiles no admite subcarpetas",
      "Elige Downloads o Public si aparecen",
      function() screen = "picker" refresh(ctx) end)
  end
  local function ask_name(cb)
    local ok, ed = pcall(function()
      return ctx.input:edit({
        rect = { x = 40, y = 60, w = W - 80, h = 48 },
        text = "", multiline = false, max_chars = 80,
        enter = "done", placeholder = tr("Nombre de la carpeta"),
        on_end = function(_, v, how)
          if how == "enter" and type(v) == "string" then
            local name = v:gsub("^%s+", ""):gsub("%s+$", "")
              :gsub("[/\\]", " ")
            if name ~= "" then return cb(name) end
          end
          screen = "picker" refresh(ctx)
        end })
    end)
    if not ok or not ed then
      show_error(ctx, "El teclado no se pudo abrir",
        "Inténtalo de nuevo en un momento",
        function() screen = "picker" refresh(ctx) end)
    end
  end
  ask_name(function(name)
    if X.picker_side == "cloud" then
      local path = X.picker_cloud_path() .. "/" .. name
      local a = { kind = "create_folder", path = path, name = name }
      ensure_write(ctx, a, function()
        X.execute_op_descriptor(ctx, a) end)
    else
      local dest = X.picker_local
      local path = dest.path ~= "" and (dest.path .. "/" .. name)
        or name
      if X.local_write(ctx, dest.store, path .. "/destino.txt",
          "Dropboxink\n", false) then
        if dest.store == "appfiles" then
          X.remember_local(ctx, path) end
        X.picker_local.path = path
        X.picker_stack[#X.picker_stack + 1] =
          { path = path, name = name }
        X.picker_load(ctx)
      else
        show_error(ctx, "No pude crear la carpeta",
          "Operación no disponible",
          function() screen = "picker" refresh(ctx) end,
          { X.dest_label(dest) })
      end
    end
  end)
end
X.open_file_menu = function(ctx, entry, view)
  X.op_entry, X.op_view = entry, view
  local items = {}
  if view == "local" then
    if not entry.folder then
      items[#items + 1] = { label = "Subir", value = "upload" }
      items[#items + 1] = { label = "Subir a...",
        value = "upload_dest" }
    end
  elseif not entry.folder then
    if is_convertible(entry.name) then
      items[#items + 1] = { label = "Convertir con CloudConvert",
        value = "convert_cc" }
      items[#items + 1] = {
        label = ext_of(entry.name) == "pdf"
          and "Descargar PDF directo" or "Descargar CBZ directo",
        value = "download_direct" }
    elseif entry.book then
      items[#items + 1] = { label = "Descargar", value = "download" }
    end
  end
  items[#items + 1] = { label = "Copiar a...", value = "copy" }
  items[#items + 1] = { label = "Mover a...", value = "move" }
  items[#items + 1] = { label = "Borrar", value = "delete" }
  items[#items + 1] = { label = "Cancelar", value = "cancel" }
  X.open_menu(ctx, "file", "Operaciones", items, view)
end
X.menu_choose = function(ctx, item)
  local kind, value = X.menu_kind, item.value
  if kind == "filter" then
    X.filter_type = value
  elseif kind == "sort" then
    X.sort_mode = value
  elseif kind == "incompat" then
    X.show_incompat = value == "show"
  elseif kind == "lang" then
    set_lang(ctx, value)
    screen = "options" refresh(ctx) return
  elseif kind == "theme" then
    if ctx.state then ctx.state.theme = value save_state(ctx) end
    apply_theme(ctx)
    screen = "options" refresh(ctx) return
  elseif kind == "local_root" then
    X.local_dest = X.resolve_dest(ctx,
      { store = value, path = "" })
    X.local_stack = {}
    local_page = 1
    push_history("local")
    load_local(ctx, true)
    return
  elseif kind == "file" then
    local e, view = X.op_entry, X.op_view
    if value == "cancel" then
      screen = view refresh(ctx)
    elseif value == "download" then
      ask_download(ctx, e)
    elseif value == "download_direct" then
      ask_download(ctx, e, true)
    elseif value == "convert_cc" then
      X.ask_convert_cc(ctx, e)
    elseif value == "upload" then
      ask_upload(ctx, e)
    elseif value == "upload_dest" then
      X.start_picker(ctx, "upload_dest", "cloud", "local")
    elseif value == "copy" or value == "move" then
      X.start_picker(ctx, value .. "_dest",
        view == "local" and "local" or "cloud", view,
        view == "local" and X.local_dest or nil)
    elseif value == "delete" then
      local a = { kind = "op", op = "delete", view = view,
        name = e.name, folder = e.folder or false,
        store = e.store or "appfiles", from_id = e.id,
        from_path = e.path or e.name }
      X.confirm_op(ctx, a)
    end
    return
  else
    screen = X.menu_return refresh(ctx) return
  end
  page, local_page = 1, 1
  apply_filters()
  save_explorer_state(ctx)
  screen = "options"
  refresh(ctx)
end

----------------------------------------------------------------------
-- Dibujo: caja abierta con nube y flecha (identidad propia)
----------------------------------------------------------------------
local function plate(g)
  g:pattern(0, 0, W, H, { kind = "line", color = INK })
  g:rect(18, 18, 444, 764, { radius = 12, fill = true, color = PAPER })
  g:rect(18, 18, 444, 764, { radius = 12, line_width = 3, color = INK })
  g:rect(26, 26, 428, 748, { radius = 9, line_width = 1, color = INK })
end
local function draw_box_cloud(g, cx, cy, s, col, bg)
  -- Logo v0.5.9, misma silueta que el icono del lanzador:
  -- nube completa con lobulos y base redondeada visible,
  -- separada de una caja trapezoidal debajo. Nada de
  -- solapas puntiagudas que corten/alarguen la nube.
  local function n(v) return math.floor(v * s + 0.5) end
  -- nube: tres lobulos sobre una base de esquinas redondas
  g:circle(cx - n(0.62), cy - n(0.25), n(0.48),
           { fill = true, color = col })
  g:circle(cx, cy - n(0.55), n(0.62),
           { fill = true, color = col })
  g:circle(cx + n(0.62), cy - n(0.25), n(0.48),
           { fill = true, color = col })
  g:rect(cx - n(1.05), cy - n(0.35), n(2.10), n(0.75),
         { radius = n(0.35), fill = true, color = col })
  -- flecha de descarga ancha, en papel, punta hacia la caja
  local aw = math.max(5, n(0.34))
  g:rect(cx - aw // 2, cy - n(0.85), aw, n(0.90),
         { fill = true, color = bg })
  g:polygon({ cx - n(0.45), cy + n(0.02),
              cx + n(0.45), cy + n(0.02),
              cx, cy + n(0.48) }, { fill = true, color = bg })
  -- caja trapezoidal maciza con interior en papel
  local by, bh = cy + n(0.62), n(0.85)
  g:polygon({ cx - n(1.25), by, cx + n(1.25), by,
              cx + n(1.05), by + bh, cx - n(1.05), by + bh },
            { fill = true, color = col })
  local inset = math.max(3, n(0.18))
  g:polygon({ cx - n(1.25) + inset, by + inset,
              cx + n(1.25) - inset, by + inset,
              cx + n(1.05) - inset, by + bh - inset,
              cx - n(1.05) + inset, by + bh - inset },
            { fill = true, color = bg })
end
local function draw_button(ctx, g, r, label, opts)
  opts = opts or {}
  g:pattern(r.x + 6, r.y + 6, r.w, r.h, { kind = "cross", color = INK })
  g:rect(r.x, r.y, r.w, r.h,
         { radius = 10, fill = true,
           color = opts.dark and INK or PAPER })
  g:rect(r.x, r.y, r.w, r.h, { radius = 10, line_width = 3, color = INK })
  draw_fit(ctx, g, r.x + r.w // 2, r.y + r.h // 2 - 13,
           tr(label), "medium", r.w - 24,
           { bold = true, color = opts.dark and PAPER or INK })
end
local function draw_pills(ctx, g)
  local pills = { { x = 64, label = "ES" }, { x = 152, label = "EN" } }
  for _, p in ipairs(pills) do
    local active = (p.label == "ES") == (lang == "es")
    g:rect(p.x, 724, 80, 42, { radius = 10, fill = true,
      color = active and INK or PAPER })
    g:rect(p.x, 724, 80, 42, { radius = 10, line_width = 2, color = INK })
    draw_fit(ctx, g, p.x + 40, 724 + 8, p.label, "small", 70,
             { bold = true, color = active and PAPER or INK })
  end
  g:rect(248, 724, 168, 42, { radius = 10, fill = true, color = PAPER })
  g:rect(248, 724, 168, 42, { radius = 10, line_width = 2, color = INK })
  draw_fit(ctx, g, 248 + 84, 724 + 8, tr(theme_label()),
           "small", 156, { bold = true })
end

local BTN_FILE = { x = 70, y = 618, w = 340, h = 50 }
local BTN_CODE = { x = 70, y = 674, w = 164, h = 44 }
local BTN_NEWQR = { x = 246, y = 674, w = 164, h = 44 }
local BTN_CANCEL_AUTH = { x = 330, y = 14, w = 112, h = 38 }
local BTN_QUIT_LOGIN = { x = 170, y = 712, w = 140, h = 44 }
local function draw_login(ctx, g)
  plate(g)
  -- Encabezado compacto: el QR es el protagonista de la
  -- pantalla y debe escanear desde tinta sin acercar el movil.
  draw_box_cloud(g, 58, 40, 16, INK, PAPER)
  draw_left(ctx, g, 92, 14, "Dropboxink", "medium", 230,
            { bold = true })
  draw_left(ctx, g, 92, 38, tr("Escanea con tu móvil"),
            "small", 230, { bold = true })
  if pending_write_action then
    g:rect(BTN_CANCEL_AUTH.x, BTN_CANCEL_AUTH.y,
      BTN_CANCEL_AUTH.w, BTN_CANCEL_AUTH.h,
      { radius = 8, fill = true, color = PAPER })
    g:rect(BTN_CANCEL_AUTH.x, BTN_CANCEL_AUTH.y,
      BTN_CANCEL_AUTH.w, BTN_CANCEL_AUTH.h,
      { radius = 8, line_width = 2, color = INK })
    draw_fit(ctx, g, BTN_CANCEL_AUTH.x + 56,
      BTN_CANCEL_AUTH.y + 7, tr("Cancelar"), "small", 100,
      { bold = true })
  end
  -- QR nativo del host, escalado a multiplo entero y lo mas
  -- grande que cabe: huella maxima 420 px incluyendo una zona
  -- de silencio blanca de 4 modulos por lado (tambien en tema
  -- oscuro, color 0 siempre). El par PKCE no cambia al leer
  -- el archivo: solo con Nuevo QR.
  if login_url and qr_for ~= login_url then
    if qr_img then pcall(function() qr_img:release() end) end
    local ok, img = pcall(function()
      return ctx.qr:encode(login_url) end)
    qr_img = ok and img or nil
    qr_for = login_url
    qr_w, qr_scale, qr_size, qr_box = 0, 0, 0, 0
  end
  local qr_y, steps_y = 62, 530
  if qr_img then
    pcall(function()
      local w = tonumber(qr_img.width) or 0
      if w <= 0 then return end
      local scale = math.max(1, 450 // (w + 6))
      local s = w * scale
      local quiet = 3 * scale
      local box = s + 2 * quiet
      qr_w, qr_scale, qr_size, qr_box = w, scale, s, box
      g:rect(240 - box // 2, qr_y, box, box,
             { fill = true, color = 0 })
      g:image(qr_img, 240 - s // 2, qr_y + quiet,
              { w = s, h = s })
      steps_y = qr_y + box + 5
    end)
  end
  -- Pasos cortos en dos columnas para no robarle alto al QR;
  -- la ruta completa va a todo lo ancho, en negrita.
  local cols = {
    { tr("1. Escanea/autoriza"), tr("2. Conecta por USB") },
    { tr("3. Abre el archivo:"), tr("pega código/guarda") },
  }
  for i, pair in ipairs(cols) do
    local y = steps_y + (i - 1) * 19
    draw_left(ctx, g, 40, y, pair[1], "small", 196)
    draw_left(ctx, g, 244, y, pair[2], "small", 196)
  end
  draw_fit(ctx, g, 240, steps_y + 38, CODE_PATH, "small", 420,
           { bold = true })
  draw_left(ctx, g, 40, steps_y + 57,
            tr("4. Toca Leer código"), "small", 196)
  draw_left(ctx, g, 244, steps_y + 57,
            tr("Read+Submit"), "small", 196)
  draw_button(ctx, g, BTN_FILE, "Leer código de archivo",
              { dark = true })
  draw_button(ctx, g, BTN_CODE, "Teclear código")
  draw_button(ctx, g, BTN_NEWQR, "Nuevo QR")
  draw_pills(ctx, g)
end

local ROW_Y, ROW_H = 144, 64
local B = {
  PICK_PAGE = 7,
  OPTIONS = { x = 380, y = 86, w = 60, h = 54 },
  TOGGLE = { x = 40, y = 92, w = 170, h = 42 },
  SYNC = { x = 218, y = 92, w = 104, h = 42 },
  HOME = { x = 40, y = 706, w = 56, h = 56 },
  HIST_BACK = { x = 102, y = 706, w = 56, h = 56 },
  HIST_FWD = { x = 164, y = 706, w = 56, h = 56 },
  RELOAD = { x = 226, y = 706, w = 56, h = 56 },
  PREV = { x = 288, y = 706, w = 56, h = 56 },
  NEXT = { x = 350, y = 706, w = 56, h = 56 },
  EXIT = { x = 412, y = 706, w = 28, h = 56 },
  LOGOUT = { x = 316, y = 24, w = 124, h = 40 },
  OPT_BACK = { x = 150, y = 626, w = 180, h = 56 },
  SYNC_UP = { x = 40, y = 632, w = 56, h = 44 },
  PICK_HOME = { x = 102, y = 632, w = 56, h = 44 },
  PICK_RELOAD = { x = 164, y = 632, w = 56, h = 44 },
  PICK_PREV = { x = 226, y = 632, w = 56, h = 44 },
  PICK_NEXT = { x = 288, y = 632, w = 56, h = 44 },
  PICK_NEW = { x = 350, y = 632, w = 90, h = 44 },
  SYNC_CHOOSE = { x = 40, y = 688, w = 250, h = 56 },
  SYNC_CANCEL = { x = 302, y = 688, w = 138, h = 56 },
  OPT_ROWS = {
    { key = "filter", y = 142 }, { key = "sort", y = 198 },
    { key = "incompat", y = 254 }, { key = "dest", y = 310 },
    { key = "syncfolder", y = 366 },
    { key = "lang", y = 422 }, { key = "theme", y = 478 },
  },
}
local function small_btn(ctx, g, r, label, enabled)
  local col = enabled == false and 8 or INK
  g:rect(r.x, r.y, r.w, r.h, { radius = 8, fill = true, color = PAPER })
  g:rect(r.x, r.y, r.w, r.h,
    { radius = 8, line_width = 2, color = col })
  draw_fit(ctx, g, r.x + r.w // 2, r.y + r.h // 2 - 11,
           tr(label), "small", r.w - 14,
           { bold = true, color = col })
end
local function draw_folder_icon(g, x, y, col, bg)
  g:rect(x, y + 6, 40, 30, { fill = true, color = col })
  g:polygon({ x, y + 6, x + 6, y - 4, x + 20, y - 4, x + 26, y + 6 },
            { fill = true, color = col })
  g:rect(x + 4, y + 12, 32, 20, { fill = true, color = bg })
end
local function draw_book_icon(g, x, y, col, bg, ext)
  g:rect(x + 4, y - 4, 32, 42, { fill = true, color = bg })
  g:rect(x + 4, y - 4, 32, 42, { line_width = 3, color = col })
  g:line(x + 11, y - 4, x + 11, y + 38,
         { line_width = 2, color = col })
  g:rect(x + 15, y + 22, 17, 12, { fill = true, color = col })
end

X.draw_gear = function(g, r)
  -- Engrane sin borde de boton: dientes gruesos, aro y centro.
  local cx, cy = r.x + r.w // 2, r.y + r.h // 2
  for _, d in ipairs({ {0,-19},{13,-13},{19,0},{13,13},
                       {0,19},{-13,13},{-19,0},{-13,-13} }) do
    g:rect(cx + d[1] - 5, cy + d[2] - 5, 10, 10,
           { fill = true, color = INK })
  end
  g:circle(cx, cy, 17, { fill = true, color = INK })
  g:circle(cx, cy, 8, { fill = true, color = PAPER })
  g:circle(cx, cy, 3, { fill = true, color = INK })
end
local function explorer_header(ctx, g, title, path, toggle)
  plate(g)
  draw_box_cloud(g, 66, 54, 22, INK, PAPER)
  draw_left(ctx, g, 112, 24, title, "medium", 196,
            { bold = true })
  -- Ruta por niveles tocable: cada segmento salta a ese nivel.
  X.crumb_rects = {}
  local crumbs = { { label = "/", level = 0 } }
  local stack = screen == "local" and X.local_stack or path_stack
  for i, item in ipairs(stack) do
    crumbs[#crumbs + 1] = { label = item.name, level = i }
  end
  if screen == "local" then
    crumbs[1].label = X.local_dest.store == "downloads"
      and "Downloads" or X.local_dest.store == "public"
      and "Public" or "AppFiles"
  end
  local cx = 112
  for _, crumb in ipairs(crumbs) do
    local label = crumb.label
    local w = math.min(150, math.max(34,
      text_width(ctx.fonts.small, label) + 18))
    if cx + w > 440 then break end
    g:rect(cx, 52, w, 30, { radius = 7, fill = true, color = PAPER })
    g:rect(cx, 52, w, 30, { radius = 7, line_width = 1, color = INK })
    draw_fit(ctx, g, cx + w // 2, 57, label, "small", w - 8,
             { bold = true })
    X.crumb_rects[#X.crumb_rects + 1] =
      { x = cx, y = 52, w = w, h = 30, level = crumb.level }
    cx = cx + w + 6
  end
  small_btn(ctx, g, B.LOGOUT, "Cerrar sesión")
  X.draw_gear(g, B.OPTIONS)
  draw_button(ctx, g, B.TOGGLE, toggle, { dark = true })
  draw_button(ctx, g, B.SYNC, "Sincronizar")
end
X.nav_btn = function(ctx, g, r, label, enabled)
  local col = enabled == false and 8 or INK
  local cx, cy = r.x + r.w // 2, r.y + r.h // 2
  -- Casita, recargar y X: solo simbolo, sin borde de boton
  -- (area tactil completa del rectangulo).
  if label == "home" then
    g:polygon({ cx - 17, cy - 1, cx, cy - 19, cx + 17, cy - 1 },
      { fill = true, color = col })
    g:rect(cx - 13, cy - 1, 26, 19, { fill = true, color = col })
    g:rect(cx - 4, cy + 7, 8, 11, { fill = true, color = PAPER })
    return
  elseif label == "reload" then
    -- Flecha circular clasica: arco grueso por segmentos y
    -- punta de flecha arriba a la derecha.
    local rad, prev = 15, nil
    for i = 0, 24 do
      local a = math.rad(-50 + i * 13)
      local x = cx + math.floor(rad * math.cos(a) + 0.5)
      local y = cy + math.floor(rad * math.sin(a) + 0.5)
      if prev then
        g:line(prev[1], prev[2], x, y,
               { line_width = 5, color = col })
      end
      prev = { x, y }
    end
    g:polygon({ cx + 4, cy - 22, cx + 20, cy - 18,
                cx + 11, cy - 5 }, { fill = true, color = col })
    return
  elseif label == "X" then
    g:line(cx - 11, cy - 11, cx + 11, cy + 11,
           { line_width = 6, color = col })
    g:line(cx + 11, cy - 11, cx - 11, cy + 11,
           { line_width = 6, color = col })
    return
  end
  g:rect(r.x, r.y, r.w, r.h, { radius = 8, fill = true, color = PAPER })
  g:rect(r.x, r.y, r.w, r.h,
    { radius = 8, line_width = 2, color = col })
  draw_fit(ctx, g, cx, r.y + 14, label,
           "medium", r.w - 6, { bold = true, color = col })
end
local function explorer_footer(ctx, g, page_now, pages)
  draw_fit(ctx, g, 240, 672, page_now .. " / " .. pages,
           "small", 120)
  X.nav_btn(ctx, g, B.HOME, "home")
  X.nav_btn(ctx, g, B.HIST_BACK, "<", X.nav_index > 1)
  X.nav_btn(ctx, g, B.HIST_FWD, ">",
          X.nav_index < #X.nav_history)
  X.nav_btn(ctx, g, B.RELOAD, "reload")
  X.nav_btn(ctx, g, B.PREV, "<<", page_now > 1)
  X.nav_btn(ctx, g, B.NEXT, ">>", page_now < pages)
  X.nav_btn(ctx, g, B.EXIT, "X")
end
local function entry_sub(e, local_view)
  if e.folder then return tr("Carpeta") end
  local parts = { human_size(e.size) }
  if e.app then
    parts[#parts + 1] = tr("App · instalar")
  elseif is_convertible(e.name) then
    parts[#parts + 1] = tr(ext_of(e.name) == "pdf"
      and "PDF · convertir" or "CBZ · convertir")
  elseif not e.book then
    parts[#parts + 1] = tr("No compatible")
  end
  if e.size > MAX_FILE then
    parts[#parts + 1] = tr("Supera el límite de la app")
  elseif e.size > DIRECT_MAX and not local_view then
    parts[#parts + 1] = tr("por partes")
  end
  if local_view then parts[#parts + 1] = tr("Subir") end
  return table.concat(parts, " · ")
end
local function draw_rows(ctx, g, list, page_now, local_view)
  if #list == 0 then
    draw_box_cloud(g, 240, 260, 44, INK, PAPER)
    draw_fit(ctx, g, 240, 360, tr("Sin resultados con este filtro"),
             "large", 420, { bold = true })
    draw_fit(ctx, g, 240, 402, tr("Carpetas siempre visibles"),
             "small", 420)
  end
  local first = (page_now - 1) * PAGE + 1
  for i = 0, PAGE - 1 do
    local e = list[first + i]
    if e then
      local y = ROW_Y + i * ROW_H
      local dim = not e.folder and not e.book
      local col = dim and 8 or INK
      if dim then
        -- Incompatible visible pero sombreado con trama gris.
        g:pattern(40, y + 2, 400, ROW_H - 8,
                  { kind = "dot", density = 10, color = 8 })
      end
      if e.folder then draw_folder_icon(g, 52, y + 12, INK, PAPER)
      else draw_book_icon(g, 52, y + 12, col, PAPER) end
      draw_left(ctx, g, 108, y + 6, e.name, "medium", 300,
                { bold = e.folder, color = col })
      draw_left(ctx, g, 108, y + 34, entry_sub(e, local_view),
                "small", 300, { color = col })
      draw_fit(ctx, g, 414, y + 14, "...",
               "large", 44, { bold = true, color = INK })
      draw_fit(ctx, g, 414, y + 38,
               e.folder and ">" or local_view and "^" or "v",
               "small", 44, { bold = true, color = col })
      g:line(52, y + ROW_H - 4, 428, y + ROW_H - 4,
             { line_width = 1, color = INK })
    end
  end
end
local function draw_browse(ctx, g)
  local path = current_path()
  if path == "" then path = "/" end
  explorer_header(ctx, g, current_name(), path, "En este lector")
  draw_rows(ctx, g, entries, page, false)
  explorer_footer(ctx, g, page,
    math.max(1, math.ceil(#entries / PAGE)))
end
local function draw_local(ctx, g)
  explorer_header(ctx, g, tr("En este lector"),
    X.dest_label(X.local_dest), "Nube")
  draw_rows(ctx, g, local_entries, local_page, true)
  explorer_footer(ctx, g, local_page,
    math.max(1, math.ceil(#local_entries / PAGE)))
end

local function filter_label()
  if X.filter_type == "books" then return "Libros" end
  if X.filter_type == "pdf" then return "PDF" end
  if X.filter_type == "manga" then return "Manga/CBZ" end
  if X.filter_type == "apps" then return "Apps" end
  return "Todos"
end
local function sort_label()
  if X.sort_mode == "size" then return "Tamaño" end
  if X.sort_mode == "date" then return "Fecha" end
  return "Nombre"
end
local function draw_options(ctx, g)
  plate(g)
  draw_box_cloud(g, 66, 54, 22, INK, PAPER)
  draw_left(ctx, g, 112, 34, tr("Opciones"), "large", 300,
            { bold = true })
  draw_left(ctx, g, 112, 78,
            tr("Filtro") .. " · " .. tr("Orden") .. " · "
            .. tr("Elegir carpeta"), "small", 320)
  local values = {
    filter = tr("Filtro") .. ": " .. tr(filter_label()),
    sort = tr("Orden") .. ": " .. tr(sort_label()),
    incompat = tr("No compatibles") .. ": "
      .. tr(X.show_incompat and "Mostrar" or "Ocultar"),
    dest = tr("Destino descarga") .. ": "
      .. X.dest_label(X.download_dest),
    syncfolder = tr("Carpeta sync") .. ": "
      .. ((ctx.state and ctx.state.sync_path)
        or "/dropboxink"),
    lang = tr("Idioma") .. ": " .. (lang == "es" and "ES" or "EN"),
    theme = tr(theme_label()),
  }
  for _, row in ipairs(B.OPT_ROWS) do
    draw_button(ctx, g, { x = 64, y = row.y, w = 352, h = 50 },
                values[row.key])
  end
  draw_button(ctx, g, B.OPT_BACK, "Volver", { dark = true })
end

X.draw_menu = function(ctx, g)
  plate(g)
  draw_box_cloud(g, 66, 54, 22, INK, PAPER)
  draw_left(ctx, g, 112, 34, tr(X.menu_title), "large", 320,
            { bold = true })
  for i, item in ipairs(X.menu_items) do
    local y = 118 + (i - 1) * 66
    if y > 610 then break end
    local label = tr(item.label)
    if item.checked then label = "✓ " .. label end
    draw_button(ctx, g, { x = 64, y = y, w = 352, h = 56 },
                label, { dark = item.checked })
  end
  draw_button(ctx, g, B.OPT_BACK, "Volver", { dark = true })
end
X.picker_title = function()
  if X.picker_kind == "download_dest" then
    return "Elegir destino de descarga" end
  if X.picker_kind == "sync_cloud" then
    return "Elegir carpeta de Dropbox" end
  if X.picker_kind == "sync_local" then
    return "Elegir carpeta local" end
  if X.picker_kind == "copy_dest" then return "Copiar a..." end
  if X.picker_kind == "move_dest" then return "Mover a..." end
  if X.picker_kind == "upload_dest" then return "Subir a..." end
  return "Elegir carpeta"
end
X.draw_picker = function(ctx, g)
  plate(g)
  draw_box_cloud(g, 66, 54, 22, INK, PAPER)
  draw_left(ctx, g, 112, 28, tr(X.picker_title()),
            "medium", 328, { bold = true })
  draw_left(ctx, g, 112, 58, tr("Ruta") .. ": " .. X.picker_label(),
            "small", 328)
  draw_left(ctx, g, 48, 94, tr("Navega y elige la carpeta"),
            "small", 384, { bold = true })
  if X.picker_notice then
    draw_left(ctx, g, 48, 116,
      tr(X.picker_notice == "public"
        and "Public no disponible: uso AppFiles"
        or "Downloads no disponible: uso AppFiles"),
      "small", 384, { bold = true })
  elseif X.picker_kind == "sync_cloud" then
    draw_left(ctx, g, 48, 116, tr("Destino local") .. ": "
      .. X.dest_label(X.sync_dest), "small", 384)
  elseif X.op_entry and (X.picker_kind == "copy_dest"
      or X.picker_kind == "move_dest"
      or X.picker_kind == "upload_dest") then
    draw_left(ctx, g, 48, 116, X.op_entry.name, "small", 384)
  end
  local first = (X.picker_page - 1) * B.PICK_PAGE + 1
  if #X.picker_entries == 0 then
    draw_fit(ctx, g, 240, 330, tr("Sin libros aquí"),
             "large", 400, { bold = true })
  end
  for i = 0, B.PICK_PAGE - 1 do
    local e = X.picker_entries[first + i]
    if e then
      local y = ROW_Y + i * ROW_H
      if e.unavailable then
        g:pattern(40, y + 2, 400, ROW_H - 8,
                  { kind = "dot", density = 10, color = 8 })
      end
      draw_folder_icon(g, 52, y + 12,
        e.unavailable and 8 or INK, PAPER)
      draw_left(ctx, g, 108, y + 10, e.name, "medium", 300,
                { bold = true, color = e.unavailable and 8 or INK })
      draw_left(ctx, g, 108, y + 38,
        e.unavailable
          and tr("No disponible en este firmware")
          or e.root and X.dest_label({ store = e.root, path = "" })
          or (X.picker_side == "cloud" and e.path
            or X.dest_label({ store = X.picker_local.store,
              path = e.path })), "small", 300)
      draw_fit(ctx, g, 420, y + 14, ">", "large", 40,
               { bold = true })
      g:line(52, y + ROW_H - 4, 428, y + ROW_H - 4,
             { line_width = 1, color = INK })
    end
  end
  local pages = math.max(1, math.ceil(#X.picker_entries / B.PICK_PAGE))
  draw_fit(ctx, g, 240, 602, X.picker_page .. " / " .. pages,
           "small", 120)
  local depth = #X.picker_stack
  X.nav_btn(ctx, g, B.SYNC_UP, "<", depth > 0)
  X.nav_btn(ctx, g, B.PICK_HOME, "home")
  X.nav_btn(ctx, g, B.PICK_RELOAD, "reload")
  X.nav_btn(ctx, g, B.PICK_PREV, "<<", X.picker_page > 1)
  X.nav_btn(ctx, g, B.PICK_NEXT, ">>", X.picker_page < pages)
  if not (X.picker_side == "local"
      and X.picker_local.store == "appfiles") then
    small_btn(ctx, g, B.PICK_NEW, "Nueva carpeta")
  end
  draw_button(ctx, g, B.SYNC_CHOOSE, "Elegir esta carpeta",
              { dark = true })
  draw_button(ctx, g, B.SYNC_CANCEL, "Cancelar")
end

local BTN_YES = { x = 64, y = 470, w = 160, h = 60 }
local BTN_NO = { x = 256, y = 470, w = 160, h = 60 }
local function draw_center_box(ctx, g, title, lines, yes, no)
  plate(g)
  -- Muchas lineas (instrucciones): logo/titulo mas arriba
  -- para que el texto no pise los botones.
  local many = #lines > 4
  draw_box_cloud(g, 240, many and 150 or 200, many and 44 or 56,
    INK, PAPER)
  draw_fit(ctx, g, 240, many and 240 or 300, tr(title),
    "large", 420, { bold = true })
  for i, line in ipairs(lines) do
    draw_fit(ctx, g, 240,
      (many and 278 or 340) + (i - 1) * (many and 27 or 30),
      line, "medium", 420)
  end
  if yes then draw_button(ctx, g, BTN_YES, yes, { dark = true }) end
  if no then draw_button(ctx, g, BTN_NO, no) end
end
local function draw_busy(ctx, g)
  plate(g)
  draw_box_cloud(g, 240, 230, 64, INK, PAPER)
  draw_fit(ctx, g, 240, 340, tr(busy_msg or "..."),
           "large", 420, { bold = true })
  if busy_msg == "Descargando..." and dl_name then
    draw_fit(ctx, g, 240, 392, dl_name, "small", 420)
    draw_fit(ctx, g, 240, 420,
             tr("Destino") .. ": " .. X.dl_dest_label, "small", 420)
    local frac = dl_size > 0
      and math.min(1, dl_got / dl_size) or 0
    g:rect(90, 440, 300, 26, { radius = 8, fill = true, color = PAPER })
    g:rect(90, 440, 300, 26, { radius = 8, line_width = 3, color = INK })
    if frac > 0 then
      g:rect(94, 444, math.floor(292 * frac), 18,
             { radius = 5, fill = true, color = INK })
    end
    draw_fit(ctx, g, 240, 482,
             human_size(dl_got) .. " / " .. human_size(dl_size),
             "medium", 300)
    draw_button(ctx, g, { x = 170, y = 560, w = 140, h = 52 },
                "Cancelar")
  end
  if busy_msg == "Convirtiendo con CloudConvert..." then
    draw_button(ctx, g, { x = 170, y = 560, w = 140, h = 52 },
                "Cancelar")
  end
  if busy_msg == "Subiendo..." and up_name then
    draw_fit(ctx, g, 240, 392, up_name, "small", 420)
    local frac = up_size > 0
      and math.min(1, up_sent / up_size) or 0
    g:rect(90, 440, 300, 26, { radius = 8, fill = true, color = PAPER })
    g:rect(90, 440, 300, 26, { radius = 8, line_width = 3, color = INK })
    if frac > 0 then
      g:rect(94, 444, math.floor(292 * frac), 18,
             { radius = 5, fill = true, color = INK })
    end
    draw_fit(ctx, g, 240, 482,
             human_size(up_sent) .. " / " .. human_size(up_size),
             "medium", 300)
    draw_button(ctx, g, { x = 170, y = 560, w = 140, h = 52 },
                "Cancelar")
  end
end

----------------------------------------------------------------------
-- Entrada de codigo con teclado del firmware
----------------------------------------------------------------------
local function ask_code(ctx)
  local ok, ed = pcall(function()
    return ctx.input:edit({
      rect = { x = 40, y = 60, w = W - 80, h = 48 },
      text = "", multiline = false, max_chars = 200,
      enter = "done",
      placeholder = tr("Pega o teclea el código de Dropbox"),
      on_end = function(_, v, how)
        if how == "enter" and type(v) == "string" then
          local code = v:gsub("%s+", "")
          if code ~= "" then exchange_code(ctx, code) return end
        end
        refresh(ctx)
      end,
    })
  end)
  if not ok or not ed then
    show_error(ctx, "El teclado no se pudo abrir",
      "Inténtalo de nuevo en un momento",
      function() back_to_login(ctx) end)
  end
end

----------------------------------------------------------------------
-- Ciclo de vida e entrada
----------------------------------------------------------------------
function on_load(ctx)
  _ctx = ctx
  X.cc_pending_load(ctx)
  detect_lang(ctx)
  load_explorer_state(ctx)
  apply_theme(ctx)
  load_scopes(ctx)
  local had_refresh = load_refresh(ctx)
  if load_attempt(ctx) then
    -- Reautorizacion (o login) en curso: mismo QR/verifier,
    -- directo a leer el codigo, accion pendiente intacta.
    page = 1
    new_login(ctx)
  elseif X.cc_load_job(ctx) and X.cc_key(ctx) then
    -- Conversion ya pagada sin descargar: ofrecer reanudar
    -- el mismo job al abrir, sin gastar otro credito.
    local state = X.cc_load_job(ctx)
    pending_book = state.book
    confirm_kind = "cloudconvert"
    confirm_title = "Reanudar descarga"
    confirm_lines = { state.book.name,
      tr("Ya hay una conversión guardada"),
      tr("No se gastará otro crédito") }
    confirm_yes = "Reanudar descarga"
    confirm_no = "Cancelar"
    screen = "confirm"
    refresh(ctx)
  elseif had_refresh then
    path_stack, page = {}, 1
    X.nav_history, X.nav_index = {}, 0
    push_history("cloud")
    list_folder(ctx, "")
  else
    new_login(ctx)
  end
end
function on_resume(ctx)
  detect_lang(ctx)
  apply_theme(ctx)
  refresh(ctx, true)
end
function on_draw(ctx, g)
  apply_theme(ctx)
  if screen == "login" then draw_login(ctx, g)
  elseif screen == "browse" then draw_browse(ctx, g)
  elseif screen == "local" then draw_local(ctx, g)
  elseif screen == "options" then draw_options(ctx, g)
  elseif screen == "menu" then X.draw_menu(ctx, g)
  elseif screen == "picker" or screen == "syncpick" then
    X.draw_picker(ctx, g)
  elseif screen == "busy" then draw_busy(ctx, g)
  elseif screen == "confirm" then
    draw_center_box(ctx, g, confirm_title or "Ya existe en el lector",
      confirm_lines, confirm_yes, confirm_no)
  elseif screen == "reauth" then
    draw_center_box(ctx, g, "Permiso de escritura",
      { tr("Para subir hay que reautorizar una vez"),
        tr("Tu sesión y ajustes se conservan") },
      "Reautorizar", "Cancelar")
  elseif screen == "syncplan" then
    local plan = sync_plan or { downloads = {}, uploads = {},
      conflicts = {} }
    local lines = {
      (plan.folder_name or current_name()) .. " -> "
        .. (plan.local_label or DEST_DIR),
      #plan.downloads .. " " .. tr("bajar") .. " · "
        .. #plan.uploads .. " " .. tr("subir"),
      #plan.conflicts .. " " .. tr("conflictos") }
    if #(plan.converts or {}) > 0 then
      lines[#lines + 1] = tr("PDF/CBZ para convertir")
        .. ": " .. #plan.converts
      lines[#lines + 1] = tr("No se descarga el original")
    end
    if #plan.conflicts > 0 then
      lines[#lines + 1] = tr("Conflictos: no se tocan")
    end
    if #plan.downloads + #plan.uploads
        + #(plan.converts or {}) == 0 then
      lines[#lines + 1] = tr("Nada que sincronizar")
    end
    draw_center_box(ctx, g, "Sincronizar carpeta", lines,
      "Sincronizar ahora", "Cancelar")
  elseif screen == "syncdone" then
    local r = sync_result or {}
    local lines = {}
    if (r.dl or 0) + (r.up or 0) + (r.converted or 0) == 0
        and (r.pending or 0) == 0
        and (r.conflicts or 0) == 0
        and (r.failures or 0) == 0 then
      lines[#lines + 1] = tr("Sin cambios: ya estaba sincronizado")
    end
    lines[#lines + 1] = (r.folder_name or "Dropboxink")
      .. " <-> " .. (r.local_label or "")
    if #(r.dl_names or {}) > 0 then
      lines[#lines + 1] = tr("Bajó") .. ": "
        .. table.concat(r.dl_names, ", ") end
    if #(r.conv_names or {}) > 0 then
      lines[#lines + 1] = tr("Convertidos") .. ": "
        .. table.concat(r.conv_names, ", ") end
    if #(r.up_names or {}) > 0 then
      lines[#lines + 1] = tr("Subió") .. ": "
        .. table.concat(r.up_names, ", ") end
    if (r.conflicts or 0) > 0 then
      lines[#lines + 1] = tr("conflictos") .. ": "
        .. table.concat(r.conflict_names or {}, ", ")
        .. " (" .. tr("Conflictos: no se tocan") .. ")" end
    if r.local_fallback then
      lines[#lines + 1] = tr(r.local_fallback == "public"
        and "Public no disponible: uso AppFiles"
        or "Downloads no disponible: uso AppFiles") end
    if (r.pending or 0) > 0 then
      if r.quota then
        lines[#lines + 1] = tr("Cuota gratis agotada hoy")
      elseif r.no_key then
        lines[#lines + 1] =
          tr("Sin convertir: falta clave CloudConvert")
      end
      lines[#lines + 1] = tr("Pendientes sin convertir")
        .. ": " .. table.concat(r.pending_names or {}, ", ")
      lines[#lines + 1] = tr("Reanuda al sincronizar después")
      lines[#lines + 1] = tr("Sin descargar el original")
    end
    if (r.failures or 0) > 0 then
      lines[#lines + 1] = (r.failures) .. " "
        .. tr("fallos") end
    while #lines > 6 do table.remove(lines, 2) end
    draw_center_box(ctx, g, "¡Sincronizado!", lines,
      "Volver", "Cambiar carpeta")
  elseif screen == "updone" then
    draw_center_box(ctx, g, "¡Subido!",
      { up_name or "", tr("Quedó en la microSD") },
      "Volver", nil)
  elseif screen == "done" then
    local lines = { dl_name or "",
      tr("Destino") .. ": " .. X.dl_dest_label }
    if X.dl_book and X.dl_book.app then
      lines[#lines + 1] = tr("Ábrelo en Archivos > Todo e instala")
      lines[#lines + 1] =
        tr("Actualiza sin perder sesión ni ajustes")
    elseif X.dl_book and not X.dl_book.readable then
      lines[#lines + 1] = tr("Este formato necesita conversión")
      lines[#lines + 1] = tr("Convierte PDF/CBZ a XTC o EPUB")
    elseif X.dl_public_ok then
      lines[#lines + 1] = tr("Busca en Biblioteca o Archivos")
    else
      lines[#lines + 1] =
        tr("Si no aparece: Archivos > AppFiles > dropboxink")
      lines[#lines + 1] =
        tr("Ábrelo una vez o muévelo por USB")
    end
    draw_center_box(ctx, g, "¡Descargado!", lines,
      X.dl_open_id and "Abrir libro" or nil, "Volver")
  elseif screen == "logout" then
    draw_center_box(ctx, g, "Cerrar sesión",
      { tr("Cerrar sesión borra el acceso guardado") },
      "Sí, cerrar", "Cancelar")
  elseif screen == "notice" then
    draw_center_box(ctx, g, "Borra el archivo del código",
      { tr("No pude borrarlo; bórralo tú de la microSD"),
        CODE_PATH }, "Continuar", nil)
  elseif screen == "error" then
    local lines = { tr(err_msg or "") }
    for _, line in ipairs(err_lines or {}) do
      lines[#lines + 1] = line
    end
    draw_center_box(ctx, g, err_title or "Error de Dropbox",
      lines, "Reintentar", "Volver")
  end
end

local function in_rect(ev, r)
  return ev.x >= r.x and ev.x < r.x + r.w
     and ev.y >= r.y and ev.y < r.y + r.h
end
function on_input(ctx, ev)
  if ev.type ~= "pointer" then return true end
  if not (ev.phase == "up" and ev.gesture == "tap") then
    return true
  end
  if screen == "login" then
    if pending_write_action
        and in_rect(ev, BTN_CANCEL_AUTH) then
      clear_attempt(ctx)
      if refresh_token then list_folder(ctx, current_path())
      else new_login(ctx, true) end
    elseif in_rect(ev, BTN_FILE) then read_code_file(ctx)
    elseif in_rect(ev, BTN_CODE) then ask_code(ctx)
    elseif in_rect(ev, BTN_NEWQR) then new_login(ctx, true)
    elseif ev.y >= 724 and ev.y < 766 then
      if ev.x >= 64 and ev.x < 144 then set_lang(ctx, "es")
      elseif ev.x >= 152 and ev.x < 232 then set_lang(ctx, "en")
      elseif ev.x >= 248 and ev.x < 416 then cycle_theme(ctx) end
    end
  elseif screen == "browse" or screen == "local" then
    local is_local = screen == "local"
    if in_rect(ev, B.TOGGLE) then
      if is_local then
        push_history("cloud")
        screen = "browse" refresh(ctx)
      else
        push_history("local")
        load_local(ctx)
      end
    elseif in_rect(ev, B.SYNC) then X.quick_sync(ctx)
    elseif in_rect(ev, B.LOGOUT) then
      screen = "logout" refresh(ctx)
    elseif in_rect(ev, B.RELOAD) then
      if is_local then load_local(ctx, true)
      else list_folder(ctx, current_path(), true) end
    elseif in_rect(ev, B.HOME) then go_home(ctx)
    elseif in_rect(ev, B.HIST_BACK) then
      restore_history(ctx, -1)
    elseif in_rect(ev, B.HIST_FWD) then
      restore_history(ctx, 1)
    elseif in_rect(ev, B.OPTIONS) then
      screen = "options" refresh(ctx)
    elseif in_rect(ev, B.EXIT) then ctx:quit()
    elseif in_rect(ev, B.PREV) then
      if is_local and local_page > 1 then
        local_page = local_page - 1 refresh(ctx)
      elseif not is_local and page > 1 then
        page = page - 1 refresh(ctx)
      end
    elseif in_rect(ev, B.NEXT) then
      if is_local
          and local_page < math.ceil(#local_entries / PAGE) then
        local_page = local_page + 1 refresh(ctx)
      elseif not is_local
          and page < math.ceil(#entries / PAGE) then
        page = page + 1 refresh(ctx)
      end
    elseif ev.y >= 52 and ev.y < 82 then
      for _, crumb in ipairs(X.crumb_rects) do
        if in_rect(ev, crumb) then
          if is_local and crumb.level == 0 then
            X.open_menu(ctx, "local_root", "Carpeta local", {
              { label = "AppFiles/dropboxink", value = "appfiles",
                checked = X.local_dest.store == "appfiles" },
              { label = "Downloads/Dropboxink", value = "downloads",
                checked = X.local_dest.store == "downloads" },
              { label = "Public/Dropboxink", value = "public",
                checked = X.local_dest.store == "public" },
            }, "local")
          elseif is_local then
            while #X.local_stack > crumb.level do
              table.remove(X.local_stack) end
            local top = X.local_stack[#X.local_stack]
            X.local_dest.path = top and top.path or ""
            local_page = 1
            push_history("local")
            load_local(ctx, true)
          else
            while #path_stack > crumb.level do
              table.remove(path_stack) end
            page = 1
            push_history("cloud")
            list_folder(ctx, current_path())
          end
          break
        end
      end
    elseif ev.y >= ROW_Y and ev.y < ROW_Y + PAGE * ROW_H then
      local row = math.floor((ev.y - ROW_Y) / ROW_H)
      if is_local then
        local e = local_entries[(local_page - 1) * PAGE + row + 1]
        if e and ev.x >= 392 then
          X.open_file_menu(ctx, e, "local")
        elseif e and e.folder then
          X.local_stack[#X.local_stack + 1] =
            { path = e.path, name = e.name }
          X.local_dest = { store = e.store or X.local_dest.store,
            path = e.path }
          local_page = 1
          push_history("local")
          load_local(ctx, true)
        elseif e then ask_upload(ctx, e) end
      else
        local e = entries[(page - 1) * PAGE + row + 1]
        if e and ev.x >= 392 then
          X.open_file_menu(ctx, e, "browse")
        elseif e and e.folder then
          path_stack[#path_stack + 1] =
            { path = e.path, name = e.name }
          page = 1
          push_history("cloud")
          list_folder(ctx, e.path)
        elseif e then
          ask_download(ctx, e)
        end
      end
    end
  elseif screen == "options" then
    if in_rect(ev, B.OPT_BACK) then
      local item = X.nav_history[X.nav_index]
      if item and item.view == "local" then load_local(ctx, true)
      else screen = "browse" refresh(ctx) end
    else
      for _, row in ipairs(B.OPT_ROWS) do
        if in_rect(ev, { x = 64, y = row.y, w = 352, h = 50 }) then
          if row.key == "filter" then
            X.open_menu(ctx, "filter", "Filtro", {
              { label = "Todos", value = "all",
                checked = X.filter_type == "all" },
              { label = "Libros", value = "books",
                checked = X.filter_type == "books" },
              { label = "PDF", value = "pdf",
                checked = X.filter_type == "pdf" },
              { label = "Manga/CBZ", value = "manga",
                checked = X.filter_type == "manga" },
              { label = "Apps", value = "apps",
                checked = X.filter_type == "apps" },
            }, "options")
          elseif row.key == "sort" then
            X.open_menu(ctx, "sort", "Orden", {
              { label = "Nombre", value = "name",
                checked = X.sort_mode == "name" },
              { label = "Tamaño", value = "size",
                checked = X.sort_mode == "size" },
              { label = "Fecha", value = "date",
                checked = X.sort_mode == "date" },
            }, "options")
          elseif row.key == "incompat" then
            X.open_menu(ctx, "incompat", "No compatibles", {
              { label = "Mostrar", value = "show",
                checked = X.show_incompat },
              { label = "Ocultar", value = "hide",
                checked = not X.show_incompat },
            }, "options")
          elseif row.key == "dest" then
            X.start_picker(ctx, "download_dest", "local",
              "options", X.download_dest)
          elseif row.key == "syncfolder" then
            X.start_sync_selector_v5(ctx)
          elseif row.key == "lang" then
            X.open_menu(ctx, "lang", "Idioma", {
              { label = "ES", value = "es", checked = lang == "es" },
              { label = "EN", value = "en", checked = lang == "en" },
            }, "options")
          elseif row.key == "theme" then
            X.open_menu(ctx, "theme", "Opciones", {
              { label = "Tema: Auto", value = "auto",
                checked = theme_setting == "auto" },
              { label = "Tema: Claro", value = "light",
                checked = theme_setting == "light" },
              { label = "Tema: Oscuro", value = "dark",
                checked = theme_setting == "dark" },
              { label = "Tema: Sistema", value = "sys",
                checked = theme_setting == "sys" },
            }, "options")
          end
          break
        end
      end
    end
  elseif screen == "menu" then
    if in_rect(ev, B.OPT_BACK) then
      screen = X.menu_return refresh(ctx)
    elseif ev.y >= 118 then
      local idx = math.floor((ev.y - 118) / 66) + 1
      local item = X.menu_items[idx]
      if item and ev.y < 118 + (idx - 1) * 66 + 56 then
        X.menu_choose(ctx, item)
      end
    end
  elseif screen == "picker" or screen == "syncpick" then
    if in_rect(ev, B.SYNC_UP) and #X.picker_stack > 0 then
      table.remove(X.picker_stack)
      if X.picker_side == "local" then
        local top = X.picker_stack[#X.picker_stack]
        X.picker_local.path = top and top.path or ""
      end
      X.picker_load(ctx)
    elseif in_rect(ev, B.PICK_HOME) then
      X.picker_stack = {}
      if X.picker_side == "local" then
        X.picker_local = { store = X.picker_local.store,
          path = "" }
      end
      X.picker_load(ctx)
    elseif in_rect(ev, B.PICK_RELOAD) then
      X.picker_load(ctx)
    elseif in_rect(ev, B.PICK_NEW)
        and not (X.picker_side == "local"
          and X.picker_local.store == "appfiles") then
      X.picker_create(ctx)
    elseif in_rect(ev, B.PICK_PREV) and X.picker_page > 1 then
      X.picker_page = X.picker_page - 1 refresh(ctx)
    elseif in_rect(ev, B.PICK_NEXT)
        and X.picker_page < math.ceil(#X.picker_entries / B.PICK_PAGE) then
      X.picker_page = X.picker_page + 1 refresh(ctx)
    elseif in_rect(ev, B.SYNC_CHOOSE) then
      if X.picker_side == "local" then
        local fellback
        X.picker_local, fellback =
          X.resolve_dest(ctx, X.picker_local)
        if fellback then X.picker_notice = fellback end
      end
      X.picker_choose(ctx)
    elseif in_rect(ev, B.SYNC_CANCEL) then
      if X.picker_kind == "sync_local" then
        X.start_picker(ctx, "sync_cloud", "cloud",
          X.picker_return, X.picker_stack)
      elseif X.picker_return == "local" then
        load_local(ctx, true)
      elseif X.picker_return == "options" then
        screen = "options" refresh(ctx)
      else
        screen = "browse" refresh(ctx)
      end
    elseif ev.y >= ROW_Y and ev.y < ROW_Y + B.PICK_PAGE * ROW_H then
      local row = math.floor((ev.y - ROW_Y) / ROW_H)
      local e = X.picker_entries[(X.picker_page - 1) * B.PICK_PAGE + row + 1]
      if e then
        if e.root then
          X.picker_local = { store = e.root, path = "" }
          X.picker_stack = {}
        elseif X.picker_side == "local" then
          X.picker_local.path = e.path
          X.picker_stack[#X.picker_stack + 1] =
            { path = e.path, name = e.name }
        else
          X.picker_stack[#X.picker_stack + 1] =
            { path = e.path, name = e.name }
        end
        X.picker_load(ctx)
      end
    end
  elseif screen == "confirm" then
    if in_rect(ev, BTN_YES) then
      if confirm_kind == "op_done" then
        if X.op_view == "local" then load_local(ctx, true)
        else list_folder(ctx, current_path(), true) end
      elseif confirm_kind == "op" then
        local a = X.op_pending
        if a.view == "local" then
          X.execute_op_descriptor(ctx, a)
        else
          ensure_write(ctx, a, function()
            X.execute_op_descriptor(ctx, a) end)
        end
      elseif confirm_kind == "upload" then
        do_upload_checked(ctx, pending_local, X.pending_dest)
      elseif confirm_kind == "overwrite_up" then
        upload_file(ctx, pending_local, X.pending_dest,
          "overwrite")
      elseif confirm_kind == "cc_help" then
        confirm_no = "Cancelar"
        X.read_cc_key_file(ctx, pending_book)
      elseif confirm_kind == "sync_convert" then
        -- Con clave: convertir. Sin clave: sincronizar el
        -- resto y dejar PDF/CBZ pendientes persistentes.
        sync_plan.convert_decision = X.cc_key(ctx) and true
          or false
        X.run_sync(ctx)
      elseif confirm_kind == "cloudconvert" then
        confirm_no = "Cancelar"
        X.cc_run(ctx, pending_book)
      elseif confirm_kind == "download_warn" then
        proceed_download(ctx, pending_book)
      elseif confirm_kind == "large" then
        local exists = X.dest_exists(ctx, X.download_dest,
          safe_name(pending_book.name))
        if exists then
          confirm_kind = "overwrite_dl"
          confirm_title = "Ya existe en el lector"
          confirm_lines = { pending_book.name,
            tr("¿Sobrescribirlo?"),
            tr("Destino") .. ": " .. X.dest_label(X.download_dest) }
          confirm_yes = "Sobrescribir"
          refresh(ctx)
        else download(ctx, pending_book) end
      else download(ctx, pending_book) end
    elseif in_rect(ev, BTN_NO) then
      if confirm_kind == "sync_convert" then
        if X.cc_key(ctx) then
          -- Dejar pendientes: sync del resto sin originales.
          sync_plan.convert_decision = false
          X.run_sync(ctx)
        else
          screen = "browse" refresh(ctx)
        end
      elseif confirm_kind == "cc_help" then
        confirm_no = "Cancelar"
        X.ask_cc_key(ctx, pending_book)
      elseif confirm_kind == "cloudconvert" then
        if confirm_no == "Cancelar" then
          if refresh_token then
            list_folder(ctx, current_path())
          else new_login(ctx) end
        else
          confirm_no = "Cancelar"
          X.ask_cc_help(ctx, pending_book)
        end
      elseif confirm_kind == "op" or confirm_kind == "op_done" then
        if X.op_view == "local" then load_local(ctx, true)
        else screen = "browse" refresh(ctx) end
      else
        screen = (confirm_kind == "upload"
          or confirm_kind == "overwrite_up")
          and "local" or "browse"
        refresh(ctx)
      end
    end
  elseif screen == "reauth" then
    if in_rect(ev, BTN_YES) then
      -- Nuevo intento con scope de escritura, persistido ya:
      -- si la app se cierra en USB, al volver es el mismo QR.
      clear_pkce(ctx)
      attempt_scope = SCOPES
      new_login(ctx)
    elseif in_rect(ev, BTN_NO) then
      pending_write_action, attempt_scope = nil, nil
      if attempt_return == "local" then load_local(ctx, true)
      elseif attempt_return == "syncpick" then
        screen = "syncpick" refresh(ctx)
      else screen = "browse" refresh(ctx) end
    end
  elseif screen == "syncplan" then
    if in_rect(ev, BTN_YES) then X.run_sync(ctx)
    elseif in_rect(ev, BTN_NO) then X.start_sync_selector_v5(ctx)
    end
  elseif screen == "syncdone" or screen == "updone" then
    if in_rect(ev, BTN_YES) then
      if screen == "updone" then load_local(ctx)
      else list_folder(ctx, current_path()) end
    elseif screen == "syncdone" and in_rect(ev, BTN_NO) then
      X.start_sync_selector_v5(ctx)
    end
  elseif screen == "done" then
    if X.dl_open_id and in_rect(ev, BTN_YES) then
      local opened = false
      pcall(function()
        opened = ctx.system:open("book", { id = X.dl_open_id })
      end)
      if not opened then
        show_error(ctx, "Error del lector",
          "Ábrelo una vez y revisa Biblioteca",
          function() screen = "done" refresh(ctx) end,
          { X.dl_dest_label })
      end
    elseif in_rect(ev, BTN_NO) then
      screen = "browse" refresh(ctx)
    end
  elseif screen == "logout" then
    if in_rect(ev, BTN_YES) then logout(ctx)
    elseif in_rect(ev, BTN_NO) then
      screen = "browse" refresh(ctx)
    end
  elseif screen == "notice" then
    if in_rect(ev, BTN_YES) then
      if pending_write_action and has_write() then
        execute_pending(ctx)
      else list_folder(ctx, current_path()) end
    end
  elseif screen == "error" then
    if in_rect(ev, BTN_YES) and err_retry then err_retry()
    elseif in_rect(ev, BTN_NO) then
      if refresh_token and access_token then
        screen = "browse" refresh(ctx)
      else back_to_login(ctx) end
    end
  elseif screen == "busy" and (busy_msg == "Descargando..."
      or busy_msg == "Subiendo..."
      or busy_msg == "Convirtiendo con CloudConvert...") then
    if in_rect(ev, { x = 170, y = 560, w = 140, h = 52 }) then
      dl_cancelled = true
      if X.cc_cancel then X.cc_cancel() end
      if dl_job and dl_job.cancel then
        pcall(dl_job.cancel, dl_job)
      end
      dl_job = nil
      if busy_msg == "Descargando..."
          or busy_msg == "Convirtiendo con CloudConvert..." then
        if X.cc_downloading or X.cc_job_id then
          -- Cancelar la descarga convertida conserva el
          -- parcial y el job para reanudar sin otro credito.
          X.cc_downloading = false
          pcall(function()
            ctx.files:remove("parte-dropbox.tmp") end)
        else
          pcall(function() ctx.files:remove(dl_name) end)
          pcall(function()
            ctx.files:remove("parte-dropbox.tmp") end)
        end
        screen = "browse"
      else
        screen = "local"
      end
      refresh(ctx)
    end
  end
  return true
end

----------------------------------------------------------------------
-- Ganchos de prueba (sin interfaz, sin tokens)
----------------------------------------------------------------------
function __dropboxink_debug()
  local names = {}
  for _, e in ipairs(entries) do
    names[#names + 1] = (e.folder and "d:" or "f:") .. e.name
  end
  return { screen = screen, lang = lang, dark = dark,
           theme = theme_setting, page = page,
           entries = table.concat(names, ","),
           has_refresh = refresh_token ~= nil,
           has_access = access_token ~= nil,
           login_url = login_url or "",
           verifier_len = #(pkce_verifier or ""),
           qr_w = qr_w, qr_scale = qr_scale,
           qr_size = qr_size, qr_box = qr_box,
           pkce_created = pkce_created or 0,
           dl_name = dl_name or "", dl_got = dl_got,
           last_timeout = last_timeout,
           last_save_name = last_save_name,
           dest_ok = dest_ok, dest_dir = DEST_DIR,
           code_file = CODE_PATH,
           code_file_clean = code_file_clean,
           scopes = granted_scopes, has_write = has_write(),
           confirm_kind = confirm_kind or "",
           local_entries = (function()
             local n = {}
             for _, e in ipairs(local_entries) do
               n[#n + 1] = e.name end
             return table.concat(n, ",") end)(),
           pending_kind = pending_write_action
             and pending_write_action.kind or "",
           attempt_scope = attempt_scope or "",
           sync_dl = sync_plan and #sync_plan.downloads or -1,
           sync_up = sync_plan and #sync_plan.uploads or -1,
           sync_conf = sync_plan and #sync_plan.conflicts or -1,
           filter_type = X.filter_type, sort_mode = X.sort_mode,
           show_incompat = X.show_incompat, dest_pref = X.dest_pref,
           nav_index = X.nav_index, nav_count = #X.nav_history,
           current_path = current_path(),
           sync_path = X.picker_side == "cloud"
             and X.picker_cloud_path()
             or (X.chosen_cloud_path or sync_current_path()),
           sync_local_dest = X.sync_local_dest,
           download_dest = X.dest_label(X.download_dest),
           sync_dest = X.dest_label(X.sync_dest),
           local_path = X.dest_label(X.local_dest),
           picker_kind = X.picker_kind or "",
           picker_path = X.picker_label(),
           menu_kind = X.menu_kind or "",
           last_op = X.last_op or "",
           dl_dest_label = X.dl_dest_label,
           dl_public_ok = X.dl_public_ok,
           public_files = (function()
             local names = {}
             if X.fake_public then
               for folder, obj in pairs(X.fake_public) do
                 for name in pairs(obj._files or {}) do
                   names[#names + 1] = folder .. "/" .. name
                 end
               end
             end
             table.sort(names)
             return table.concat(names, ",") end)(),
           direct_max = DIRECT_MAX,
           sync_convert_pdf = X.sync_convert_pdf,
           sync_result_dl = sync_result
             and table.concat(sync_result.dl_names or {}, ",")
             or "",
           sync_result_up = sync_result
             and table.concat(sync_result.up_names or {}, ",")
             or "",
           sync_result_conv = sync_result
             and table.concat(sync_result.conv_names or {}, ",")
             or "",
           sync_pdf_warn = sync_result
             and sync_result.pdf_warn or -1,
           sync_converts = sync_plan
             and #(sync_plan.converts or {}) or -1,
           sync_pending = X.sync_pending_count,
           sync_pending_names = X.sync_pending_names,
           sync_result_pending = sync_result
             and table.concat(
               sync_result.pending_names or {}, ",") or "",
           sync_quota = sync_result
             and sync_result.quota or false,
           cc_key_file = X.CC_KEY_PATH,
           cc_job_id = X.cc_job_id or "",
           cc_offset = X.cc_offset or 0,
           picker_notice = X.picker_notice or "",
           sync_fallback = sync_result
             and sync_result.local_fallback or "" }
end
function __dropboxink_safe_name(name)
  return safe_name(name)
end
function __dropboxink_cc_parse(text)
  local key, state = X.cc_parse_key(text)
  return { ok = key ~= nil, len = key and #key or 0,
           state = state or "" }
end
function __dropboxink_fake_public()
  X.fake_public = {}
  for _, name in ipairs({ "Downloads", "Public" }) do
    local obj = { _files = {} }
    function obj:write(path, data) self._files[path] = data end
    function obj:append(path, data)
      self._files[path] = (self._files[path] or "") .. data end
    function obj:exists(path) return self._files[path] ~= nil end
    function obj:size(path)
      return self._files[path] and #self._files[path] or nil end
    function obj:read(path, pos, len)
      return (self._files[path] or ""):sub(pos + 1, pos + len) end
    function obj:remove(path) self._files[path] = nil end
    function obj:list(prefix)
      local out = {}
      for path, data in pairs(self._files) do
        if not prefix or path:sub(1, #prefix + 1) == prefix .. "/" then
          out[#out + 1] = { name = path, size = #data }
        end
      end
      return out
    end
    X.fake_public[name] = obj
  end
  return true
end
function __dropboxink_busy()
  show_busy(_ctx, "Cargando carpeta...")
  return true
end
function __dropboxink_mock(queue)
  mock_queue = queue
  return true
end
function __dropboxink_reload(ctx)
  -- ctx no llega desde lua_eval; se usa el guardado en on_load
  return false
end
