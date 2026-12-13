Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Write-Utf8NoBom {
    param([string]$Path, [string]$Content)
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    $fullPath = Join-Path (Get-Location) $Path
    $dir = Split-Path $fullPath -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($fullPath, $Content, $utf8NoBom)
}

# ==============================================================================
# 1. BACKEND: PACK VOCES CHILENAS (PIÑERA, LOCO RENÉ, ÑACKSON, PAPI MICKY, TV,
#    FRUTINOVELAS, JB THE VOICE) + FAVORITOS + MODULACIÓN CHILENA
# ==============================================================================
$backendCode = @'
import os
import re
import json
import sqlite3
import asyncio
import traceback
import subprocess
from datetime import datetime
from typing import List, Dict, Any, Optional
from fastapi import FastAPI, WebSocket, WebSocketDisconnect, UploadFile, File, Form, Request, Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import Response, JSONResponse
from pydantic import BaseModel
import edge_tts
import httpx

app = FastAPI(title="H.A.R.V.I.S. Chile & Celebrity HUD Voice Core", version="21.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    traceback.print_exc()
    return JSONResponse(
        status_code=500,
        content={"error": str(exc)},
        headers={"Access-Control-Allow-Origin": "*"}
    )

DB_PATH = "/app/data/harvis_core.db"
VOICES_DIR = "/app/voices"
CONFIG_VOZ_PATH = "/app/data/voice_config.json"

os.makedirs("/app/data", exist_ok=True)
os.makedirs(VOICES_DIR, exist_ok=True)

# Voces neuronales chilenas y latinas garantizadas offline/online sin gastar créditos
VOCES_BASE = {
    "edge:es-CL-LorenzoNeural": {
        "nombre": "Lorenzo — Voz Chilena Natural (Masculina)",
        "motor": "edge",
        "voice_code": "es-CL-LorenzoNeural",
        "categoria": "chilenas",
        "tag": "🇨🇱 Chile"
    },
    "edge:es-CL-LorenzoNeural|flaite": {
        "nombre": "Chileno Calle / Estilo Frutinovelas (Rápido)",
        "motor": "edge",
        "voice_code": "es-CL-LorenzoNeural",
        "categoria": "frutinovelas",
        "tag": "🍓 Calle CL"
    },
    "edge:es-CL-LorenzoNeural|tv": {
        "nombre": "Locutor Noticiero / TV Chilena (Grave)",
        "motor": "edge",
        "voice_code": "es-CL-LorenzoNeural",
        "categoria": "chilenas",
        "tag": "📺 TV Chile"
    },
    "edge:es-CL-CatalinaNeural": {
        "nombre": "Catalina — Voz Chilena Natural (Femenina)",
        "motor": "edge",
        "voice_code": "es-CL-CatalinaNeural",
        "categoria": "chilenas",
        "tag": "🇨🇱 Chile"
    },
    "edge:es-CL-CatalinaNeural|callcenter": {
        "nombre": "Ejecutiva Call Center Chile (Atención VIP)",
        "motor": "edge",
        "voice_code": "es-CL-CatalinaNeural",
        "categoria": "callcenter",
        "tag": "🎧 Call Center"
    },
    "edge:es-CO-SalomeNeural": {
        "nombre": "Salomé — Ejecutiva Call Center Latino",
        "motor": "edge",
        "voice_code": "es-CO-SalomeNeural",
        "categoria": "callcenter",
        "tag": "🎧 Call Center"
    },
    "edge:es-MX-JorgeNeural": {
        "nombre": "Jorge — Locutor Doblaje Mexicano",
        "motor": "edge",
        "voice_code": "es-MX-JorgeNeural",
        "categoria": "caricaturas",
        "tag": "🎬 Doblaje"
    },
    "edge:es-AR-TomasNeural": {
        "nombre": "Tomás — Relator Fútbol Sudamericano",
        "motor": "edge",
        "voice_code": "es-AR-TomasNeural",
        "categoria": "futbol",
        "tag": "⚽ Fútbol"
    }
}

def cargar_config_voz() -> Dict[str, Any]:
    if os.path.exists(CONFIG_VOZ_PATH):
        try:
            with open(CONFIG_VOZ_PATH, "r", encoding="utf-8") as f:
                data = json.load(f)
                data.setdefault("voces_ocultas", [])
                data.setdefault("favoritas", [])
                return data
        except Exception:
            pass
    return {
        "fish_api_key": os.getenv("FISH_API_KEY", ""),
        "fish_modelo": "s3-pro-free",
        "voces_fish": [],
        "perfiles_clonados": [],
        "voces_ocultas": [],
        "favoritas": []
    }

def guardar_config_voz(cfg: Dict[str, Any]):
    with open(CONFIG_VOZ_PATH, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2, ensure_ascii=False)

def init_db():
    conn = sqlite3.connect(DB_PATH)
    c = conn.cursor()
    c.execute("""CREATE TABLE IF NOT EXISTS historial (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        fecha TEXT,
        origen TEXT,
        comando TEXT,
        respuesta TEXT
    )""")
    conn.commit()
    conn.close()

init_db()

def convertir_a_wav_estudio(ruta_entrada: str, ruta_salida_wav: str) -> bool:
    try:
        comando = [
            "ffmpeg", "-y",
            "-i", ruta_entrada,
            "-ac", "1",
            "-ar", "24000",
            "-af", "highpass=f=80,lowpass=f=11000",
            ruta_salida_wav
        ]
        subprocess.run(comando, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return os.path.exists(ruta_salida_wav)
    except Exception:
        return False

class TTSRequest(BaseModel):
    texto: str
    voz: str = "edge:es-CL-LorenzoNeural"
    rate: str = "+0%"

class FishConfigRequest(BaseModel):
    fish_api_key: Optional[str] = None
    nuevo_famoso_nombre: Optional[str] = None
    nuevo_famoso_id: Optional[str] = None
    categoria: Optional[str] = "chilenas"

class VozAccionRequest(BaseModel):
    voz_id: str

def limpiar_texto_tts(texto: str) -> str:
    texto = re.sub(r"https?://\S+", "enlace web", texto)
    texto = re.sub(r"[*#_`>|/«»]", " ", texto)
    texto = re.sub(r"\s+", " ", texto).strip()
    return texto

@app.post("/api/voces/precargar-categorias")
async def precargar_voces_por_categoria():
    """Carga masiva de voces chilenas (Piñera, Loco René, Ñackson, Papi Micky, TV Chile, Frutinovelas) + Anime + Famosos."""
    cfg = cargar_config_voz()
    fish_key = cfg.get("fish_api_key") or os.getenv("FISH_API_KEY", "")
    headers = {"Accept": "application/json"}
    if fish_key:
        headers["Authorization"] = f"Bearer {fish_key}"

    consultas_por_categoria = [
        # 1. Voces Chilenas, Torneo de Cell, TV Chile & Periodistas
        ("chilenas", "chile", 20),
        ("chilenas", "chileno", 20),
        ("chilenas", "chilena", 15),
        ("chilenas", "piñera", 10),
        ("chilenas", "pinera", 8),
        ("chilenas", "sebastian piñera", 8),
        ("chilenas", "loco rene", 8),
        ("chilenas", "ñackson", 8),
        ("chilenas", "nackson", 6),
        ("chilenas", "papi micky", 8),
        ("chilenas", "carlitos vera", 8),
        ("chilenas", "carlos vera", 6),
        ("chilenas", "jb the voice", 10),
        ("chilenas", "torneo de cell", 10),
        ("chilenas", "31 minutos", 10),
        ("chilenas", "tulio triviño", 6),
        ("chilenas", "juan carlos bodoque", 6),
        ("chilenas", "julio cesar rodriguez", 6),
        ("chilenas", "felipe camiroaga", 6),
        ("chilenas", "don francisco", 6),
        ("chilenas", "stefan kramer", 6),
        ("chilenas", "bombo fica", 6),
        ("chilenas", "guru guru", 6),

        # 2. Frutinovelas & Chilenas Flaites / Urbano
        ("frutinovelas", "frutinovelas", 12),
        ("frutinovelas", "fruti novelas", 10),
        ("frutinovelas", "flaite", 15),
        ("frutinovelas", "chileno flaite", 12),
        ("frutinovelas", "flaites", 10),
        ("frutinovelas", "marcianeke", 8),
        ("frutinovelas", "jordan 23", 8),
        ("frutinovelas", "pailita", 8),
        ("frutinovelas", "cris mj", 8),
        ("frutinovelas", "el bananero", 8),

        # 3. Animes más vistos (Audio Latino)
        ("anime", "goku latino", 6),
        ("anime", "vegeta latino", 6),
        ("anime", "cell latino", 6),
        ("anime", "naruto latino", 6),
        ("anime", "luffy español", 6),
        ("anime", "gojo latino", 5),
        ("anime", "tanjiro latino", 5),
        ("anime", "eren latino", 5),
        ("anime", "freezer latino", 5),
        ("anime", "mario castañeda", 6),

        # 4. Caricaturas & Doblaje Latino
        ("caricaturas", "rick sanchez", 6),
        ("caricaturas", "rick y morty", 6),
        ("caricaturas", "homero simpson", 6),
        ("caricaturas", "bob esponja", 5),
        ("caricaturas", "shrek latino", 5),

        # 5. Actores de Película (Audio Latino)
        ("peliculas", "iron man latino", 5),
        ("peliculas", "batman latino", 5),
        ("peliculas", "deadpool latino", 5),
        ("peliculas", "darth vader latino", 5),
        ("peliculas", "joker latino", 5),

        # 6. Comentaristas de Fútbol
        ("futbol", "claudio palma", 8),
        ("futbol", "aldo schiappacasse", 5),
        ("futbol", "mariano closs", 5),
        ("futbol", "christian martinoli", 5),
        ("futbol", "perro bermudez", 5),

        # 7. Ejecutivas Call Center
        ("callcenter", "call center español", 6),
        ("callcenter", "asistente virtual español", 6),
        ("callcenter", "atencion al cliente", 5),

        # 8. Top Famosos en Español
        ("famosos", "dross", 6),
        ("famosos", "auronplay", 5),
        ("famosos", "ibai", 5),
        ("famosos", "messi", 5),
        ("famosos", "jarvis", 6),
    ]

    curadas: Dict[str, Dict[str, str]] = {}

    async with httpx.AsyncClient(timeout=40.0) as client:
        for categoria, query, limite in consultas_por_categoria:
            try:
                resp = await client.get(
                    "https://api.fish.audio/model",
                    params={
                        "title": query,
                        "page_size": limite,
                        "page_number": 1,
                        "sort_by": "task_count"
                    },
                    headers=headers
                )
                if resp.status_code == 200:
                    for item in resp.json().get("items", []):
                        mid = item.get("_id")
                        titulo = (item.get("title") or "").strip()
                        if mid and titulo and mid not in curadas:
                            curadas[mid] = {
                                "id": mid,
                                "nombre": titulo,
                                "categoria": categoria
                            }
            except Exception:
                continue

        # Búsqueda adicional por etiquetas (tags) chilenas
        for tag_q in ["chile", "chileno", "piñera", "flaite", "frutinovelas"]:
            try:
                resp_t = await client.get(
                    "https://api.fish.audio/model",
                    params={"tag": tag_q, "page_size": 25, "page_number": 1, "sort_by": "task_count"},
                    headers=headers
                )
                if resp_t.status_code == 200:
                    for item in resp_t.json().get("items", []):
                        mid = item.get("_id")
                        titulo = (item.get("title") or "").strip()
                        if mid and titulo and mid not in curadas:
                            curadas[mid] = {
                                "id": mid,
                                "nombre": titulo,
                                "categoria": "chilenas"
                            }
            except Exception:
                continue

    cfg["voces_fish"] = list(curadas.values())
    guardar_config_voz(cfg)
    return {
        "ok": True,
        "total_cargadas": len(cfg["voces_fish"]),
        "chilenas_count": sum(1 for v in cfg["voces_fish"] if v["categoria"] == "chilenas"),
        "frutinovelas_count": sum(1 for v in cfg["voces_fish"] if v["categoria"] == "frutinovelas")
    }

@app.get("/api/voces")
async def listar_voces():
    cfg = cargar_config_voz()
    ocultas = set(cfg.get("voces_ocultas", []))
    favoritas = set(cfg.get("favoritas", []))

    if len(cfg.get("voces_fish", [])) == 0 and (cfg.get("fish_api_key") or os.getenv("FISH_API_KEY")):
        try:
            await precargar_voces_por_categoria()
            cfg = cargar_config_voz()
        except Exception:
            pass

    catalogo: Dict[str, Any] = {}

    for perfil in cfg.get("perfiles_clonados", []):
        vid = f"fish_clone:{perfil['id']}"
        if vid not in ocultas:
            catalogo[vid] = {
                "nombre": f"Mi Voz Clonada: {perfil['nombre']}",
                "motor": "fish_clone",
                "voice_code": perfil["id"],
                "categoria": "clonadas",
                "tag": "🎙️ Clonada",
                "favorita": vid in favoritas
            }

    for vid, info in VOCES_BASE.items():
        if vid not in ocultas:
            item = dict(info)
            item["favorita"] = vid in favoritas
            catalogo[vid] = item

    for vf in cfg.get("voces_fish", []):
        vid = f"fish_id:{vf['id']}"
        if vid not in ocultas:
            cat = vf.get("categoria", "chilenas")
            tag_map = {
                "chilenas": "🇨🇱 Chile",
                "frutinovelas": "🍓 Frutinovelas",
                "anime": "🔥 Anime",
                "caricaturas": "🎬 Caricatura",
                "peliculas": "🎥 Película",
                "futbol": "⚽ Fútbol",
                "callcenter": "🎧 Call Center",
                "famosos": "⭐ Famoso"
            }
            catalogo[vid] = {
                "nombre": vf["nombre"],
                "motor": "fish_id",
                "voice_code": vf["id"],
                "categoria": cat,
                "tag": tag_map.get(cat, "☁️ Fish Pro"),
                "favorita": vid in favoritas
            }

    return {
        "voces": catalogo,
        "tiene_fish": bool(cfg.get("fish_api_key")),
        "total_voces": len(catalogo),
        "perfiles_clonados": cfg.get("perfiles_clonados", [])
    }

@app.post("/api/voces/favorita")
async def toggle_favorita(req: VozAccionRequest):
    cfg = cargar_config_voz()
    favs = set(cfg.get("favoritas", []))
    if req.voz_id in favs:
        favs.remove(req.voz_id)
    else:
        favs.add(req.voz_id)
    cfg["favoritas"] = list(favs)
    guardar_config_voz(cfg)
    return {"ok": True, "favorita": req.voz_id in favs}

@app.post("/api/voces/eliminar")
async def eliminar_voz(req: VozAccionRequest):
    cfg = cargar_config_voz()
    vid = req.voz_id.strip()

    if vid.startswith("fish_clone:"):
        pid = vid.split(":", 1)[1]
        cfg["perfiles_clonados"] = [p for p in cfg.get("perfiles_clonados", []) if p["id"] != pid]
    elif vid.startswith("fish_id:"):
        fid = vid.split(":", 1)[1]
        cfg["voces_fish"] = [v for v in cfg.get("voces_fish", []) if v["id"] != fid]
    else:
        ocultas = set(cfg.get("voces_ocultas", []))
        ocultas.add(vid)
        cfg["voces_ocultas"] = list(ocultas)

    guardar_config_voz(cfg)
    return {"ok": True, "eliminada": vid}

@app.get("/api/voces/buscar-famosos")
async def buscar_voces_famosos(q: str = Query(..., min_length=2)):
    cfg = cargar_config_voz()
    fish_key = cfg.get("fish_api_key") or os.getenv("FISH_API_KEY", "")
    headers = {"Accept": "application/json"}
    if fish_key:
        headers["Authorization"] = f"Bearer {fish_key}"

    try:
        async with httpx.AsyncClient(timeout=15.0) as client:
            resp = await client.get(
                "https://api.fish.audio/model",
                params={"title": q.strip(), "page_size": 30, "page_number": 1, "sort_by": "task_count"},
                headers=headers
            )
            if resp.status_code != 200:
                return {"ok": False, "resultados": [], "error": f"Fish API respondió {resp.status_code}"}

            items = resp.json().get("items", [])
            resultados = []
            for item in items:
                autor = item.get("author") or {}
                resultados.append({
                    "id": item.get("_id"),
                    "titulo": item.get("title", "Sin título"),
                    "usos": item.get("task_count", 0),
                    "autor": autor.get("nickname", "Comunidad")
                })
            return {"ok": True, "resultados": resultados}
    except Exception as e:
        return {"ok": False, "resultados": [], "error": str(e)}

@app.post("/api/voces/config")
async def actualizar_config_voz(req: FishConfigRequest):
    cfg = cargar_config_voz()
    if req.fish_api_key is not None and req.fish_api_key.strip():
        cfg["fish_api_key"] = req.fish_api_key.strip()

    voz_seleccionada = "edge:es-CL-LorenzoNeural"
    if req.nuevo_famoso_nombre and req.nuevo_famoso_id:
        fid = req.nuevo_famoso_id.strip().split("/")[-1]
        lista = [v for v in cfg.get("voces_fish", []) if v["id"] != fid]
        lista.insert(0, {
            "id": fid,
            "nombre": req.nuevo_famoso_nombre.strip(),
            "categoria": req.categoria or "chilenas"
        })
        cfg["voces_fish"] = lista
        voz_seleccionada = f"fish_id:{fid}"

    guardar_config_voz(cfg)
    return {
        "ok": True,
        "tiene_fish": bool(cfg.get("fish_api_key")),
        "voz_id": voz_seleccionada
    }

def crear_modelo_persistente_fish(api_key: str, titulo: str, wav_bytes: bytes) -> Optional[str]:
    try:
        from fishaudio import FishAudio
        client = FishAudio(api_key=api_key)
        modelo = client.voices.create(
            title=f"HARVIS_{titulo}",
            voices=[wav_bytes],
            description="Voz clonada desde H.A.R.V.I.S."
        )
        return getattr(modelo, "id", None) or getattr(modelo, "_id", None)
    except Exception:
        return None

@app.post("/api/voces/subir-muestra")
async def subir_muestra_voz(
    nombre: str = Form(...),
    transcripcion: str = Form(""),
    archivos: List[UploadFile] = File(...)
):
    cfg = cargar_config_voz()
    perfil_id = re.sub(r"[^a-zA-Z0-9_-]", "_", nombre.lower())
    rutas_wav: List[str] = []

    for idx, archivo in enumerate(archivos):
        ext = os.path.splitext(archivo.filename or "nota_wsp.ogg")[1] or ".ogg"
        ruta_cruda = os.path.join(VOICES_DIR, f"{perfil_id}_raw_{idx}{ext}")
        ruta_wav = os.path.join(VOICES_DIR, f"{perfil_id}_studio_{idx}.wav")

        contenido = await archivo.read()
        with open(ruta_cruda, "wb") as f:
            f.write(contenido)

        if convertir_a_wav_estudio(ruta_cruda, ruta_wav):
            rutas_wav.append(ruta_wav)
        else:
            rutas_wav.append(ruta_cruda)

    fish_model_id = None
    fish_key = cfg.get("fish_api_key")
    if fish_key and rutas_wav and os.path.exists(rutas_wav[0]):
        with open(rutas_wav[0], "rb") as f:
            wav_bytes = f.read()
        fish_model_id = await asyncio.to_thread(crear_modelo_persistente_fish, fish_key, nombre, wav_bytes)

    perfiles = [p for p in cfg.get("perfiles_clonados", []) if p["id"] != perfil_id]
    perfiles.append({
        "id": perfil_id,
        "nombre": nombre,
        "transcripcion": transcripcion.strip(),
        "archivos_wav": rutas_wav,
        "fish_model_id": fish_model_id
    })
    cfg["perfiles_clonados"] = perfiles
    guardar_config_voz(cfg)

    return {
        "ok": True,
        "voz_id": f"fish_clone:{perfil_id}",
        "tiene_fish": bool(fish_key),
        "archivos_procesados": len(rutas_wav)
    }

def generar_fish_sync(api_key: str, texto: str, reference_id: Optional[str] = None, ref_wav: Optional[str] = None, ref_text: str = "") -> bytes:
    from fishaudio import FishAudio
    from fishaudio.types import ReferenceAudio

    client = FishAudio(api_key=api_key)

    if reference_id:
        audio_gen = client.tts.convert(text=texto, reference_id=reference_id, model="s3-pro-free")
    elif ref_wav and os.path.exists(ref_wav):
        with open(ref_wav, "rb") as f:
            audio_bytes = f.read()
        ref = ReferenceAudio(audio=audio_bytes, text=ref_text or "Hola, esta es mi muestra de voz.")
        audio_gen = client.tts.convert(text=texto, references=[ref], model="s3-pro-free")
    else:
        audio_gen = client.tts.convert(text=texto, model="s3-pro-free")

    if isinstance(audio_gen, bytes):
        return audio_gen
    salida = bytearray()
    for chunk in audio_gen:
        salida.extend(chunk)
    return bytes(salida)

@app.post("/api/tts")
async def generar_audio_ultra(req: TTSRequest):
    texto_limpio = limpiar_texto_tts(req.texto)
    if not texto_limpio:
        return Response(content=b"", media_type="audio/mpeg")

    cfg = cargar_config_voz()
    fish_key = cfg.get("fish_api_key")

    if fish_key:
        try:
            if req.voz.startswith("fish_clone:"):
                pid = req.voz.split(":", 1)[1]
                perfil = next((p for p in cfg.get("perfiles_clonados", []) if p["id"] == pid), None)
                if perfil:
                    model_id = perfil.get("fish_model_id")
                    wav_path = perfil["archivos_wav"][0] if perfil.get("archivos_wav") else None
                    audio_bytes = await asyncio.to_thread(
                        generar_fish_sync,
                        fish_key,
                        texto_limpio,
                        model_id,
                        None if model_id else wav_path,
                        perfil.get("transcripcion", "")
                    )
                    if audio_bytes:
                        return Response(content=audio_bytes, media_type="audio/mpeg")

            if req.voz.startswith("fish_id:"):
                fid = req.voz.split(":", 1)[1]
                audio_bytes = await asyncio.to_thread(generar_fish_sync, fish_key, texto_limpio, fid)
                if audio_bytes:
                    return Response(content=audio_bytes, media_type="audio/mpeg")
        except Exception as e:
            print(f"Error Fish Audio: {e}")
            traceback.print_exc()

    raw_code = req.voz.split(":", 1)[1] if req.voz.startswith("edge:") else "es-CL-LorenzoNeural"
    voice_code = raw_code.split("|")[0]
    pitch = "+4Hz" if "|callcenter" in raw_code else ("-3Hz" if "|tv" in raw_code else ("-2Hz" if "|flaite" in raw_code else "+0Hz"))
    rate = "+12%" if "|flaite" in raw_code else req.rate

    communicate = edge_tts.Communicate(text=texto_limpio, voice=voice_code, rate=rate, pitch=pitch)
    audio_bytes = bytearray()
    async for chunk in communicate.stream():
        if chunk["type"] == "audio":
            audio_bytes.extend(chunk["data"])

    return Response(content=bytes(audio_bytes), media_type="audio/mpeg")

class ConnectionManager:
    def __init__(self):
        self.active_connections: List[WebSocket] = []
        self.shared_clipboard: str = ""
        self.notas: List[str] = [
            "Selector HUD con 10 mejoras y Voces Chilenas activo",
            "Sincronización PC ↔ Móvil activa"
        ]

    async def connect(self, websocket: WebSocket):
        await websocket.accept()
        self.active_connections.append(websocket)
        await websocket.send_json({
            "tipo": "sync_inicial",
            "clipboard": self.shared_clipboard,
            "notas": self.notas,
            "clientes": len(self.active_connections)
        })

    def disconnect(self, websocket: WebSocket):
        if websocket in self.active_connections:
            self.active_connections.remove(websocket)

    async def broadcast(self, message: Dict[str, Any]):
        for connection in list(self.active_connections):
            try:
                await connection.send_json(message)
            except Exception:
                self.disconnect(connection)

manager = ConnectionManager()

def guardar_historial(origen: str, comando: str, respuesta: str):
    try:
        conn = sqlite3.connect(DB_PATH)
        c = conn.cursor()
        c.execute(
            "INSERT INTO historial (fecha, origen, comando, respuesta) VALUES (?, ?, ?, ?)",
            (datetime.now().isoformat(), origen, comando, respuesta)
        )
        conn.commit()
        conn.close()
    except Exception:
        pass

def procesar_intencion(comando_raw: str) -> Dict[str, Any]:
    cmd = comando_raw.strip()
    cmd_lower = cmd.lower()

    if "spotify" in cmd_lower:
        return {"tipo": "tarjeta", "titulo": "DESPLEGANDO SPOTIFY", "mensaje": "Abriendo reproductor Spotify.", "voz": "Abriendo Spotify ahora mismo.", "accion_pc": {"tipo": "abrir_web", "valor": "https://open.spotify.com"}, "badge": "AUDIO"}

    if "netflix" in cmd_lower:
        return {"tipo": "tarjeta", "titulo": "DESPLEGANDO NETFLIX", "mensaje": "Abriendo catálogo de Netflix.", "voz": "Abriendo Netflix.", "accion_pc": {"tipo": "abrir_web", "valor": "https://www.netflix.com"}, "badge": "CINE"}

    if "youtube" in cmd_lower:
        return {"tipo": "tarjeta", "titulo": "DESPLEGANDO YOUTUBE", "mensaje": "Abriendo plataforma YouTube.", "voz": "Abriendo YouTube.", "accion_pc": {"tipo": "abrir_web", "valor": "https://www.youtube.com"}, "badge": "MEDIA"}

    if any(p in cmd_lower for p in ["lloviendo", "lluvia", "clima", "temperatura"]):
        return {"tipo": "tarjeta", "titulo": "RADAR METEOROLÓGICO", "mensaje": "Conectando con satélite Windy para verificar precipitaciones.", "voz": "Abriendo el radar del clima para verificar si está lloviendo.", "accion_pc": {"tipo": "abrir_web", "valor": "https://www.windy.com"}, "badge": "CLIMA"}

    if cmd_lower.startswith("abrir_web:"):
        url = cmd.split(":", 1)[1]
        return {"tipo": "tarjeta", "titulo": "ENLACE DESPLEGADO", "mensaje": f"Abriendo: {url}", "voz": "Enlace desplegado.", "accion_pc": {"tipo": "abrir_web", "valor": url}, "badge": "RED // OK"}

    if any(p in cmd_lower for p in ["hola", "buenos dias", "buenos días", "buenas tardes", "buenas noches"]):
        return {"tipo": "respuesta", "mensaje": "Sistemas en línea. Todos los módulos están operativos.", "voz": "Sistemas en línea. Todos los módulos están operativos."}

    if "hora" in cmd_lower:
        ahora = datetime.now().strftime("%H:%M")
        return {"tipo": "respuesta", "mensaje": f"La hora actual del sistema es {ahora}.", "voz": f"Son las {ahora}."}

    if "diagnóstico" in cmd_lower or "diagnostico" in cmd_lower or "estado" in cmd_lower:
        return {"tipo": "tarjeta", "titulo": "DIAGNÓSTICO DE INTEGRIDAD", "mensaje": f"Nodos activos: {len(manager.active_connections)} | Base SQLite: Operativa.", "voz": f"Diagnóstico completado. Tenemos {len(manager.active_connections)} dispositivos en línea.", "badge": "100% OK"}

    return {"tipo": "respuesta", "mensaje": f"Instrucción procesada: «{cmd}».", "voz": f"Instrucción procesada: {cmd}."}

@app.get("/api/status")
async def status():
    return {"estado": "SISTEMAS EN LÍNEA", "version": "21.0.0", "nodos": len(manager.active_connections)}

@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket):
    await manager.connect(websocket)
    await manager.broadcast({"tipo": "telemetria_live", "nodos": len(manager.active_connections)})
    try:
        while True:
            data = await websocket.receive_json()
            accion_ws = data.get("tipo", "comando")

            if accion_ws == "sync_clipboard":
                texto = data.get("texto", "")
                manager.shared_clipboard = texto
                await manager.broadcast({"tipo": "clipboard_actualizado", "texto": texto})
                continue

            if accion_ws == "sync_nota":
                nota = data.get("texto", "").strip()
                if nota:
                    manager.notas.insert(0, nota)
                    manager.notas = manager.notas[:25]
                    await manager.broadcast({"tipo": "notas_actualizadas", "notas": manager.notas})
                continue

            comando = data.get("comando", "")
            origen = data.get("origen", "HUD")

            await websocket.send_json({"tipo": "cognitivo", "estado_core": "pensando"})
            resultado = procesar_intencion(comando)
            guardar_historial(origen, comando, resultado.get("mensaje", ""))

            await websocket.send_json(resultado)
            await websocket.send_json({"tipo": "cognitivo", "estado_core": "activo"})

            if "accion_pc" in resultado:
                await manager.broadcast({"tipo": "ejecutar_en_host", "accion": resultado["accion_pc"]})

    except WebSocketDisconnect:
        manager.disconnect(websocket)
        await manager.broadcast({"tipo": "telemetria_live", "nodos": len(manager.active_connections)})
'@
Write-Utf8NoBom -Path "backend/app/main.py" -Content $backendCode

# ==============================================================================
# 2. FRONTEND: COMPONENTE HUD CON LAS 10 MEJORAS VISUALES (VoiceSelectorHUD.tsx)
# ==============================================================================
$voiceSelectorCode = @'
import { useState, useMemo, useRef, useEffect } from 'react';
import { voice, VozInfo } from '../../utils/voiceEngine';
import { sfx } from '../../utils/soundEngine';
import { getBackendUrls } from '../../services/config';

interface VoiceSelectorHUDProps {
  catalogoVoces: Record<string, VozInfo>;
  vozSeleccionada: string;
  onSeleccionarVoz: (id: string) => void;
  onEliminarVoz: (id: string) => void;
  onVocesActualizadas: () => void;
  onAbrirEstudio: () => void;
}

interface ResultadoNube {
  id: string;
  titulo: string;
  usos: number;
  autor: string;
}

const CATEGORIAS = [
  { id: 'todas', label: 'Todas' },
  { id: 'favoritas', label: '★ Favoritas' },
  { id: 'chilenas', label: '🇨🇱 Chile & Personajes' },
  { id: 'frutinovelas', label: '🍓 Frutinovelas & Calle' },
  { id: 'anime', label: '🔥 Anime Latino' },
  { id: 'caricaturas', label: '🎬 Caricaturas' },
  { id: 'peliculas', label: '🎥 Películas' },
  { id: 'futbol', label: '⚽ Fútbol' },
  { id: 'callcenter', label: '🎧 Call Center' },
  { id: 'famosos', label: '⭐ Top Famosos' },
  { id: 'clonadas', label: '🎙️ Mi Voz' },
];

export function VoiceSelectorHUD({
  catalogoVoces,
  vozSeleccionada,
  onSeleccionarVoz,
  onEliminarVoz,
  onVocesActualizadas,
  onAbrirEstudio,
}: VoiceSelectorHUDProps) {
  const [abierto, setAbierto] = useState(false);
  const [categoria, setCategoria] = useState('chilenas');
  const [busqueda, setBusqueda] = useState('');
  const [resultadosNube, setResultadosNube] = useState<ResultadoNube[]>([]);
  const [buscandoNube, setBuscandoNube] = useState(false);
  const [preEscuchandoId, setPreEscuchandoId] = useState<string | null>(null);
  const [recientes, setRecientes] = useState<string[]>([]);
  const contenedorRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const handleClickOutside = (e: MouseEvent) => {
      if (contenedorRef.current && !contenedorRef.current.contains(e.target as Node)) {
        setAbierto(false);
      }
    };
    document.addEventListener('mousedown', handleClickOutside);
    return () => document.removeEventListener('mousedown', handleClickOutside);
  }, []);

  useEffect(() => {
    const q = busqueda.trim();
    if (q.length < 2) {
      setResultadosNube([]);
      return;
    }
    const timer = setTimeout(async () => {
      setBuscandoNube(true);
      try {
        const { apiUrl } = getBackendUrls();
        const res = await fetch(`${apiUrl}/voces/buscar-famosos?q=${encodeURIComponent(q)}`);
        const data = await res.json();
        if (data.ok && Array.isArray(data.resultados)) {
          setResultadosNube(data.resultados);
        }
      } catch {
        // Silencioso
      } finally {
        setBuscandoNube(false);
      }
    }, 320);

    return () => clearTimeout(timer);
  }, [busqueda]);

  const conteosPorCategoria = useMemo(() => {
    const counts: Record<string, number> = { todas: 0, favoritas: 0 };
    Object.values(catalogoVoces).forEach((info: any) => {
      counts.todas += 1;
      if (info.favorita) counts.favoritas += 1;
      const cat = info.categoria || 'chilenas';
      counts[cat] = (counts[cat] || 0) + 1;
    });
    return counts;
  }, [catalogoVoces]);

  const vocesLocalesFiltradas = useMemo(() => {
    const q = busqueda.trim().toLowerCase();
    return Object.entries(catalogoVoces)
      .filter(([, info]: [string, any]) => {
        const catVoz = info.categoria || 'chilenas';
        const coincideCat =
          categoria === 'todas' ||
          (categoria === 'favoritas' && info.favorita) ||
          catVoz === categoria;
        const coincideTexto = !q || info.nombre.toLowerCase().includes(q) || (info.tag || '').toLowerCase().includes(q);
        return coincideCat && coincideTexto;
      })
      .sort((a: any, b: any) => (b[1].favorita ? 1 : 0) - (a[1].favorita ? 1 : 0));
  }, [catalogoVoces, categoria, busqueda]);

  const vozActualInfo: any = catalogoVoces[vozSeleccionada];

  const elegirVoz = (id: string) => {
    onSeleccionarVoz(id);
    setRecientes((prev) => [id, ...prev.filter((x) => x !== id)].slice(0, 4));
    setAbierto(false);
  };

  const toggleFavorita = async (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    try {
      const { apiUrl } = getBackendUrls();
      await fetch(`${apiUrl}/voces/favorita`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ voz_id: id }),
      });
      sfx.playClick();
      onVocesActualizadas();
    } catch {
      // Silencioso
    }
  };

  const preEscuchar = (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    setPreEscuchandoId(id);
    voice.setVoz(id);
    voice.hablar('Qué pasa mi sangre, sistemas de Harvis en línea.', true);
    setTimeout(() => setPreEscuchandoId(null), 3500);
  };

  const instalarYUsarDeNube = async (item: ResultadoNube) => {
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/voces/config`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          nuevo_famoso_nombre: item.titulo,
          nuevo_famoso_id: item.id,
          categoria: categoria === 'todas' || categoria === 'favoritas' ? 'chilenas' : categoria,
        }),
      });
      const data = await res.json();
      if (data.ok && data.voz_id) {
        sfx.playConfirm();
        onVocesActualizadas();
        elegirVoz(data.voz_id);
      }
    } catch {
      // Silencioso
    }
  };

  return (
    <div ref={contenedorRef} style={{ position: 'relative', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
      {/* Botón Disparador Estilo HUD */}
      <div style={{ display: 'flex', gap: '0.35rem', alignItems: 'center' }}>
        <button
          type="button"
          onClick={() => { sfx.playClick(); setAbierto(!abierto); }}
          style={{
            flex: 1,
            minWidth: 0,
            display: 'flex',
            justifyContent: 'space-between',
            alignItems: 'center',
            gap: '0.45rem',
            padding: '0.55rem 0.72rem',
            background: 'linear-gradient(135deg, rgba(255,255,255,0.04), rgba(234,179,8,0.06))',
            border: abierto ? '1px solid var(--accent)' : '1px solid var(--border-strong)',
            borderRadius: '10px',
            color: 'var(--text-primary)',
            fontSize: '0.76rem',
            fontWeight: 600,
            cursor: 'pointer',
            textAlign: 'left',
          }}
        >
          <div style={{ minWidth: 0, display: 'flex', flexDirection: 'column', gap: '2px' }}>
            <span style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {vozActualInfo ? vozActualInfo.nombre : 'Seleccionar identidad vocal...'}
            </span>
            {vozActualInfo?.tag && (
              <span style={{ fontSize: '0.63rem', color: 'var(--accent)', fontWeight: 700 }}>
                {vozActualInfo.tag} · Clic para cambiar o buscar
              </span>
            )}
          </div>
          <span style={{ color: 'var(--accent)', fontSize: '0.72rem', flexShrink: 0 }}>
            {abierto ? '▲' : '▼'}
          </span>
        </button>

        {vozSeleccionada && (
          <button
            type="button"
            title="Descartar esta voz de la lista"
            onClick={() => onEliminarVoz(vozSeleccionada)}
            style={{
              flexShrink: 0,
              width: '32px',
              height: '38px',
              background: 'rgba(239, 68, 68, 0.14)',
              border: '1px solid rgba(239, 68, 68, 0.45)',
              color: '#f87171',
              borderRadius: '10px',
              fontWeight: 700,
              fontSize: '0.8rem',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
            }}
          >
            ✕
          </button>
        )}
      </div>

      {/* Panel Flotante Glassmorphism con las 10 Mejoras */}
      {abierto && (
        <div
          style={{
            position: 'fixed',
            top: '95px',
            left: '24px',
            width: '410px',
            maxWidth: 'calc(100vw - 32px)',
            maxHeight: '78vh',
            background: 'rgba(11, 15, 22, 0.96)',
            backdropFilter: 'blur(18px)',
            border: '1px solid var(--accent)',
            borderRadius: '16px',
            boxShadow: '0 24px 60px rgba(0,0,0,0.9)',
            zIndex: 9999,
            display: 'flex',
            flexDirection: 'column',
            padding: '0.95rem',
            gap: '0.65rem',
          }}
        >
          {/* 1. Cabecera con contador y botón directo a Clonación Express */}
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
            <div>
              <span style={{ fontSize: '0.74rem', fontWeight: 800, letterSpacing: '0.09em', color: 'var(--accent)' }}>
                ESTUDIO DE IDENTIDAD VOCAL
              </span>
              <div style={{ fontSize: '0.65rem', color: '#9ca3af' }}>
                {Object.keys(catalogoVoces).length} voces cargadas · Buscador global conectado
              </div>
            </div>
            <div style={{ display: 'flex', gap: '0.4rem', alignItems: 'center' }}>
              <button
                type="button"
                onClick={() => { setAbierto(false); onAbrirEstudio(); }}
                style={{
                  padding: '0.3rem 0.6rem',
                  borderRadius: '7px',
                  background: 'var(--accent-soft)',
                  border: '1px solid var(--accent)',
                  color: 'var(--accent)',
                  fontSize: '0.67rem',
                  fontWeight: 700,
                  cursor: 'pointer',
                }}
              >
                + Clonar 10s
              </button>
              <button
                type="button"
                onClick={() => setAbierto(false)}
                style={{ background: '#161b22', border: '1px solid #30363d', borderRadius: '7px', color: '#9ca3af', cursor: 'pointer', padding: '0.25rem 0.5rem', fontSize: '0.78rem' }}
              >
                ✕
              </button>
            </div>
          </div>

          {/* 2. Buscador Instantáneo Híbrido */}
          <div style={{ position: 'relative' }}>
            <input
              type="text"
              autoFocus
              value={busqueda}
              onChange={(e) => setBusqueda(e.target.value)}
              placeholder="Buscar: Piñera, Loco Rene, Chile, Frutinovelas, Goku..."
              style={{
                width: '100%',
                padding: '0.58rem 2rem 0.58rem 0.8rem',
                background: '#161b22',
                border: '1px solid var(--accent)',
                borderRadius: '10px',
                color: '#f3f5f8',
                fontSize: '0.79rem',
                outline: 'none',
              }}
            />
            {busqueda && (
              <button
                type="button"
                onClick={() => setBusqueda('')}
                style={{ position: 'absolute', right: '8px', top: '50%', transform: 'translateY(-50%)', background: 'transparent', border: 'none', color: '#9ca3af', cursor: 'pointer', fontSize: '0.8rem' }}
              >
                ✕
              </button>
            )}
          </div>

          {/* 3. Barra de Últimas Voces Usadas */}
          {recientes.length > 0 && (
            <div style={{ display: 'flex', gap: '0.3rem', alignItems: 'center', flexWrap: 'wrap' }}>
              <span style={{ fontSize: '0.63rem', color: '#6b7280', fontWeight: 700 }}>RECIENTES:</span>
              {recientes.map((rid) => {
                const rinfo = catalogoVoces[rid];
                if (!rinfo) return null;
                return (
                  <button
                    key={rid}
                    type="button"
                    onClick={() => elegirVoz(rid)}
                    style={{
                      fontSize: '0.64rem',
                      padding: '2px 7px',
                      borderRadius: '6px',
                      background: '#1c2128',
                      border: '1px solid #30363d',
                      color: '#d1d5db',
                      cursor: 'pointer',
                      maxWidth: '110px',
                      whiteSpace: 'nowrap',
                      overflow: 'hidden',
                      textOverflow: 'ellipsis',
                    }}
                  >
                    {rinfo.nombre}
                  </button>
                );
              })}
            </div>
          )}

          {/* 4. Pestañas de Categoría con Contador Dinámico */}
          <div style={{ display: 'flex', gap: '0.32rem', flexWrap: 'wrap' }}>
            {CATEGORIAS.map((cat) => {
              const activa = categoria === cat.id;
              const count = conteosPorCategoria[cat.id] || 0;
              return (
                <button
                  key={cat.id}
                  type="button"
                  onClick={() => setCategoria(cat.id)}
                  style={{
                    padding: '0.26rem 0.58rem',
                    borderRadius: '999px',
                    fontSize: '0.67rem',
                    fontWeight: activa ? 700 : 500,
                    background: activa ? 'var(--accent)' : '#161b22',
                    color: activa ? '#0b0e14' : '#9ca3af',
                    border: activa ? '1px solid var(--accent)' : '1px solid #262c36',
                    cursor: 'pointer',
                  }}
                >
                  {cat.label} ({count})
                </button>
              );
            })}
          </div>

          {/* 5. Lista Scrolleable de Tarjetas Vocales */}
          <div style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.38rem', paddingRight: '3px' }}>
            {vocesLocalesFiltradas.map(([id, info]: [string, any]) => {
              const esActual = id === vozSeleccionada;
              const sonando = preEscuchandoId === id;
              return (
                <div
                  key={id}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: '0.45rem',
                    padding: '0.5rem 0.65rem',
                    borderRadius: '10px',
                    background: esActual ? 'rgba(234, 179, 8, 0.14)' : '#161b22',
                    border: esActual ? '1px solid var(--accent)' : '1px solid #21262d',
                  }}
                >
                  {/* Estrella Favorito */}
                  <button
                    type="button"
                    title="Marcar como favorita"
                    onClick={(e) => toggleFavorita(e, id)}
                    style={{
                      background: 'transparent',
                      border: 'none',
                      color: info.favorita ? '#facc15' : '#4b5563',
                      fontSize: '0.85rem',
                      cursor: 'pointer',
                      padding: 0,
                    }}
                  >
                    ★
                  </button>

                  {/* Nombre y Badge */}
                  <button
                    type="button"
                    onClick={() => elegirVoz(id)}
                    style={{
                      flex: 1,
                      minWidth: 0,
                      background: 'transparent',
                      border: 'none',
                      textAlign: 'left',
                      cursor: 'pointer',
                      display: 'flex',
                      flexDirection: 'column',
                      gap: '2px',
                    }}
                  >
                    <span
                      style={{
                        color: esActual ? 'var(--accent)' : '#f3f4f6',
                        fontSize: '0.76rem',
                        fontWeight: esActual ? 700 : 500,
                        whiteSpace: 'nowrap',
                        overflow: 'hidden',
                        textOverflow: 'ellipsis',
                      }}
                    >
                      {info.nombre}
                    </span>
                    <span style={{ fontSize: '0.62rem', color: '#9ca3af' }}>
                      {info.tag || '☁️ Fish Pro'} {esActual ? '· ACTIVA' : ''}
                    </span>
                  </button>

                  {/* Pre-escucha rápida */}
                  <button
                    type="button"
                    title="Pre-escuchar esta voz"
                    onClick={(e) => preEscuchar(e, id)}
                    style={{
                      padding: '4px 8px',
                      borderRadius: '6px',
                      background: sonando ? 'var(--accent)' : '#21262d',
                      border: '1px solid #30363d',
                      color: sonando ? '#0b0e14' : 'var(--accent)',
                      fontSize: '0.68rem',
                      fontWeight: 700,
                      cursor: 'pointer',
                    }}
                  >
                    {sonando ? '🔊' : '▶'}
                  </button>

                  {/* Botón X eliminar */}
                  <button
                    type="button"
                    title="Eliminar voz"
                    onClick={(e) => {
                      e.stopPropagation();
                      onEliminarVoz(id);
                    }}
                    style={{
                      padding: '4px 7px',
                      borderRadius: '6px',
                      background: 'rgba(239, 68, 68, 0.12)',
                      border: '1px solid rgba(239, 68, 68, 0.35)',
                      color: '#f87171',
                      fontSize: '0.68rem',
                      cursor: 'pointer',
                    }}
                  >
                    ✕
                  </button>
                </div>
              );
            })}

            {/* Resultados en Nube Global Fish Audio */}
            {busqueda.trim().length >= 2 && (
              <div style={{ marginTop: '0.45rem', paddingTop: '0.5rem', borderTop: '1px dashed #30363d' }}>
                <div style={{ fontSize: '0.68rem', color: 'var(--accent)', fontWeight: 700, marginBottom: '0.38rem' }}>
                  {buscandoNube ? 'Buscando en el catálogo global de Fish Audio...' : `Catálogo Global Fish Audio (${resultadosNube.length})`}
                </div>
                {resultadosNube.map((item) => (
                  <div
                    key={item.id}
                    style={{
                      display: 'flex',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      gap: '0.45rem',
                      padding: '0.45rem 0.65rem',
                      borderRadius: '9px',
                      background: '#121822',
                      border: '1px solid #1f2937',
                      marginBottom: '0.32rem',
                    }}
                  >
                    <div style={{ minWidth: 0 }}>
                      <div style={{ fontSize: '0.74rem', color: '#f3f4f6', fontWeight: 600, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                        {item.titulo}
                      </div>
                      <div style={{ fontSize: '0.63rem', color: '#9ca3af' }}>
                        Por {item.autor} · {item.usos} usos
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => instalarYUsarDeNube(item)}
                      style={{
                        flexShrink: 0,
                        padding: '0.3rem 0.6rem',
                        borderRadius: '7px',
                        background: 'var(--accent)',
                        color: '#0b0e14',
                        border: 'none',
                        fontSize: '0.68rem',
                        fontWeight: 700,
                        cursor: 'pointer',
                      }}
                    >
                      + Agregar
                    </button>
                  </div>
                ))}

                {!buscandoNube && resultadosNube.length === 0 && vocesLocalesFiltradas.length === 0 && (
                  <div style={{ padding: '0.7rem', background: '#161b22', borderRadius: '10px', fontSize: '0.72rem', color: '#9ca3af', textAlign: 'center' }}>
                    Nadie ha subido todavía esa voz pública a Fish Audio.
                    <br />
                    <button
                      type="button"
                      onClick={() => { setAbierto(false); onAbrirEstudio(); }}
                      style={{ marginTop: '0.45rem', padding: '0.38rem 0.75rem', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', borderRadius: '7px', fontSize: '0.71rem', fontWeight: 700, cursor: 'pointer' }}
                    >
                      Clonarla en 10s con un audio
                    </button>
                  </div>
                )}
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
'@
Write-Utf8NoBom -Path "frontend/src/components/hud/VoiceSelectorHUD.tsx" -Content $voiceSelectorCode

# ==============================================================================
# 3. INTEGRAR VoiceSelectorHUD EN LeftCore.tsx
# ==============================================================================
$leftCoreCode = @'
import { useState, useEffect } from 'react';
import { voice, VelocidadVoz, VozInfo } from '../../utils/voiceEngine';
import { sfx } from '../../utils/soundEngine';
import { getBackendUrls } from '../../services/config';
import { VoiceStudioModal } from '../modals/VoiceStudioModal';
import { VoiceSelectorHUD } from './VoiceSelectorHUD';

interface LeftCoreProps {
  estadoCore: string;
  escuchando: boolean;
  onToggleMicrofono: () => void;
  onDiagnostico: () => void;
}

export function LeftCore({ estadoCore, escuchando, onToggleMicrofono, onDiagnostico }: LeftCoreProps) {
  const [vozActiva, setVozActiva] = useState(true);
  const [catalogoVoces, setCatalogoVoces] = useState<Record<string, VozInfo>>({});
  const [vozSeleccionada, setVozSeleccionada] = useState(voice.getVozActual());
  const [velocidad, setVelocidad] = useState<VelocidadVoz>(voice.getVelocidadActual());
  const [volumen, setVolumen] = useState<number>(voice.getVolumenActual());
  const [sfxActivo, setSfxActivo] = useState<boolean>(sfx.isEnabled());
  const [modalEstudioAbierto, setModalEstudioAbierto] = useState(false);

  const cargarVoces = () => {
    voice.obtenerVocesDisponibles().then((voces) => {
      setCatalogoVoces(voces);
      const ids = Object.keys(voces);
      if (ids.length > 0 && !voces[voice.getVozActual()]) {
        setVozSeleccionada(ids[0]);
        voice.setVoz(ids[0]);
      } else {
        setVozSeleccionada(voice.getVozActual());
      }
    });
  };

  useEffect(() => {
    cargarVoces();
  }, []);

  const toggleVoz = () => {
    const nuevo = !vozActiva;
    setVozActiva(nuevo);
    voice.setHabilitada(nuevo);
    if (nuevo) voice.hablar('Síntesis de voz activada.', true);
  };

  const cambiarVoz = (nuevaVoz: string) => {
    setVozSeleccionada(nuevaVoz);
    voice.setVoz(nuevaVoz);
    sfx.playClick();
    if (vozActiva) voice.hablar('Identidad vocal actualizada.', true);
  };

  const eliminarVoz = async (idAEliminar: string) => {
    if (!idAEliminar) return;
    try {
      const { apiUrl } = getBackendUrls();
      await fetch(`${apiUrl}/voces/eliminar`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ voz_id: idAEliminar }),
      });
      sfx.playClick();
      const copia = { ...catalogoVoces };
      delete copia[idAEliminar];
      setCatalogoVoces(copia);

      if (idAEliminar === vozSeleccionada) {
        const siguiente = Object.keys(copia)[0] || '';
        if (siguiente) {
          setVozSeleccionada(siguiente);
          voice.setVoz(siguiente);
        }
      }
    } catch {
      // Silencioso
    }
  };

  const cambiarVelocidad = (nuevaVel: VelocidadVoz) => {
    setVelocidad(nuevaVel);
    voice.setVelocidad(nuevaVel);
    sfx.playClick();
    if (vozActiva) voice.hablar('Ritmo ajustado.', true);
  };

  const cambiarVolumen = (nuevoVol: number) => {
    setVolumen(nuevoVol);
    voice.setVolumen(nuevoVol);
  };

  const toggleSfx = () => {
    const nuevo = !sfxActivo;
    setSfxActivo(nuevo);
    sfx.setEnabled(nuevo);
    if (nuevo) sfx.playConfirm();
  };

  return (
    <>
      <aside className="hud-panel" style={{ display: 'flex', flexDirection: 'column', padding: '1.15rem', gap: '0.9rem', overflowY: 'auto' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <span style={{ fontSize: '0.72rem', fontWeight: 600, color: 'var(--text-secondary)', letterSpacing: '0.1em' }}>
            NÚCLEO
          </span>
          <span className="live-badge">● SISTEMAS EN LÍNEA</span>
        </div>

        {/* Reactor Central */}
        <div className="reactor-wrapper" style={{ padding: '0.6rem 0' }}>
          <div className={`reactor-ring ${escuchando ? 'reactor-listening' : ''}`} onClick={onToggleMicrofono}>
            <div className="reactor-ring-inner" />
            <div className="reactor-core">
              <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="var(--accent)" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3Z" />
                <path d="M19 10v2a7 7 0 0 1-14 0v-2" />
                <line x1="12" x2="12" y1="19" y2="22" />
              </svg>
              <span style={{ fontSize: '0.66rem', fontWeight: 700, letterSpacing: '0.12em', color: 'var(--text-primary)' }}>
                {escuchando ? 'ESCUCHANDO' : estadoCore === 'pensando' ? 'PROCESANDO' : 'HABLAR'}
              </span>
            </div>
          </div>
        </div>

        {/* Identidad Vocal HUD */}
        <div style={{ background: 'var(--bg-card)', padding: '0.8rem', borderRadius: '12px', border: '1px solid var(--border-subtle)', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.35rem' }}>
            <span style={{ fontSize: '0.72rem', fontWeight: 600, color: 'var(--text-secondary)' }}>Identidad Vocal</span>
            <div style={{ display: 'flex', gap: '0.3rem' }}>
              <button
                type="button"
                onClick={() => { sfx.playClick(); setModalEstudioAbierto(true); }}
                style={{ fontSize: '0.66rem', background: 'var(--bg-input)', color: 'var(--text-primary)', border: '1px solid var(--border-strong)', borderRadius: '6px', padding: '2px 7px', cursor: 'pointer', fontWeight: 600 }}
              >
                + Clonar / API
              </button>
              <button
                type="button"
                onClick={() => voice.hablar('Hola, sistemas de Harvis en línea y listos a tus órdenes.', true)}
                style={{ fontSize: '0.66rem', background: 'var(--accent-soft)', color: 'var(--accent)', border: '1px solid var(--border-strong)', borderRadius: '6px', padding: '2px 7px', cursor: 'pointer', fontWeight: 600 }}
              >
                Probar
              </button>
            </div>
          </div>

          <VoiceSelectorHUD
            catalogoVoces={catalogoVoces}
            vozSeleccionada={vozSeleccionada}
            onSeleccionarVoz={cambiarVoz}
            onEliminarVoz={eliminarVoz}
            onVocesActualizadas={cargarVoces}
            onAbrirEstudio={() => setModalEstudioAbierto(true)}
          />

          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.35rem' }}>
            {(['pausado', 'normal', 'agil'] as VelocidadVoz[]).map((vel) => (
              <button
                key={vel}
                type="button"
                onClick={() => cambiarVelocidad(vel)}
                style={{
                  padding: '0.32rem',
                  fontSize: '0.68rem',
                  borderRadius: '6px',
                  border: velocidad === vel ? '1px solid var(--accent)' : '1px solid var(--border-subtle)',
                  background: velocidad === vel ? 'var(--accent-soft)' : 'transparent',
                  color: velocidad === vel ? 'var(--accent)' : 'var(--text-secondary)',
                  cursor: 'pointer',
                  fontWeight: velocidad === vel ? 600 : 400,
                }}
              >
                {vel === 'pausado' ? 'Pausado' : vel === 'normal' ? 'Natural' : 'Ágil'}
              </button>
            ))}
          </div>
        </div>

        {/* Volumen del Host */}
        <div style={{ background: 'var(--bg-card)', padding: '0.75rem 0.85rem', borderRadius: '12px', border: '1px solid var(--border-subtle)' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.72rem', marginBottom: '0.35rem' }}>
            <span style={{ color: 'var(--text-secondary)', fontWeight: 600 }}>Volumen Host</span>
            <span style={{ color: 'var(--accent)', fontWeight: 700 }}>{Math.round(volumen * 100)}%</span>
          </div>
          <input
            type="range"
            min="0"
            max="1"
            step="0.05"
            value={volumen}
            onChange={(e) => cambiarVolumen(parseFloat(e.target.value))}
            style={{ width: '100%', accentColor: 'var(--accent)', cursor: 'pointer' }}
          />
        </div>

        {/* Controles Inferiores */}
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.45rem', marginTop: 'auto' }}>
          <button
            type="button"
            onClick={toggleSfx}
            style={{ padding: '0.5rem', background: 'var(--bg-card)', border: '1px solid var(--border-subtle)', borderRadius: '8px', color: 'var(--text-primary)', fontSize: '0.72rem', fontWeight: 600, cursor: 'pointer' }}
          >
            SFX: {sfxActivo ? 'On' : 'Off'}
          </button>
          <button
            type="button"
            onClick={() => { sfx.playClick(); onDiagnostico(); }}
            style={{ padding: '0.5rem', background: 'var(--accent)', border: 'none', borderRadius: '8px', color: '#fff', fontSize: '0.72rem', fontWeight: 600, cursor: 'pointer' }}
          >
            Diagnóstico
          </button>
        </div>
        <button
          type="button"
          onClick={toggleVoz}
          style={{ padding: '0.45rem', background: 'transparent', border: '1px solid var(--border-subtle)', borderRadius: '8px', color: 'var(--text-secondary)', fontSize: '0.7rem', cursor: 'pointer' }}
        >
          {vozActiva ? 'Silenciar Voz IA' : 'Activar Voz IA'}
        </button>
      </aside>

      <VoiceStudioModal
        abierto={modalEstudioAbierto}
        onClose={() => setModalEstudioAbierto(false)}
        onVocesActualizadas={cargarVoces}
      />
    </>
  );
}
'@
Write-Utf8NoBom -Path "frontend/src/components/hud/LeftCore.tsx" -Content $leftCoreCode

# ==============================================================================
# 4. REINICIAR CONTENEDORES Y CARGAR TODAS LAS VOCES CHILENAS Y PERSONAJES
# ==============================================================================
docker compose restart backend frontend
Start-Sleep -Seconds 3
$res = Invoke-RestMethod -Uri "http://localhost:8005/api/voces/precargar-categorias" -Method Post
Write-Host "`n✅ Listo! HUD de voces con 10 mejoras instalado y $($res.total_cargadas) voces cargadas (Chile: $($res.chilenas_count), Frutinovelas: $($res.frutinovelas_count))!" -ForegroundColor Green