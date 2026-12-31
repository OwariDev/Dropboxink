#!/usr/bin/env python3
"""Pruebas de Dropboxink v0.5.9 en inkemu con red simulada.
Uso: python tools/test_app.py  (requiere inkemu instalado)
La red se inyecta con __dropboxink_mock: cola de respuestas
Dropbox falsas; nunca se usa la cuenta real."""
import json, pathlib, sys
from inkemu import Emu

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP, SHOTS = ROOT / "app", ROOT / "shots"
SHOTS.mkdir(exist_ok=True)
fails = []
def check(cond, label):
    print(("OK  " if cond else "FAIL") + " " + label)
    if not cond: fails.append(label)
def texts(emu):
    return " | ".join(t.get("text", "") for t in emu.texts())
def dbg(emu):
    return emu.lua_eval("return __dropboxink_debug()")
def lua_str(s):
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"
def mock(emu, responses):
    """responses: lista de dicts status/body/saved_body"""
    items = []
    for r in responses:
        parts = [f"status={r.get('status', 200)}"]
        if "body" in r:
            body = r["body"] if isinstance(r["body"], str) \
                else json.dumps(r["body"])
            parts.append("body=" + lua_str(body))
        if "saved_body" in r:
            parts.append("saved_body=" + lua_str(r["saved_body"]))
        if "saved_len" in r:
            parts.append("saved_body=string.rep('E',"
                         + str(r["saved_len"]) + ")")
        if r.get("err"):
            parts.append("ok=false, err=" + lua_str(r["err"]))
        items.append("{" + ", ".join(parts) + "}")
    emu.lua_eval("__dropboxink_mock({" + ",".join(items) + "})")

TOKEN = {"access_token": "acc-falso", "refresh_token": "ref-falso",
         "expires_in": 14400, "token_type": "bearer",
         "scope": "files.metadata.read files.content.read "
                  "files.metadata.write files.content.write"}
ROOT_LIST = {"entries": [
    {".tag": "folder", "name": "Libros", "path_lower": "/libros"},
    {".tag": "file", "name": "Jurassic Park.epub",
     "path_lower": "/jurassic park.epub", "id": "id:1",
     "size": 1234567},
    {".tag": "file", "name": "foto.jpg",
     "path_lower": "/foto.jpg", "id": "id:2", "size": 10},
    {".tag": "file", "name": "notas.txt",
     "path_lower": "/notas.txt", "id": "id:3", "size": 2048},
], "cursor": "c1", "has_more": False}
LIBROS_LIST = {"entries": [
    {".tag": "file", "name": "La sombra del viento.epub",
     "path_lower": "/libros/la sombra.epub", "id": "id:4",
     "size": 2345678},
], "cursor": "c2", "has_more": False}

# ---- Login: QR, URL PKCE, idioma ----
emu = Emu(APP, fresh=True, random_seed=7)
d = dbg(emu)
check(d["screen"] == "login", "arranca en login sin sesion")
check("client_id=5c264ul4722fapa" in d["login_url"]
      and "response_type=code" in d["login_url"]
      and "token_access_type=offline" in d["login_url"]
      and "code_challenge_method=S256" in d["login_url"]
      and "files.metadata.read" in d["login_url"]
      and "files.content.read" in d["login_url"]
      and "files.content.write" in d["login_url"]
      and "files.metadata.write" in d["login_url"]
      and "redirect_uri" not in d["login_url"],
      "URL OAuth PKCE sin redirect_uri")
check(d["verifier_len"] >= 43, "code_verifier PKCE largo")
check(d["qr_size"] > 345 and d["qr_box"] <= 450
      and d["qr_box"] - d["qr_size"] >= 36,
      f"QR protagonista con silencio de 3 modulos: "
      f"{d['qr_w']}x{d['qr_scale']}={d['qr_size']}px "
      f"en caja de {d['qr_box']}px")
t = texts(emu)
check("Dropboxink" in t, "titulo en login")
emu.save_shot(SHOTS / "01-login.png")
emu.tap(104, 745)  # ES
check("Escanea con tu móvil" in texts(emu), "login en espanol")
emu.save_shot(SHOTS / "02-login-es.png")
emu.tap(192, 745)  # EN
check("Scan with your phone" in texts(emu), "login en ingles")
check("Read code from file" in texts(emu),
      "boton de archivo en ingles")
check("1. Scan and approve" in texts(emu)
      and "2. Connect by USB" in texts(emu)
      and "3. Open the file:" in texts(emu)
      and "4. Tap Read code" in texts(emu),
      "pasos numerados en ingles")
check("..." not in texts(emu), "pasos en ingles sin recortar")
emu.save_shot(SHOTS / "13-login-en.png")
emu.tap(104, 745)
check("Leer código de archivo" in texts(emu)
      and "AppFiles/dropboxink/codigo-dropbox.txt" in texts(emu)
      and "1. Escanea/autoriza" in texts(emu)
      and "2. Conecta por USB" in texts(emu)
      and "3. Abre el archivo:" in texts(emu)
      and "4. Toca Leer código" in texts(emu),
      "login muestra pasos y ruta exacta del archivo")
check("..." not in texts(emu), "pasos en espanol sin recortar")
url_qr = dbg(emu)["login_url"]
code_file = emu.state_dir / "appfiles" / "codigo-dropbox.txt"
check(code_file.exists()
      and "DROPBOXINK-PEGA-TU-CODIGO-AQUI" in code_file.read_text(),
      "primera apertura crea carpeta y plantilla")

# ---- Plantilla sin codigo: mensaje propio, mismo QR ----
emu.tap(240, 643)  # Leer codigo de archivo
emu.advance(100)
check(dbg(emu)["screen"] == "error"
      and "El archivo sigue con la plantilla" in texts(emu),
      "plantilla sin codigo avisa sin canjear")
emu.save_shot(SHOTS / "09-sin-archivo-es.png")
emu.tap(336, 500)  # Volver
check(dbg(emu)["screen"] == "login"
      and dbg(emu)["login_url"] == url_qr,
      "volver conserva QR y verifier")

# ---- Ausente con app abierta: lo recrea y avisa ----
code_file.unlink()
emu.tap(240, 643)
emu.advance(100)
check(code_file.exists()
      and "Ya creé el archivo para ti" in texts(emu),
      "archivo borrado se recrea al leer")
emu.tap(336, 500)
# Cerrar/reabrir (salir a USB) conserva QR y verifier PKCE
emu2 = Emu(APP, state_dir=emu.state_dir, random_seed=99)
check(dbg(emu2)["login_url"] == url_qr,
      "reabrir conserva challenge/verifier persistido")
code_file.write_text("  \n\t \n")
emu.tap(240, 643)
emu.advance(100)
check("Archivo vacío o no válido" in texts(emu),
      "archivo vacio avisa")
emu.tap(336, 500)

# ---- Codigo valido no se sobrescribe al regenerar QR ----
# (Nuevo QR llama al mismo ensure que la apertura; luego se
# restaura el QR original para el canje siguiente no hace
# falta: el mock acepta cualquier verifier.)
code_file.write_text("# comentario\ncodigo-falso-123\n")
antes = code_file.read_text()
emu.tap(328, 696)  # Nuevo QR
emu.advance(100)
check(code_file.read_text() == antes,
      "codigo esperando no se sobrescribe")

# ---- Codigo bajo comentarios -> tokens -> raiz ----
code_file.write_text(
    "# Dropboxink\n# DROPBOXINK-PEGA-TU-CODIGO-AQUI\n"
    "// nota del usuario\n  codigo-falso-123 \r\n")
mock(emu, [{"body": TOKEN}, {"body": ROOT_LIST}])
emu.tap(240, 643)
emu.advance(200)
check(code_file.exists()
      and "DROPBOXINK-PEGA-TU-CODIGO-AQUI" in code_file.read_text()
      and "codigo-falso-123" not in code_file.read_text(),
      "canje limpia el codigo y deja plantilla")
d = dbg(emu)
check(d["screen"] == "browse", "tras codigo entra a navegar")
check(d["has_refresh"] and d["has_access"], "tokens guardados")
check(d["entries"] ==
      "d:Libros,f:foto.jpg,f:Jurassic Park.epub,f:notas.txt",
      f"muestra todo, carpetas primero: {d['entries']}")
check("No compatible" in texts(emu) and "1.2 MB" in texts(emu),
      "incompatible atenuado con motivo y tamanos visibles")
emu.save_shot(SHOTS / "03-raiz-es.png")

# ---- Carpeta y descarga ----
mock(emu, [{"body": LIBROS_LIST}])
emu.tap(240, 175)  # primera fila: Libros
emu.advance(200)
d = dbg(emu)
check("La sombra del viento.epub" in d["entries"],
      "entra a la carpeta")
emu.save_shot(SHOTS / "04-carpeta-es.png")
mock(emu, [{"body": {"link": "https://dl.example/x"}},
           {"saved_body": "EPUBFALSO" * 100}])
emu.tap(240, 175)  # el libro
emu.advance(300)
d = dbg(emu)
check(d["screen"] == "done", "descarga termina en confirmacion")
check(d["last_timeout"] == 60000,
      f"timeout dentro del contrato del host: {d['last_timeout']}")
check(d["dest_ok"] and "AppFiles/dropboxink/" in texts(emu),
      "carpeta destino creada y mostrada en pantalla")
check((emu.state_dir / "appfiles" / "destino.txt").exists(),
      "marcador de carpeta destino en AppFiles/dropboxink")
emu.save_shot(SHOTS / "05-descargado-es.png")
emu.tap(336, 500)  # Volver

# ---- Sobrescribir pregunta ----
mock(emu, [{"body": {"link": "https://dl.example/x"}},
           {"saved_body": "OTRO"}])
emu.tap(240, 175)
emu.advance(100)
check(dbg(emu)["screen"] == "confirm",
      "pregunta antes de sobrescribir")
emu.save_shot(SHOTS / "06-sobrescribir-es.png")
emu.tap(336, 500)  # Cancelar
check(dbg(emu)["screen"] == "browse", "cancelar vuelve a lista")

# ---- Volver a raiz y error de red con reintento ----
mock(emu, [{"err": "no_network"}])
emu.tap(130, 734)  # Atras historial
emu.advance(200)
check(dbg(emu)["screen"] == "error", "error de red claro")
emu.save_shot(SHOTS / "07-error-es.png")
mock(emu, [{"body": ROOT_LIST}])
emu.tap(144, 500)  # Reintentar
emu.advance(200)
check(dbg(emu)["screen"] == "browse", "reintento recupera")


# ---- Error de descarga muestra detalle real ----
mock(emu, [{"body": {"link": "https://dl.example/x"}},
           {"status": 403, "body": {"error_summary":
            "path/not_found/.."}}])
emu.tap(240, 299)  # libro en raiz (Jurassic Park)
emu.advance(300)
# puede pedir sobrescribir si ya existe; confirmar si aplica
if dbg(emu)["screen"] == "confirm":
    emu.tap(144, 500)
    emu.advance(300)
check(dbg(emu)["screen"] == "error"
      and "path/not_found" in texts(emu),
      "error de descarga muestra detalle de Dropbox")
emu.save_shot(SHOTS / "11-error-descarga-es.png")
emu.tap(336, 500)  # Volver

# ---- invalid_argument del host no se disfraza de Wi-Fi ----
mock(emu, [{"body": {"link": "https://dl.example/x"}},
           {"err": "invalid_argument"}])
emu.tap(240, 299)
emu.advance(300)
if dbg(emu)["screen"] == "confirm":
    emu.tap(144, 500)
    emu.advance(300)
check(dbg(emu)["screen"] == "error"
      and "Error del lector" in texts(emu)
      and "Paso: descarga" in texts(emu)
      and "invalid_argument" in texts(emu)
      and "Revisa el Wi-Fi" not in texts(emu),
      "invalid_argument se reporta como error del lector con paso")
emu.save_shot(SHOTS / "12-error-host-es.png")
emu.tap(336, 500)  # Volver

# ---- Nombres destino seguros ----
def safe(n):
    return emu.lua_eval(
        "return __dropboxink_safe_name(" + lua_str(n) + ")")
check(safe("La sombra del viento.epub")
      == "La sombra del viento.epub", "nombre con espacios")
check(safe("Cien años de soledad (edición).EPUB")
      == "Cien anos de soledad (edicion).epub",
      "acentos transliterados y extension en minuscula")
check(safe('a/b\\c:d*e?f"g<h>i|j.epub')
      == "c_d_e_f_g_h_i_j.epub", "ruta y caracteres raros fuera")
largo = safe("x" * 200 + ".epub")
check(len(largo) == 85 and largo.endswith(".epub"),
      "nombre muy largo recortado conservando extension")
check(safe(" .epub") == "libro.epub",
      "nombre vacio cae a libro")

# ---- Actualizacion simulada conserva la sesion ----
emu_upd = Emu(APP, state_dir=emu.state_dir, random_seed=5)
emu_upd.advance(100)
check(dbg(emu_upd)["has_refresh"],
      "reabrir tras actualizar conserva refresh_token")

# ---- Cerrar sesion borra refresh ----
mock(emu, [{"body": {}}])
emu.tap(378, 44)  # Cerrar sesion
emu.advance(50)
check(dbg(emu)["screen"] == "logout", "confirma cerrar sesion")
emu.tap(144, 500)
emu.advance(200)
d = dbg(emu)
check(d["screen"] == "login" and not d["has_refresh"],
      "logout borra el acceso y vuelve a login")
check(code_file.exists()
      and "DROPBOXINK-PEGA-TU-CODIGO-AQUI" in code_file.read_text(),
      "logout deja plantilla lista")

# ---- Nuevo QR regenera el par PKCE ----
url_antes = dbg(emu)["login_url"]
emu.tap(328, 696)  # Nuevo QR
emu.advance(100)
check(dbg(emu)["login_url"] != url_antes,
      "Nuevo QR regenera challenge/verifier")

# ---- Codigo rechazado desde archivo: QR se conserva ----
url_qr = dbg(emu)["login_url"]
code_file.write_text("codigo-malo-123\n")
mock(emu, [{"status": 400, "body": {
    "error": "invalid_grant",
    "error_description": "invalid code verifier"}}])
emu.tap(240, 643)
emu.advance(200)
check(dbg(emu)["screen"] == "error", "codigo rechazado avisa")
check("Código rechazado" in texts(emu)
      and "Genera uno nuevo con Nuevo QR" in texts(emu)
      and "invalid_grant" in texts(emu)
      and "invalid code verifier" in texts(emu),
      "error muestra detalle de Dropbox y pide codigo nuevo")
emu.save_shot(SHOTS / "10-error-detalle-es.png")
emu.tap(336, 500)  # Volver
check(dbg(emu)["screen"] == "login"
      and dbg(emu)["login_url"] == url_qr,
      "rechazo conserva QR para corregir el archivo")
code_file.unlink()

# ---- Teclear sigue como respaldo ----
mock(emu, [{"status": 400, "body": {"error": "invalid_grant"}}])
emu.tap(152, 696)  # Teclear codigo
emu.submit_text("malo")
emu.advance(200)
check(dbg(emu)["screen"] == "error",
      "teclear sigue disponible como respaldo")
emu.tap(336, 500)


# ---- v0.3.0: incompatible, grande, local, subida, sync ----
emu3 = Emu(APP, fresh=True, random_seed=11)
cf3 = emu3.state_dir / "appfiles" / "codigo-dropbox.txt"
cf3.parent.mkdir(parents=True, exist_ok=True)
cf3.write_text("codigo-falso-999\n")
BIG_LIST = {"entries": [
    {".tag": "file", "name": "manga-grande.epub",
     "path_lower": "/manga.epub", "id": "id:big",
     "size": 9000000},
    {".tag": "file", "name": "foto.jpg",
     "path_lower": "/foto.jpg", "id": "id:jpg", "size": 10},
    {".tag": "file", "name": "nuevo.epub",
     "path_lower": "/nuevo.epub", "id": "id:new", "size": 1000},
    {".tag": "file", "name": "conflicto.epub",
     "path_lower": "/conflicto.epub", "id": "id:conf",
     "size": 2222},
], "cursor": "c9", "has_more": False}
mock(emu3, [{"body": TOKEN}, {"body": BIG_LIST}])
emu3.tap(104, 745)  # ES
emu3.tap(240, 643); emu3.advance(300)
check(dbg(emu3)["screen"] == "browse" and dbg(emu3)["has_write"],
      "v0.3 entra con scope de escritura")
check("por partes" in texts(emu3),
      "grande marcado por partes en listado")
emu3.save_shot(SHOTS / "14-listado-tamanos-es.png")
# filas: conflicto, foto, manga, nuevo (orden alfabetico)
emu3.tap(240, 237)  # foto.jpg incompatible
emu3.advance(100)
check(dbg(emu3)["screen"] == "error"
      and "No compatible" in texts(emu3),
      "incompatible bloqueado con motivo")
emu3.tap(144, 500)  # Reintentar vuelve a lista
emu3.advance(100)
check(dbg(emu3)["screen"] == "browse", "incompatible no descarga")
emu3.tap(240, 299)  # epub grande
emu3.advance(100)
check(dbg(emu3)["screen"] == "confirm"
      and "Archivo muy grande" in texts(emu3)
      and "por partes" in texts(emu3),
      "grande advierte antes de descargar")
emu3.tap(336, 500)  # Cancelar
emu3.advance(100)
# descarga por rangos: link + 2 rangos (mock corto = EOF)
emu3.tap(240, 299); emu3.advance(100)
mock(emu3, [{"body": {"link": "https://dl.example/big"}},
            {"saved_body": "X" * 1000}])
emu3.tap(144, 500); emu3.advance(400)
check(dbg(emu3)["screen"] == "done",
      "grande EPUB descarga por rangos")
emu3.tap(336, 500); emu3.advance(100)
# vista local y subida chica
(emu3.state_dir / "appfiles" / "subeme.txt").write_text("hola")
(emu3.state_dir / "appfiles" / "conflicto.epub").write_bytes(b"Y" * 1111)
emu3.tap(125, 113)  # En este lector
emu3.advance(100)
check(dbg(emu3)["screen"] == "local"
      and "subeme.txt" in dbg(emu3)["local_entries"],
      "vista local lista AppFiles")
emu3.save_shot(SHOTS / "15-local-es.png")
# local orden: conflicto.epub, manga-grande.epub, subeme.txt
mock(emu3, [{"status": 409, "body": {"error_summary":
             "path/not_found/.."}}, {"body": {"name": "subeme.txt"}}])
emu3.tap(240, 299)  # subeme.txt
emu3.advance(100)
check(dbg(emu3)["screen"] == "confirm"
      and "¿Subir a Dropbox?" in texts(emu3),
      "subida pide confirmacion")
emu3.tap(144, 500); emu3.advance(400)
check(dbg(emu3)["screen"] == "updone", "subida chica ok")
emu3.tap(144, 500); emu3.advance(100)  # volver a local
# subida por chunks (>64 KiB)
(emu3.state_dir / "appfiles" / "grande-local.epub").write_bytes(b"Z" * 70000)
emu3.tap(125, 113); emu3.advance(100)  # volver a browse
emu3.tap(125, 113); emu3.advance(100)  # local de nuevo
# orden: conflicto, grande-local, manga, subeme
mock(emu3, [{"status": 409, "body": {"error_summary":
             "path/not_found/.."}},
            {"body": {"session_id": "sess1"}},
            {"body": {}}, {"body": {"name": "grande-local.epub"}}])
emu3.tap(240, 237); emu3.advance(100)
emu3.tap(144, 500); emu3.advance(600)
check(dbg(emu3)["screen"] == "updone",
      "subida grande por upload_session chunks")
emu3.tap(144, 500); emu3.advance(100)
emu3.tap(125, 113); emu3.advance(100)
with open(emu3.state_dir / "appfiles" / "manga-grande.epub", "wb") as fh:
    fh.truncate(9000000)  # mismo tamano que el remoto: sin conflicto
# sync de un toque: baja nuevo.epub, sube locales, conflicto intacto
mock(emu3, [{"body": BIG_LIST},
            {"body": {"link": "https://dl.example/n"}},
            {"saved_body": "EPUB"},
            {"body": {"name": "x"}}, {"body": {"name": "y"}}])
emu3.tap(270, 113)  # Sincronizar: directo, sin selector
emu3.advance(1500)
d3 = dbg(emu3)
check(d3["screen"] == "syncdone"
      and "nuevo.epub" in d3["sync_result_dl"]
      and "subeme.txt" in d3["sync_result_up"]
      and "¡Sincronizado!" in texts(emu3)
      and "conflicto.epub" in texts(emu3),
      f"sync un toque baja/sube/reporta: {d3['sync_result_dl']}/"
      f"{d3['sync_result_up']}")
emu3.save_shot(SHOTS / "41-sync-un-toque-es.png")
emu3.save_shot(SHOTS / "16-sync-es.png")
check(emu3.errors == [], f"sin errores Lua v0.3 {emu3.errors}")

# ---- Sin scope de escritura: reautorizar una vez ----
emu4 = Emu(APP, fresh=True, random_seed=12)
cf4 = emu4.state_dir / "appfiles" / "codigo-dropbox.txt"
cf4.parent.mkdir(parents=True, exist_ok=True)
cf4.write_text("codigo-falso-888\n")
TOKEN_RO = dict(TOKEN, scope="files.metadata.read files.content.read")
mock(emu4, [{"body": TOKEN_RO}, {"body": ROOT_LIST}])
emu4.tap(104, 745)  # ES
emu4.tap(240, 643); emu4.advance(300)
check(not dbg(emu4)["has_write"], "sesion vieja solo lectura")
(emu4.state_dir / "appfiles" / "nota.txt").write_text("x")
emu4.tap(125, 113); emu4.advance(100)
emu4.tap(240, 175); emu4.advance(100)
check(dbg(emu4)["screen"] == "reauth"
      and "Permiso de escritura" in texts(emu4),
      "sin escritura ofrece reautorizar una vez")
emu4.tap(336, 500); emu4.advance(100)
check(dbg(emu4)["screen"] == "local"
      and dbg(emu4)["has_refresh"],
      "cancelar reauth vuelve a local y conserva sesion")
# reautorizar: cerrar/reabrir en USB conserva QR+accion
emu4.tap(240, 175); emu4.advance(100)
emu4.tap(144, 500); emu4.advance(100)  # Reautorizar
check(dbg(emu4)["screen"] == "login"
      and dbg(emu4)["pending_kind"] == "upload",
      "reauth va a login con accion pendiente")
url_reauth = dbg(emu4)["login_url"]
emu4.save_shot(SHOTS / "17-reauth-qr-es.png")
emu4b = Emu(APP, state_dir=emu4.state_dir, random_seed=77)
emu4b.advance(100)
check(dbg(emu4b)["screen"] == "login"
      and dbg(emu4b)["login_url"] == url_reauth
      and dbg(emu4b)["pending_kind"] == "upload"
      and dbg(emu4b)["has_refresh"],
      "reabrir en reauth: mismo QR, accion y sesion vieja")
# cancelar desde login vuelve al listado, sesion intacta
mock(emu4b, [{"body": TOKEN_RO}, {"body": ROOT_LIST}])
emu4b.tap(386, 33); emu4b.advance(300)
check(dbg(emu4b)["screen"] == "browse"
      and dbg(emu4b)["has_refresh"]
      and dbg(emu4b)["pending_kind"] == "",
      "cancelar reauth en login vuelve a lista, sesion intacta")
# de nuevo y canje retoma la subida sola
emu4b.tap(125, 113); emu4b.advance(100)
emu4b.tap(240, 175); emu4b.advance(100)
emu4b.tap(144, 500); emu4b.advance(100)
url_reauth2 = dbg(emu4b)["login_url"]
emu4c = Emu(APP, state_dir=emu4.state_dir, random_seed=78)
emu4c.advance(100)
check(dbg(emu4c)["login_url"] == url_reauth2,
      "segunda reapertura conserva QR de reauth")
cf4.write_text("codigo-reauth-123\n")
mock(emu4c, [{"body": TOKEN},
             {"status": 409, "body": {"error_summary":
              "path/not_found/.."}},
             {"body": {"name": "nota.txt"}}])
emu4c.tap(240, 643); emu4c.advance(600)
check(dbg(emu4c)["screen"] == "updone"
      and dbg(emu4c)["has_write"],
      "canje tras reapertura retoma la subida pendiente")
emu4c.save_shot(SHOTS / "18-retorno-subida-es.png")

# ---- v0.4.0: explorador, historial, filtros, selector, destino ----
emu5 = Emu(APP, fresh=True, random_seed=21)
cf5 = emu5.state_dir / "appfiles" / "codigo-dropbox.txt"
cf5.parent.mkdir(parents=True, exist_ok=True)
cf5.write_text("codigo-falso-404\n")
V4_ROOT = {"entries": [
    {".tag": "folder", "name": "Libros", "path_lower": "/libros"},
    {".tag": "folder", "name": "Manga", "path_lower": "/manga"},
    {".tag": "file", "name": "a.epub", "path_lower": "/a.epub",
     "id": "id:a", "size": 300,
     "server_modified": "2026-01-02T00:00:00Z"},
    {".tag": "file", "name": "b.pdf", "path_lower": "/b.pdf",
     "id": "id:b", "size": 900,
     "server_modified": "2026-01-03T00:00:00Z"},
    {".tag": "file", "name": "c.cbz", "path_lower": "/c.cbz",
     "id": "id:c", "size": 600,
     "server_modified": "2026-01-01T00:00:00Z"},
    {".tag": "file", "name": "foto.jpg", "path_lower": "/foto.jpg",
     "id": "id:f", "size": 100,
     "server_modified": "2026-01-04T00:00:00Z"},
], "cursor": "v4", "has_more": False}
V4_LIBROS = {"entries": [
    {".tag": "folder", "name": "Sub", "path_lower": "/libros/sub"},
    {".tag": "file", "name": "dentro.epub",
     "path_lower": "/libros/dentro.epub", "id": "id:d",
     "size": 400, "server_modified": "2026-01-05T00:00:00Z"},
], "cursor": "v4l", "has_more": False}
mock(emu5, [{"body": TOKEN}, {"body": V4_ROOT}])
emu5.tap(104, 745); emu5.tap(240, 643); emu5.advance(300)
check(dbg(emu5)["screen"] == "browse"
      and "Opciones" not in texts(emu5)
      and "En este lector" in texts(emu5),
      "explorador nube con engrane sin texto y ruta")
emu5.save_shot(SHOTS / "20-explorador-es.png")
emu5.tap(385, 113); emu5.advance(100)
check(dbg(emu5)["screen"] == "options"
      and "Filtro: Todos" in texts(emu5)
      and "Orden: Nombre" in texts(emu5),
      "opciones de filtro y orden")
emu5.save_shot(SHOTS / "21-opciones-es.png")
emu5.tap(240, 179); emu5.advance(50)  # abre menu filtro
check(dbg(emu5)["screen"] == "menu"
      and "✓ Todos" in texts(emu5) and "Apps" in texts(emu5),
      "filtro se despliega como menu, no cicla")
emu5.save_shot(SHOTS / "26-menu-filtro-es.png")
emu5.tap(240, 212); emu5.advance(50)  # Libros
emu5.tap(240, 654); emu5.advance(50)
check(dbg(emu5)["entries"] == "d:Libros,d:Manga,f:a.epub",
      "filtro libros deja EPUB/TXT y carpetas")
emu5.tap(385, 113); emu5.tap(240, 179); emu5.tap(240, 278)
emu5.tap(240, 654); emu5.advance(50)
check(dbg(emu5)["entries"] == "d:Libros,d:Manga,f:b.pdf",
      "filtro PDF")
emu5.tap(385, 113); emu5.tap(240, 179); emu5.tap(240, 344)
emu5.tap(240, 654); emu5.advance(50)
check(dbg(emu5)["entries"] == "d:Libros,d:Manga,f:c.cbz",
      "filtro manga/CBZ")
emu5.tap(385, 113); emu5.tap(240, 179); emu5.tap(240, 146)
emu5.tap(240, 223); emu5.advance(50)  # abre menu orden
check(dbg(emu5)["screen"] == "menu"
      and "✓ Nombre" in texts(emu5),
      "orden se despliega como menu")
emu5.tap(240, 212); emu5.tap(240, 654); emu5.advance(50)
check(dbg(emu5)["entries"].startswith(
      "d:Libros,d:Manga,f:b.pdf,f:c.cbz,f:a.epub"),
      "orden por tamano descendente")
emu5.tap(385, 113); emu5.tap(240, 223); emu5.tap(240, 278)
emu5.tap(240, 654); emu5.advance(50)
check(dbg(emu5)["entries"].startswith(
      "d:Libros,d:Manga,f:foto.jpg,f:b.pdf,f:a.epub"),
      "orden por fecha descendente")
emu5.tap(385, 113); emu5.tap(240, 223); emu5.tap(240, 146)
emu5.tap(240, 279); emu5.advance(50)
check(dbg(emu5)["screen"] == "menu"
      and "✓ Mostrar" in texts(emu5),
      "incompatibles se despliega como menu")
emu5.tap(240, 212); emu5.tap(240, 654); emu5.advance(50)
check("foto.jpg" not in dbg(emu5)["entries"],
      "ocultar incompatibles")
emu5.tap(385, 113); emu5.tap(240, 279); emu5.tap(240, 146)
emu5.tap(240, 654); emu5.advance(50)
check("foto.jpg" in dbg(emu5)["entries"],
      "mostrar incompatibles")
# historial: carpeta -> home -> atras -> adelante
mock(emu5, [{"body": V4_LIBROS}])
emu5.tap(240, 175); emu5.advance(200)
check(dbg(emu5)["current_path"] == "/libros",
      "historial entra a carpeta")
mock(emu5, [{"body": V4_ROOT}])
emu5.tap(68, 734); emu5.advance(200)  # Inicio
check(dbg(emu5)["current_path"] == "", "home vuelve a raiz")
mock(emu5, [{"body": V4_LIBROS}])
emu5.tap(130, 734); emu5.advance(200)  # Atras
check(dbg(emu5)["current_path"] == "/libros",
      "historial atras")
mock(emu5, [{"body": V4_ROOT}])
emu5.tap(192, 734); emu5.advance(200)  # Adelante
check(dbg(emu5)["current_path"] == "", "historial adelante")
# toggle local/nube siempre visible
(emu5.state_dir / "appfiles" / "local.epub").write_text("x")
(emu5.state_dir / "appfiles" / "local.pdf").write_text("y")
emu5.tap(125, 113); emu5.advance(100)
check(dbg(emu5)["screen"] == "local"
      and "Nube" in texts(emu5)
      and "AppFiles" in texts(emu5)
      and "local.epub" in dbg(emu5)["local_entries"],
      "vista local con boton Nube y ruta")
emu5.save_shot(SHOTS / "22-local-nube-es.png")
emu5.tap(125, 113); emu5.advance(100)
check(dbg(emu5)["screen"] == "browse"
      and "En este lector" in texts(emu5),
      "toggle regresa a Dropbox")
# selector sync desde Opciones > Carpeta sync
emu5.lua_eval("return __dropboxink_fake_public()")
emu5.tap(385, 113); emu5.advance(50)  # opciones
check("Carpeta sync" in texts(emu5)
      and "Idioma" in texts(emu5),
      "opciones trae carpeta sync sin opcion obsoleta")
mock(emu5, [{"body": V4_ROOT}])
emu5.tap(240, 391); emu5.advance(200)  # Carpeta sync
emu5.save_shot(SHOTS / "23-sync-selector-es.png")
mock(emu5, [{"body": V4_LIBROS}])
emu5.tap(240, 175); emu5.advance(200)  # Libros en selector
check(dbg(emu5)["screen"] == "picker"
      and dbg(emu5)["sync_path"] == "/libros",
      "selector navega carpeta Dropbox")
emu5.tap(155, 716); emu5.advance(100)  # a selector local
check("Elegir carpeta local" in texts(emu5),
      "sync pregunta carpeta local despues de la nube")
emu5.save_shot(SHOTS / "27-selector-local-es.png")
emu5.tap(240, 175); emu5.advance(50)  # raiz Downloads
check("Downloads/Dropboxink/" in texts(emu5),
      "selector local salta a Downloads libremente")
mock(emu5, [{"body": V4_LIBROS}])
emu5.tap(155, 716); emu5.advance(300)  # elegir local
check(dbg(emu5)["screen"] == "syncplan"
      and dbg(emu5)["sync_path"] == "/libros"
      and "Downloads/Dropboxink/" in texts(emu5),
      "resumen sync usa carpeta y destino elegidos")
mock(emu5, [{"body": V4_LIBROS}])
emu5.tap(336, 500); emu5.advance(200)  # cancelar -> selector
check(dbg(emu5)["screen"] == "picker",
      "cancelar resumen vuelve al selector")
emu5.tap(361, 716); emu5.advance(100)
check(dbg(emu5)["screen"] == "browse", "cancelar selector")
# descarga EPUB con Downloads expuesto por firmware simulado
mock(emu5, [{"body": {"link": "https://dl.example/a"}},
            {"saved_body": "EPUB"}])
emu5.tap(240, 299); emu5.advance(300)  # a.epub
check(dbg(emu5)["screen"] == "done"
      and dbg(emu5)["dl_public_ok"]
      and dbg(emu5)["dl_dest_label"] == "Downloads/Dropboxink/"
      and "Downloads/Dropboxink/a.epub"
          in dbg(emu5)["public_files"]
      and "Biblioteca" in texts(emu5),
      "descarga copia a Downloads si el firmware lo expone")
emu5.save_shot(SHOTS / "24-descargado-downloads-es.png")
emu5.tap(336, 500); emu5.advance(50)
# PDF sombreado: tocar convierte, no baja directo; el
# original solo desde menu ... opcion explicita.
emu5.save_shot(SHOTS / "37-pdf-incompatible-sombreado-es.png")
check("PDF · convertir" in texts(emu5),
      "PDF sombreado marcado convertir, no descargar")
emu5.tap(240, 361); emu5.advance(100)  # b.pdf
check(dbg(emu5)["screen"] == "confirm"
      and "Clave de CloudConvert" in texts(emu5)
      and "Descargar igual" not in texts(emu5),
      "tocar PDF ofrece convertir, no descarga directa")
emu5.save_shot(SHOTS / "25-pdf-conversion-es.png")
emu5.tap(336, 500); emu5.advance(50)  # Teclear clave
emu5.submit_text(""); emu5.advance(50)  # cancelar teclado
emu5.tap(414, 361); emu5.advance(100)  # ... b.pdf
check("Convertir con CloudConvert" in texts(emu5)
      and "Descargar PDF directo" in texts(emu5),
      "menu PDF: convertir y directo explicito")
emu5.tap(240, 212); emu5.advance(100)  # Descargar PDF directo
check("Descargar igual" in texts(emu5),
      "directo explicito avisa que no abre en Licorice")
mock(emu5, [{"body": {"link": "https://dl.example/b"}},
            {"saved_body": "PDF"}])
emu5.tap(144, 500); emu5.advance(300)  # Descargar igual
check(dbg(emu5)["screen"] == "done"
      and "b.pdf" in texts(emu5), "PDF directo explicito descarga ok")
emu5.tap(336, 500); emu5.advance(50)
# ajustes y eleccion sync persisten al reabrir/actualizar
emu5.tap(385, 113); emu5.tap(240, 179); emu5.tap(240, 278)
emu5.advance(50)  # filtro PDF guardado
emu5b = Emu(APP, state_dir=emu5.state_dir, random_seed=22)
emu5b.advance(100)
check(dbg(emu5b)["filter_type"] == "pdf"
      and dbg(emu5b)["sync_local_dest"] == "downloads"
      and dbg(emu5b)["has_refresh"],
      "actualizar/reabrir conserva ajustes, sync y sesion")
check(emu5.errors == [], f"sin errores Lua v0.5 {emu5.errors}")


# ---- v0.5.1: destino libre, .xtapp, operaciones, local libre ----
emu6 = Emu(APP, fresh=True, random_seed=31)
cf6 = emu6.state_dir / "appfiles" / "codigo-dropbox.txt"
cf6.parent.mkdir(parents=True, exist_ok=True)
cf6.write_text("codigo-falso-505\n")
V5_ROOT = {"entries": [
    {".tag": "folder", "name": "Libros", "path_lower": "/libros"},
    {".tag": "file", "name": "dropboxink.xtapp",
     "path_lower": "/dropboxink.xtapp", "id": "id:app", "size": 5000},
    {".tag": "file", "name": "libro.epub",
     "path_lower": "/libro.epub", "id": "id:libro", "size": 1000},
], "cursor": "v5", "has_more": False}
V5_LIBROS = {"entries": [
    {".tag": "file", "name": "dentro.epub",
     "path_lower": "/libros/dentro.epub", "id": "id:dentro",
     "size": 900},
], "cursor": "v5l", "has_more": False}
mock(emu6, [{"body": TOKEN}, {"body": V5_ROOT}])
emu6.tap(104, 745); emu6.tap(240, 643); emu6.advance(300)
check("App · instalar" in texts(emu6),
      ".xtapp visible como App instalable con destino claro")
emu6.save_shot(SHOTS / "28-xtapp-es.png")
# destino libre: opciones -> selector -> Downloads -> crear Apps
emu6.lua_eval("return __dropboxink_fake_public()")
emu6.tap(385, 113); emu6.tap(240, 335); emu6.advance(100)
check(dbg(emu6)["screen"] == "picker"
      and "Elegir destino de descarga" in texts(emu6)
      and "Nueva carpeta" not in texts(emu6),
      "destino se elige navegando; AppFiles sin subcarpetas")
emu6.save_shot(SHOTS / "29-selector-destino-es.png")
emu6.tap(240, 175); emu6.advance(100)  # raiz Downloads
check("Downloads/Dropboxink/" in texts(emu6)
      and "Nueva carpeta" in texts(emu6),
      "selector entra a Downloads libremente")
emu6.tap(395, 654); emu6.submit_text("Apps"); emu6.advance(100)
check("Downloads/Dropboxink/Apps/" in texts(emu6),
      "selector local crea carpeta nueva y entra")
emu6.tap(155, 716); emu6.advance(100)  # elegir Apps
check(dbg(emu6)["screen"] == "options"
      and dbg(emu6)["download_dest"]
          == "Downloads/Dropboxink/Apps/",
      "destino libre guardado")
emu6.tap(240, 654); emu6.advance(50)
# descargar la actualizacion .xtapp a Downloads/Apps
emu6.tap(240, 237); emu6.advance(100)
check(dbg(emu6)["screen"] == "confirm"
      and "Instalar app" in texts(emu6)
      and "Archivos > Todo" in texts(emu6)
      and "Downloads/Dropboxink/Apps/" in texts(emu6),
      ".xtapp avisa instalacion y destino antes de bajar")
mock(emu6, [{"body": {"link": "https://dl.example/app"}},
            {"saved_body": "XTAPP"}])
emu6.tap(144, 500); emu6.advance(300)
check(dbg(emu6)["screen"] == "done"
      and "Downloads/Dropboxink/Apps/dropboxink.xtapp"
          in dbg(emu6)["public_files"],
      ".xtapp descarga a la carpeta elegida")
emu6.save_shot(SHOTS / "30-xtapp-descargada-es.png")
emu6.tap(336, 500); emu6.advance(50)
# copiar en nube: menu operaciones -> selector -> confirmacion
emu6.tap(414, 299); emu6.advance(100)  # ... de libro.epub
check(dbg(emu6)["screen"] == "menu"
      and "Copiar a..." in texts(emu6)
      and "Mover a..." in texts(emu6)
      and "Borrar" in texts(emu6),
      "menu de operaciones por archivo")
emu6.save_shot(SHOTS / "31-operaciones-es.png")
mock(emu6, [{"body": V5_ROOT}])
emu6.tap(240, 212); emu6.advance(200)  # Copiar a...
check(dbg(emu6)["screen"] == "picker"
      and "Copiar a..." in texts(emu6),
      "copiar pide carpeta destino libre")
mock(emu6, [{"body": V5_LIBROS}])
emu6.tap(240, 175); emu6.advance(200)  # Libros
emu6.tap(155, 716); emu6.advance(100)  # elegir
check(dbg(emu6)["screen"] == "confirm"
      and "¿Copiar aquí?" in texts(emu6),
      "copiar confirma destino")
mock(emu6, [{"body": {"name": "libro.epub"}}, {"body": V5_ROOT}])
emu6.tap(144, 500); emu6.advance(300)
check(dbg(emu6)["screen"] == "confirm"
      and "¡Copiado!" in texts(emu6), "copia en nube ok")
emu6.tap(144, 500); emu6.advance(200)  # volver, relista
# mover en nube a carpeta creada en el selector
emu6.tap(414, 299); emu6.advance(100)
mock(emu6, [{"body": V5_ROOT}])
emu6.tap(240, 278); emu6.advance(200)  # Mover a...
mock(emu6, [{"body": {"name": "Archivo"}},
            {"body": {"entries": [], "has_more": False}}])
emu6.tap(395, 654); emu6.submit_text("Archivo")
emu6.advance(300)
check("/archivo" in texts(emu6),
      "selector nube crea carpeta y entra")
emu6.tap(155, 716); emu6.advance(100)
mock(emu6, [{"body": {"name": "libro.epub"}}, {"body": V5_ROOT}])
emu6.tap(144, 500); emu6.advance(300)
check("¡Movido!" in texts(emu6), "mover en nube ok")
emu6.tap(144, 500); emu6.advance(200)
# borrar en nube con confirmacion
emu6.tap(414, 237); emu6.advance(100)  # ... de la app
emu6.tap(240, 344); emu6.advance(100)  # Borrar
check("¿Borrar de Dropbox?" in texts(emu6)
      and "No se puede deshacer" in texts(emu6),
      "borrar nube confirma antes")
mock(emu6, [{"body": {"name": "dropboxink.xtapp"}},
            {"body": V5_ROOT}])
emu6.tap(144, 500); emu6.advance(300)
check("¡Borrado!" in texts(emu6), "borrar en nube ok")
emu6.tap(144, 500); emu6.advance(200)
# local libre: raiz Downloads, subcarpeta Apps, operaciones
emu6.tap(125, 113); emu6.advance(100)  # local AppFiles
emu6.tap(140, 67); emu6.advance(100)  # breadcrumb raiz: menu
check(dbg(emu6)["screen"] == "menu"
      and "Downloads/Dropboxink" in texts(emu6),
      "raiz local se cambia con menu")
emu6.tap(240, 212); emu6.advance(100)  # Downloads
check("Apps" in texts(emu6), "local Downloads ve subcarpetas")
emu6.tap(240, 175); emu6.advance(100)  # Apps
check("dropboxink.xtapp" in dbg(emu6)["local_entries"],
      "local navega subcarpeta libremente")
emu6.save_shot(SHOTS / "32-local-subcarpeta-es.png")
emu6.tap(414, 175); emu6.advance(100)  # ... de la app
check("Subir a..." in texts(emu6), "menu local completo")
emu6.tap(240, 278); emu6.advance(100)  # Copiar a...
emu6.tap(130, 654); emu6.advance(100)  # Inicio selector
emu6.tap(155, 716); emu6.advance(100)  # elegir raiz Downloads
emu6.tap(144, 500); emu6.advance(200)  # confirmar copia
check("¡Copiado!" in texts(emu6)
      and "Downloads/Dropboxink/dropboxink.xtapp"
          in dbg(emu6)["public_files"],
      "copia local a carpeta elegida")
emu6.tap(144, 500); emu6.advance(100)  # volver a Apps
# borrar la copia en raiz con confirmacion
emu6.tap(140, 67); emu6.advance(100)
emu6.tap(240, 212); emu6.advance(100)  # Downloads raiz
# filas: Apps, dropboxink.xtapp
emu6.tap(414, 237); emu6.advance(100)
emu6.tap(240, 410); emu6.advance(100)  # Borrar
check("¿Borrar del lector?" in texts(emu6),
      "borrar local confirma antes")
emu6.tap(144, 500); emu6.advance(200)
check("¡Borrado!" in texts(emu6)
      and "Downloads/Dropboxink/dropboxink.xtapp"
          not in dbg(emu6)["public_files"],
      "borrar local ok")
emu6.tap(144, 500); emu6.advance(100)
# mover la de Apps a la raiz
emu6.tap(240, 175); emu6.advance(100)  # Apps
emu6.tap(414, 175); emu6.advance(100)
emu6.tap(240, 344); emu6.advance(100)  # Mover a...
emu6.tap(130, 654); emu6.advance(100)
emu6.tap(155, 716); emu6.advance(100)
emu6.tap(144, 500); emu6.advance(200)
check("¡Movido!" in texts(emu6)
      and "Downloads/Dropboxink/dropboxink.xtapp"
          in dbg(emu6)["public_files"],
      "mover local ok")
emu6.tap(144, 500); emu6.advance(100)
check(emu6.errors == [], f"sin errores Lua v0.5 ops {emu6.errors}")



# ---- v0.5.1: recargar, PDF/CBZ bloqueados, copia sobre si ----
emu6.tap(125, 113); emu6.advance(100)  # a nube
mock(emu6, [{"body": V5_ROOT}])
emu6.tap(254, 734); emu6.advance(200)  # Recargar nube
check(dbg(emu6)["screen"] == "browse"
      and "libro.epub" in dbg(emu6)["entries"],
      "recargar relista la nube")
emu6.save_shot(SHOTS / "33-explorador-abajo-es.png")
from PIL import Image as _Im
_ic = _Im.open(APP / "icon.png")
check(_ic.size == (96, 96)
      and set(_ic.getdata()) <= {0, 255},
      "icono 96 1-bit sin grises que se rompan")
_ic.save(SHOTS / "34-icono.png")

# ---- v0.5.2/v0.5.5: CloudConvert por archivo, sin Apify ----
emu7 = Emu(APP, fresh=True, random_seed=41)
cf7 = emu7.state_dir / "appfiles" / "codigo-dropbox.txt"
cf7.parent.mkdir(parents=True, exist_ok=True)
cf7.write_text("codigo-falso-52\n")
V52_ROOT = {"entries": [
    {".tag": "file", "name": "libro.pdf",
     "path_lower": "/libro.pdf", "id": "id:pdf", "size": 900},
    {".tag": "file", "name": "manga.cbz",
     "path_lower": "/manga.cbz", "id": "id:cbz", "size": 800},
], "cursor": "v52", "has_more": False}
mock(emu7, [{"body": TOKEN}, {"body": V52_ROOT}])
emu7.tap(104, 745); emu7.tap(240, 643); emu7.advance(300)
check("PDF · convertir" in texts(emu7)
      and "CBZ · convertir" in texts(emu7),
      "PDF y CBZ sombreados marcados convertir")
emu7.save_shot(SHOTS / "36-encabezado-botones-es.png")
emu7.tap(414, 175); emu7.advance(100)  # ... libro.pdf
check("Convertir con CloudConvert" in texts(emu7)
      and "Descargar PDF directo" in texts(emu7)
      and "Apify" not in texts(emu7),
      "menu PDF ofrece CloudConvert y directo, sin Apify")
emu7.save_shot(SHOTS / "38-menu-cloudconvert-es.png")
emu7.tap(240, 146); emu7.advance(100)  # CC sin clave: ayuda
check("Dashboard, Authorization," in texts(emu7)
      and "API Keys, Create" in texts(emu7)
      and "clave-cloudconvert.txt" in texts(emu7)
      and "Leer archivo" in texts(emu7),
      "instrucciones corregidas y archivo de clave")
emu7.save_shot(SHOTS / "52-instrucciones-clave-archivo-es.png")
key7 = emu7.state_dir / "appfiles" / "clave-cloudconvert.txt"
check(key7.exists()
      and "DROPBOXINK-PEGA-TU-CLAVE-AQUI" in key7.read_text()
      and "Dashboard, Authorization, API Keys, Create"
          in key7.read_text(),
      "app crea plantilla de clave con instrucciones")
# plantilla sin clave: avisa, no guarda nada
emu7.tap(144, 500); emu7.advance(100)  # Leer clave
check("plantilla" in texts(emu7), "plantilla sin clave avisa")
emu7.tap(336, 500); emu7.advance(100)  # Volver a browse
emu7.tap(414, 175); emu7.advance(100)
emu7.tap(240, 146); emu7.advance(100)
key7.write_text("# comentario\nclave-cc-gigante-falsa-123\n")
emu7.tap(144, 500); emu7.advance(100)  # Leer clave de archivo
check(dbg(emu7)["screen"] == "confirm"
      and "10 créditos/día" in texts(emu7)
      and "clave-cc-gigante-falsa-123" not in texts(emu7)
      and "clave-cc-gigante-falsa-123" not in key7.read_text(),
      "clave leida de archivo, borrada de el, no en pantalla")
emu7.save_shot(SHOTS / "39-confirmar-cloudconvert-es.png")
CC7_JOB = {"data": {"id": "job7", "status": "processing",
                    "tasks": []}}
CC7_DONE = {"data": {"id": "job7", "status": "finished",
    "tasks": [{"operation": "export/url", "status": "finished",
        "result": {"files": [{"url": "https://cc.example/libro.epub",
                              "filename": "libro.epub",
                              "size": 4}]}}]}}
mock(emu7, [{"body": {"data": []}},
    {"body": {"link": "https://dl.example/libro.pdf"}},
    {"body": CC7_JOB}, {"body": CC7_DONE},
    {"saved_body": "EPUB"}])
emu7.tap(144, 500); emu7.advance(600)
check(dbg(emu7)["screen"] == "done"
      and "libro.epub" in texts(emu7)
      and (emu7.state_dir / "appfiles" / "libro.epub").exists(),
      "CloudConvert convierte PDF y baja el EPUB (mock)")
emu7.save_shot(SHOTS / "40-cloudconvert-descargado-es.png")
# sync con clave: pregunta y PDF nuevo -> EPUB
mock(emu7, [{"body": V52_ROOT}])
emu7.tap(336, 500); emu7.advance(200)  # Volver a browse
SYNC_PDF = {"entries": [
    {".tag": "file", "name": "nuevo.pdf",
     "path_lower": "/dropboxink/nuevo.pdf",
     "id": "id:np", "size": 900},
], "cursor": "sp", "has_more": False}
mock(emu7, [{"body": SYNC_PDF},
    {"body": {"link": "https://dl.example/nuevo.pdf"}},
    {"body": CC7_JOB}, {"body": CC7_DONE},
    {"saved_body": "EPUB"},
    {"body": {"name": "libro.epub"}},
    {"body": {"name": "libro.pdf"}}])
emu7.tap(270, 113); emu7.advance(300)  # Sincronizar
check(dbg(emu7)["screen"] == "confirm"
      and "¿Convertir PDF/CBZ?" in texts(emu7)
      and "nuevo.pdf" in texts(emu7)
      and "No se descarga el original" in texts(emu7),
      "sync pregunta antes de convertir PDF")
emu7.save_shot(SHOTS / "56-sync-pregunta-convertir-es.png")
emu7.tap(144, 500); emu7.advance(1500)  # Convertir a EPUB
d7 = dbg(emu7)
check(d7["screen"] == "syncdone"
      and "nuevo.epub" in d7["sync_result_conv"]
      and "Convertidos" in texts(emu7),
      "sync aceptada convierte PDF con CloudConvert")
emu7.save_shot(SHOTS / "44-sync-convertido-es.png")
check(emu7.errors == [], f"sin errores Lua v0.5.2 {emu7.errors}")
# pantalla de carga con logo nuevo (antes de que responda el mock)
emu6.lua_eval("return __dropboxink_busy()"); emu6.advance(50)
emu6.save_shot(SHOTS / "35-cargando-es.png")
check("Cargando carpeta..." in texts(emu6),
      "pantalla de carga con logo nuevo")

# ---- v0.5.3/v0.5.5: sync carpeta Dropboxink en raiz ----
emu8 = Emu(APP, fresh=True, random_seed=53)
cf8 = emu8.state_dir / "appfiles" / "codigo-dropbox.txt"
cf8.parent.mkdir(parents=True, exist_ok=True)
cf8.write_text("codigo-falso-53\n")
SYNC_LIST = {"entries": [
    {".tag": "file", "name": "desde-movil.epub",
     "path_lower": "/dropboxink/desde-movil.epub",
     "id": "id:m", "size": 500},
    {".tag": "file", "name": "doc.pdf",
     "path_lower": "/dropboxink/doc.pdf",
     "id": "id:p", "size": 900},
    {".tag": "file", "name": "manga.cbz",
     "path_lower": "/dropboxink/manga.cbz",
     "id": "id:c", "size": 800},
], "cursor": "s53", "has_more": False}
mock(emu8, [{"body": TOKEN}, {"body": SYNC_LIST}])
emu8.tap(104, 745); emu8.tap(240, 643); emu8.advance(300)
(emu8.state_dir / "appfiles" / "nota-local.txt").write_text("hola")
# primera vez: /Dropboxink no existe -> se crea y sincroniza
mock(emu8, [
    {"status": 409, "body": {"error_summary": "path/not_found/.."}},
    {"body": {"metadata": {"name": "Dropboxink"}}},
    {"body": SYNC_LIST},
    {"body": {"link": "https://dl.example/m"}},
    {"saved_body": "EPUB"},
    {"body": {"name": "nota-local.txt"}}])
emu8.tap(270, 113); emu8.advance(500)  # Sincronizar un toque
check(dbg(emu8)["screen"] == "confirm"
      and "¿Convertir PDF/CBZ?" in texts(emu8)
      and "Falta clave CloudConvert" in texts(emu8)
      and "doc.pdf" in texts(emu8)
      and "manga.cbz" in texts(emu8),
      "sync sin clave pregunta y no baja PDF/CBZ")
emu8.tap(144, 500); emu8.advance(1200)  # sin convertir
d8 = dbg(emu8)
check(d8["screen"] == "syncdone"
      and "desde-movil.epub" in d8["sync_result_dl"]
      and "doc.pdf" not in d8["sync_result_dl"]
      and "manga.cbz" not in d8["sync_result_dl"]
      and "doc.pdf" in d8["sync_result_pending"]
      and "manga.cbz" in d8["sync_result_pending"]
      and d8["sync_pending"] == 2
      and "nota-local.txt" in d8["sync_result_up"]
      and "Pendientes sin convertir" in texts(emu8),
      "sync crea /Dropboxink, directos si, PDF/CBZ pendientes")
emu8.save_shot(SHOTS / "42-sync-resumen-es.png")
mock(emu8, [{"body": SYNC_LIST}])
emu8.tap(144, 500); emu8.advance(200)  # Volver a browse
# segunda sync: pendientes anteriores + nuevo PDF, sin clave
SYNC_LIST2 = {"entries": SYNC_LIST["entries"] + [
    {".tag": "file", "name": "otro.pdf",
     "path_lower": "/dropboxink/otro.pdf",
     "id": "id:p2", "size": 700},
    {".tag": "file", "name": "nota-local.txt",
     "path_lower": "/dropboxink/nota-local.txt",
     "id": "id:n", "size": 4},
], "cursor": "s54", "has_more": False}
mock(emu8, [{"body": SYNC_LIST2}])
emu8.tap(270, 113); emu8.advance(500)
check("otro.pdf" in texts(emu8)
      and "Falta clave CloudConvert" in texts(emu8),
      "segunda sync retoma pendientes y pregunta otra vez")
emu8.tap(144, 500); emu8.advance(800)  # sin convertir
d8 = dbg(emu8)
check(d8["screen"] == "syncdone"
      and "otro.pdf" not in d8["sync_result_dl"]
      and "otro.pdf" in d8["sync_result_pending"]
      and d8["sync_pending"] == 3
      and "falta clave CloudConvert" in texts(emu8)
      and "Reanuda al sincronizar después" in texts(emu8),
      "PDF sin clave queda pendiente, no baja original")
emu8.save_shot(SHOTS / "43-sync-pdf-aviso-es.png")
check(emu8.errors == [], f"sin errores Lua v0.5.3 {emu8.errors}")

# ---- v0.5.4: CloudConvert gratis + selector sync sin callejon ----
emu9 = Emu(APP, fresh=True, random_seed=59)
cf9 = emu9.state_dir / "appfiles" / "codigo-dropbox.txt"
cf9.parent.mkdir(parents=True, exist_ok=True)
cf9.write_text("codigo-falso-54\n")
V54_ROOT = {"entries": [
    {".tag": "file", "name": "libro.pdf",
     "path_lower": "/libro.pdf", "id": "id:pdf54", "size": 900},
    {".tag": "file", "name": "manga.cbz",
     "path_lower": "/manga.cbz", "id": "id:cbz54", "size": 800},
], "cursor": "v54", "has_more": False}
mock(emu9, [{"body": TOKEN}, {"body": V54_ROOT}])
emu9.tap(104, 745); emu9.tap(240, 643); emu9.advance(300)
emu9.tap(414, 175); emu9.advance(100)  # ... libro.pdf
check("Convertir con CloudConvert" in texts(emu9),
      "menu PDF ofrece CloudConvert")
emu9.save_shot(SHOTS / "45-menu-cloudconvert-es.png")
emu9.tap(240, 146); emu9.advance(100)  # CloudConvert sin clave
check("cloudconvert.com: cuenta gratis" in texts(emu9)
      and "Dashboard, Authorization," in texts(emu9)
      and "API Keys, Create" in texts(emu9)
      and "task.read + task.write" in texts(emu9)
      and "clave-cloudconvert.txt" in texts(emu9),
      "instrucciones CloudConvert corregidas en pantalla")
emu9.save_shot(SHOTS / "46-instrucciones-cloudconvert-es.png")
emu9.tap(336, 500); emu9.advance(100)  # Teclear clave (alternativa)
emu9.submit_text("clave-cc-falsa-123456789"); emu9.advance(100)
check(dbg(emu9)["screen"] == "confirm"
      and "10 créditos/día" in texts(emu9)
      and "clave-cc-falsa-123456789" not in texts(emu9),
      "clave tecleada por Yeudiel, cuota antes de correr")
emu9.save_shot(SHOTS / "47-confirmar-cloudconvert-es.png")
CC_JOB = {"data": {"id": "job1", "status": "processing",
                   "tasks": []}}
CC_DONE = {"data": {"id": "job1", "status": "finished",
    "tasks": [{"operation": "export/url", "status": "finished",
        "result": {"files": [{"url": "https://cc.example/libro.epub",
                              "filename": "libro.epub",
                              "size": 4}]}}]}}
mock(emu9, [{"body": {"data": []}},
            {"body": {"link": "https://dl.example/libro.pdf"}},
            {"body": CC_JOB}, {"body": CC_DONE},
            {"saved_body": "EPUB"}])
emu9.tap(144, 500); emu9.advance(800)  # Convertir a EPUB
check(dbg(emu9)["screen"] == "done"
      and "libro.epub" in texts(emu9)
      and (emu9.state_dir / "appfiles" / "libro.epub").exists(),
      "CloudConvert convierte PDF y baja el EPUB (mock)")
# CBZ tambien convierte
mock(emu9, [{"body": V54_ROOT}])
emu9.tap(336, 500); emu9.advance(200)  # Volver
emu9.tap(414, 237); emu9.advance(100)  # ... manga.cbz
check("Convertir con CloudConvert" in texts(emu9),
      "menu CBZ ofrece CloudConvert")
emu9.tap(240, 146); emu9.advance(100)  # CloudConvert
CC_DONE2 = {"data": {"id": "job2", "status": "finished",
    "tasks": [{"operation": "export/url", "status": "finished",
        "result": {"files": [{"url": "https://cc.example/manga.epub",
                              "filename": "manga.epub",
                              "size": 4}]}}]}}
mock(emu9, [{"body": {"data": []}},
            {"body": {"link": "https://dl.example/manga.cbz"}},
            {"body": CC_JOB}, {"body": CC_DONE2},
            {"saved_body": "EPUB"}])
emu9.tap(144, 500); emu9.advance(800)
check(dbg(emu9)["screen"] == "done"
      and (emu9.state_dir / "appfiles" / "manga.epub").exists(),
      "CloudConvert convierte CBZ y baja el EPUB (mock)")
# cuota agotada: error claro
mock(emu9, [{"body": V54_ROOT}])
emu9.tap(336, 500); emu9.advance(200)
emu9.tap(414, 175); emu9.advance(100)
emu9.tap(240, 146); emu9.advance(100)
mock(emu9, [{"body": {"data": []}},
            {"body": {"link": "https://dl.example/libro.pdf"}},
            {"status": 402,
             "body": {"message": "Not enough credits"}}])
emu9.tap(144, 500); emu9.advance(600)
check("Cuota gratis agotada hoy" in texts(emu9)
      and "10 créditos/día" in texts(emu9)
      and "Queda pendiente para reanudar" in texts(emu9)
      and dbg(emu9)["sync_pending"] == 1,
      "cuota agotada avisa y deja pendiente persistente")
emu9.save_shot(SHOTS / "48-cuota-cloudconvert-es.png")
emu9.tap(336, 500); emu9.advance(100)  # Volver a browse
# selector sync: sin Downloads/Public en firmware, sin callejon
emu9.tap(385, 113); emu9.advance(50)  # opciones
mock(emu9, [{"body": V54_ROOT}])
emu9.tap(240, 391); emu9.advance(200)  # Carpeta sync -> nube
check(dbg(emu9)["screen"] == "picker",
      "selector sync abre carpeta de Dropbox")
emu9.save_shot(SHOTS / "49-selector-sync-nube-es.png")
emu9.tap(165, 716); emu9.advance(100)  # Elegir esta carpeta
check(dbg(emu9)["screen"] == "picker"
      and "AppFiles/dropboxink" in texts(emu9)
      and "Downloads/Dropboxink" in texts(emu9)
      and "No disponible en este firmware" in texts(emu9),
      "selector local abre en AppFiles, Downloads sombreado")
emu9.save_shot(SHOTS / "50-selector-sync-local-es.png")
# tocar la raiz Downloads no disponible: cae a AppFiles con aviso
emu9.tap(240, 175); emu9.advance(100)  # Downloads (primera raiz)
check(dbg(emu9)["screen"] == "picker"
      and "uso AppFiles" in texts(emu9),
      "Downloads no disponible cae a AppFiles sin bloquear")
emu9.save_shot(SHOTS / "51-selector-sync-fallback-es.png")
mock(emu9, [{"body": V54_ROOT}])
emu9.tap(165, 716); emu9.advance(300)  # Elegir AppFiles
check(dbg(emu9)["screen"] in ("syncplan", "syncdone"),
      "elegir carpeta local llega al resumen sync")
# sync pregunta y convierte CBZ si acepta
mock(emu9, [{"body": V54_ROOT}])
emu9.tap(336, 500); emu9.advance(100)  # cancelar resumen -> selector
emu9.tap(371, 716); emu9.advance(100)  # cancelar selector -> browse
SYNC_CC = {"entries": [
    {".tag": "file", "name": "nuevo.cbz",
     "path_lower": "/dropboxink/nuevo.cbz",
     "id": "id:ncc", "size": 800},
], "cursor": "scc", "has_more": False}
mock(emu9, [{"body": SYNC_CC},
    {"body": {"link": "https://dl.example/nuevo.cbz"}},
    {"body": CC_JOB}, {"body": CC_DONE2},
    {"saved_body": "EPUB"},
    {"body": {"name": "libro.epub"}},
    {"body": {"name": "manga.epub"}}])
emu9.tap(270, 113); emu9.advance(300)  # Sincronizar
check("¿Convertir PDF/CBZ?" in texts(emu9)
      and "nuevo.cbz" in texts(emu9),
      "sync pregunta antes de convertir CBZ")
emu9.tap(144, 500); emu9.advance(1500)  # Convertir
d9 = dbg(emu9)
check(d9["screen"] == "syncdone"
      and "nuevo.epub" in d9["sync_result_conv"]
      and "Dropboxink" in texts(emu9),
      "sync aceptada convierte CBZ, carpeta Dropboxink")
emu9.save_shot(SHOTS / "53-sync-carpeta-raiz-es.png")
check(emu9.errors == [], f"sin errores Lua v0.5.4 {emu9.errors}")


# ---- v0.5.6: clave CloudConvert gigante por archivo ----
def ccparse(emu, text):
    data = text.encode("utf-8")
    chunks = ["string.char(" + ",".join(
        str(b) for b in data[i:i+80]) + ")"
        for i in range(0, len(data), 80)] or ['""']
    return emu.lua_eval(
        "return __dropboxink_cc_parse("
        + "..".join(chunks) + ")")
LONG_JWT = ("eyJ" + "a1B2" * 80 + "." + "c3D4" * 90
            + "." + "e5F6" * 70)
check(len(LONG_JWT) > 900
      and ccparse(emu9, LONG_JWT)["len"] == len(LONG_JWT),
      "parser acepta solo clave JWT de 900+ caracteres")
check(ccparse(emu9, "\ufeff# instrucciones\r\n"
      "# Dashboard, Authorization, API Keys, Create\r\n"
      + LONG_JWT + "\r\n")["len"] == len(LONG_JWT),
      "parser acepta BOM, CRLF, comentarios y clave larga")
check(ccparse(emu9, '  "' + LONG_JWT + '"  \n')["len"]
      == len(LONG_JWT),
      "parser acepta clave larga entre comillas y espacios")
wrapped = "\n".join(LONG_JWT[i:i+72]
                     for i in range(0, len(LONG_JWT), 72))
check(ccparse(emu9, "# clave partida\n" + wrapped)["len"]
      == len(LONG_JWT),
      "parser une clave larga partida en lineas")
check(ccparse(emu9, "Authorization: Bearer " + LONG_JWT)["len"]
      == len(LONG_JWT),
      "parser acepta etiqueta Authorization Bearer")
check(ccparse(emu9, "# solo plantilla\n")["state"]
      == "template"
      and ccparse(emu9, "corta\n")["state"] == "short"
      and ccparse(emu9, "clave con *raros*\n")["state"]
      == "invalid"
      and ccparse(emu9, LONG_JWT + "\n" + LONG_JWT[:-2]
                  + "zz\n")["state"] == "multiple",
      "parser diagnostica plantilla/corta/raros/varias")
emu10 = Emu(APP, fresh=True, random_seed=56)
cf10 = emu10.state_dir / "appfiles" / "codigo-dropbox.txt"
cf10.parent.mkdir(parents=True, exist_ok=True)
cf10.write_text("codigo-falso-56\n")
V56_ROOT = {"entries": [
    {".tag": "file", "name": "libro.pdf",
     "path_lower": "/libro.pdf", "id": "id:pdf56", "size": 900},
], "cursor": "v56", "has_more": False}
mock(emu10, [{"body": TOKEN}, {"body": V56_ROOT}])
emu10.tap(104, 745); emu10.tap(240, 643); emu10.advance(300)
emu10.tap(414, 175); emu10.advance(100)
emu10.tap(240, 146); emu10.advance(100)  # ayuda/clave
key10 = emu10.state_dir / "appfiles" / "clave-cloudconvert.txt"
check("SOLO la clave en una linea" in key10.read_text()
      and "no la cortes" in key10.read_text(),
      "plantilla explica solo-clave o instrucciones+clave")
key10.write_bytes(("\ufeff# instrucciones\r\n"
    "# Dashboard, Authorization, API Keys, Create\r\n"
    '"' + LONG_JWT + '"\r\n').encode("utf-8"))
emu10.tap(144, 500); emu10.advance(100)  # Leer archivo
check(dbg(emu10)["screen"] == "confirm"
      and "Cambiar clave" in texts(emu10)
      and LONG_JWT not in texts(emu10)
      and LONG_JWT not in key10.read_text(),
      "clave gigante leida, borrada del archivo, no en pantalla")
emu10.tap(336, 500); emu10.advance(100)  # Cambiar clave
check("Leer archivo" in texts(emu10),
      "confirmacion permite reemplazar clave guardada")
emu10.tap(144, 500); emu10.advance(100)  # plantilla limpia
check("solo la plantilla" in texts(emu10)
      and "solo la clave en una línea" in texts(emu10)
      and "instrucciones con # y clave debajo" in texts(emu10),
      "error de clave dice que encontro y formato exacto")
emu10.save_shot(SHOTS / "54-clave-formato-es.png")
check(emu10.errors == [], f"sin errores Lua v0.5.6 {emu10.errors}")


# ---- v0.5.7: descarga EPUB por rangos, reintentos, job guardado ----
emu11 = Emu(APP, fresh=True, random_seed=57)
cf11 = emu11.state_dir / "appfiles" / "codigo-dropbox.txt"
cf11.parent.mkdir(parents=True, exist_ok=True)
cf11.write_text("codigo-falso-57\n")
V57_ROOT = {"entries": [
    {".tag": "file", "name": "libro.pdf",
     "path_lower": "/libro.pdf", "id": "id:pdf57", "size": 900},
], "cursor": "v57", "has_more": False}
mock(emu11, [{"body": TOKEN}, {"body": V57_ROOT}])
emu11.tap(104, 745); emu11.tap(240, 643); emu11.advance(300)
emu11.tap(414, 175); emu11.advance(100)
emu11.tap(240, 146); emu11.advance(100)  # ayuda/clave
emu11.tap(336, 500); emu11.advance(100)  # Teclear clave
emu11.submit_text("clave-cc-falsa-57-123456789")
emu11.advance(100)
def cc_done(job, size, url="https://cc.example/libro.epub"):
    return {"data": {"id": job, "status": "finished",
        "tasks": [{"operation": "export/url",
            "status": "finished",
            "result": {"files": [{"url": url,
                "filename": "libro.epub", "size": size}]}}]}}
# Export grande (600000): rangos 256 KiB, timeout HTTP 200 en
# el segundo rango y reintento del mismo rango sin reconvertir.
mock(emu11, [{"body": {"data": []}},
    {"body": {"link": "https://dl.example/libro.pdf"}},
    {"body": {"data": {"id": "job57", "status": "processing",
                       "tasks": []}}},
    {"body": cc_done("job57", 600000)},
    {"status": 206, "saved_len": 262144},
    {"status": 200, "err": "timeout"},
    {"status": 206, "saved_len": 262144},
    {"status": 206, "saved_len": 75712}])
emu11.tap(144, 500); emu11.advance(5000)
epub11 = emu11.state_dir / "appfiles" / "libro.epub"
check(dbg(emu11)["screen"] == "done"
      and epub11.exists() and epub11.stat().st_size == 600000
      and dbg(emu11)["cc_job_id"] == "",
      "export grande baja por rangos y reintenta timeout")
# Enlace exportado caducado (410): re-pide export/url del
# mismo job y sigue, sin crear otro job.
mock(emu11, [{"body": V57_ROOT}])
emu11.tap(336, 500); emu11.advance(200)
emu11.tap(414, 175); emu11.advance(100)
emu11.tap(240, 146); emu11.advance(100)
mock(emu11, [{"body": {"data": []}},
    {"body": {"link": "https://dl.example/libro.pdf"}},
    {"body": {"data": {"id": "job58", "status": "processing",
                       "tasks": []}}},
    {"body": cc_done("job58", 300000)},
    {"status": 206, "saved_len": 262144},
    {"status": 410, "body": {"message": "gone"}},
    {"body": cc_done("job58", 300000,
                     "https://cc.example/nuevo/libro.epub")},
    {"status": 206, "saved_len": 37856}])
emu11.tap(144, 500); emu11.advance(5000)
check(dbg(emu11)["screen"] == "done"
      and epub11.stat().st_size == 300000,
      "export caducado se re-pide del mismo job y continua")
# Fallo total de descarga: error por etapa (nunca culpa la
# clave con HTTP 200), job+offset persistidos, Reintentar
# reanuda el mismo job sin reconvertir ni gastar credito.
mock(emu11, [{"body": V57_ROOT}])
emu11.tap(336, 500); emu11.advance(200)
emu11.tap(414, 175); emu11.advance(100)
emu11.tap(240, 146); emu11.advance(100)
queue57 = [{"body": {"data": []}},
    {"body": {"link": "https://dl.example/libro.pdf"}},
    {"body": {"data": {"id": "job59", "status": "processing",
                       "tasks": []}}},
    {"body": cc_done("job59", 300000)},
    {"status": 206, "saved_len": 262144}]
for _ in range(4):
    queue57 += [{"status": 200, "err": "timeout"}] * 4
    queue57 += [{"body": cc_done("job59", 300000)}]
mock(emu11, queue57)
emu11.tap(144, 500); emu11.advance(90000)
t11 = texts(emu11)
check(dbg(emu11)["screen"] == "error"
      and "Error al descargar el EPUB" in t11
      and "No se gastará otro crédito" in t11
      and "HTTP 200" in t11 and "timeout" in t11
      and "Revisa tu clave" not in t11
      and dbg(emu11)["cc_job_id"] == "job59"
      and dbg(emu11)["cc_offset"] == 262144
      and epub11.stat().st_size == 262144,
      "timeout descarga: etapa correcta, job y progreso guardados")
emu11.save_shot(SHOTS / "55-error-descarga-epub-es.png")
# Reintentar: solo poll del mismo job + rango restante.
mock(emu11, [{"body": cc_done("job59", 300000)},
             {"status": 206, "saved_len": 37856}])
emu11.tap(144, 500); emu11.advance(5000)
check(dbg(emu11)["screen"] == "done"
      and epub11.stat().st_size == 300000
      and dbg(emu11)["cc_job_id"] == "",
      "reintentar reanuda mismo job sin reconvertir")
# Recuperacion v0.5.6: sin job guardado, un job terminado
# reciente del mismo EPUB se reusa antes de crear otro.
mock(emu11, [{"body": V57_ROOT}])
emu11.tap(336, 500); emu11.advance(200)
emu11.tap(414, 175); emu11.advance(100)
emu11.tap(240, 146); emu11.advance(100)
recovered = cc_done("job-old", 4)["data"]
recovered["created_at"] = "2026-12-30T20:44:00+00:00"
mock(emu11, [{"body": {"data": [recovered]}},
             {"saved_body": "EPUB"}])
emu11.tap(144, 500); emu11.advance(3000)
check(dbg(emu11)["screen"] == "done"
      and epub11.read_bytes() == b"EPUB",
      "conversion anterior terminada se recupera sin credito")
check(emu11.errors == [], f"sin errores Lua v0.5.7 {emu11.errors}")


# ---- v0.5.9: sync pregunta, pendientes, cuota, reanudar ----
emu12 = Emu(APP, fresh=True, random_seed=58)
cf12 = emu12.state_dir / "appfiles" / "codigo-dropbox.txt"
cf12.parent.mkdir(parents=True, exist_ok=True)
cf12.write_text("codigo-falso-58\n")
V58_ROOT = {"entries": [
    {".tag": "file", "name": "uno.pdf",
     "path_lower": "/uno.pdf", "id": "id:u58", "size": 900},
    {".tag": "file", "name": "dos.cbz",
     "path_lower": "/dos.cbz", "id": "id:d58", "size": 800},
    {".tag": "file", "name": "directo.epub",
     "path_lower": "/directo.epub", "id": "id:e58", "size": 4},
], "cursor": "v58", "has_more": False}
mock(emu12, [{"body": TOKEN}, {"body": V58_ROOT}])
emu12.tap(104, 745); emu12.tap(240, 643); emu12.advance(300)
check("PDF · convertir" in texts(emu12)
      and "CBZ · convertir" in texts(emu12),
      "v0.5.9 PDF/CBZ sombreados como convertir")
emu12.save_shot(SHOTS / "56-pdf-cbz-sombreados-es.png")
# guardar clave por menu de uno.pdf
emu12.tap(414, 237); emu12.advance(100)  # ... uno.pdf
emu12.tap(240, 146); emu12.advance(100)  # convertir, sin clave
emu12.tap(336, 500); emu12.advance(100)  # teclear
emu12.submit_text("clave-cc-falsa-58-123456789")
emu12.advance(100)
emu12.tap(336, 500); emu12.advance(100)  # cambiar clave
emu12.tap(144, 500); emu12.advance(100)  # plantilla: error
emu12.tap(336, 500); emu12.advance(100)  # volver -> browse
(emu12.state_dir / "appfiles" / "nota.txt").write_text("hola")
SYNC58 = {"entries": [
    {".tag": "file", "name": "directo.epub",
     "path_lower": "/dropboxink/directo.epub",
     "id": "id:se58", "size": 4},
    {".tag": "file", "name": "uno.pdf",
     "path_lower": "/dropboxink/uno.pdf",
     "id": "id:su58", "size": 900},
    {".tag": "file", "name": "dos.cbz",
     "path_lower": "/dropboxink/dos.cbz",
     "id": "id:sd58", "size": 800},
], "cursor": "s58", "has_more": False}
# Rechazar: baja directo, sube nota, PDF/CBZ pendientes.
mock(emu12, [{"body": SYNC58},
    {"body": {"link": "https://dl.example/directo"}},
    {"saved_body": "EPUB"},
    {"body": {"name": "nota.txt"}}])
emu12.tap(270, 113); emu12.advance(300)
check("¿Convertir PDF/CBZ?" in texts(emu12)
      and "uno.pdf" in texts(emu12)
      and "dos.cbz" in texts(emu12),
      "sync pregunta por PDF y CBZ antes de bajar")
emu12.save_shot(SHOTS / "57-sync-pregunta-pendientes-es.png")
emu12.tap(336, 500); emu12.advance(1200)  # Dejar pendientes
d12 = dbg(emu12)
check(d12["screen"] == "syncdone"
      and "directo.epub" in d12["sync_result_dl"]
      and "nota.txt" in d12["sync_result_up"]
      and "uno.pdf" in d12["sync_result_pending"]
      and "dos.cbz" in d12["sync_result_pending"]
      and d12["sync_pending"] == 2
      and not (emu12.state_dir / "appfiles" / "uno.pdf").exists()
      and not (emu12.state_dir / "appfiles" / "dos.cbz").exists(),
      "rechazar deja pendientes sin bajar originales")
# Reabrir conserva pendientes persistentes.
emu12b = Emu(APP, state_dir=emu12.state_dir, random_seed=59)
emu12b.advance(2000)
check(dbg(emu12b)["sync_pending"] == 2
      and "uno.pdf" in dbg(emu12b)["sync_pending_names"],
      "pendientes persisten al reabrir/actualizar")
mock(emu12b, [{"body": TOKEN}, {"body": V58_ROOT}])
emu12b.tap(144, 500); emu12b.advance(300)  # reintentar listado
check(dbg(emu12b)["screen"] == "browse",
      "reabrir renueva sesion y conserva pendientes")
# Aceptar pero creditos agotados: pausa todo, sigue pendiente.
SYNC58B = {"entries": SYNC58["entries"] + [
    {".tag": "file", "name": "nota.txt",
     "path_lower": "/dropboxink/nota.txt",
     "id": "id:sn58", "size": 4}], "cursor": "s58b",
    "has_more": False}
mock(emu12b, [{"body": SYNC58B},
    {"body": {"link": "https://dl.example/uno.pdf"}},
    {"status": 402, "body": {"message": "Not enough credits"}}])
emu12b.tap(270, 113); emu12b.advance(300)
emu12b.tap(144, 500); emu12b.advance(1200)  # Convertir
d12 = dbg(emu12b)
check(d12["screen"] == "syncdone" and d12["sync_quota"]
      and "uno.pdf" in d12["sync_result_pending"]
      and "dos.cbz" in d12["sync_result_pending"]
      and d12["sync_pending"] == 2
      and "Cuota gratis agotada hoy" in texts(emu12b)
      and "Reanuda al sincronizar después" in texts(emu12b)
      and not (emu12b.state_dir / "appfiles" / "uno.epub").exists(),
      "creditos agotados: avisa, pausa y deja reanudar")
emu12b.save_shot(SHOTS / "58-sync-cuota-pendientes-es.png")
mock(emu12b, [{"body": V58_ROOT}])
emu12b.tap(144, 500); emu12b.advance(300)  # volver
# Reanudar al sincronizar: convierte ambos, sin repetir directo.
def cc_done58(job, name):
    return {"data": {"id": job, "status": "finished",
        "tasks": [{"operation": "export/url",
            "status": "finished",
            "result": {"files": [{
                "url": "https://cc.example/" + name,
                "filename": name, "size": 4}]}}]}}
mock(emu12b, [{"body": SYNC58B},
    {"body": {"link": "https://dl.example/uno.pdf"}},
    {"body": {"data": {"id": "job58a", "status": "processing",
                       "tasks": []}}},
    {"body": cc_done58("job58a", "uno.epub")},
    {"saved_body": "EPUB"},
    {"body": {"link": "https://dl.example/dos.cbz"}},
    {"body": {"data": {"id": "job58b", "status": "processing",
                       "tasks": []}}},
    {"body": cc_done58("job58b", "dos.epub")},
    {"saved_body": "EPUB"},
    {"body": {"name": "uno.epub"}},
    {"body": {"name": "dos.epub"}}])
emu12b.tap(270, 113); emu12b.advance(300)
emu12b.tap(144, 500); emu12b.advance(2000)  # Convertir
d12 = dbg(emu12b)
check(d12["screen"] == "syncdone"
      and "uno.epub" in d12["sync_result_conv"]
      and "dos.epub" in d12["sync_result_conv"]
      and d12["sync_pending"] == 0
      and d12["sync_result_dl"] == ""
      and (emu12b.state_dir / "appfiles" / "uno.epub").exists()
      and (emu12b.state_dir / "appfiles" / "dos.epub").exists()
      and not (emu12b.state_dir / "appfiles" / "uno.pdf").exists(),
      "reanudar convierte pendientes sin repetir lo hecho")
check(emu12.errors == [] and emu12b.errors == [],
      f"sin errores Lua v0.5.9 {emu12.errors} {emu12b.errors}")


# ---- Tema oscuro ----
emu.tap(332, 745)  # tema: auto->claro
emu.tap(332, 745)  # claro->oscuro
check(dbg(emu)["dark"] is True, "tema oscuro manual")
emu.save_shot(SHOTS / "08-login-oscuro.png")

check(emu.errors == [], f"sin errores Lua {emu.errors}")
print(f"\n{len(fails)} fallos")
sys.exit(1 if fails else 0)
