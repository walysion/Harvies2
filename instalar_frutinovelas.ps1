Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

# ==============================================================================
# 1. BACKEND: CATEGORÍA FRUTINOVELAS & CHILENAS FLAITES + PRUEBA EN DIRECTO
# ==============================================================================
@'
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

app = FastAPI(title="H.A.R.V.I.S. Frutinovelas & Chilenas Flaites Core", version="20.0.0")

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

VOCES_BASE = {
    "edge:es-CL-LorenzoNeural": {
        "nombre": "Lorenzo — Voz Chilena Natural (Masculina)",
        "motor": "edge",
        "voice_code": "es-CL-LorenzoNeural",
        "categoria": "chilenas"
    },
    "edge:es-CL-LorenzoNeural|flaite": {
        "nombre": "Chileno Calle / Rápido (Base Local)",
        "motor": "edge",
        "voice_code": "es-CL-LorenzoNeural",
        "categoria": "frutinovelas"
    },
    "edge:es-CL-CatalinaNeural": {
        "nombre": "Catalina — Voz Chilena / TV & Ejecutiva",
        "motor": "edge",
        "voice_code": "es-CL-CatalinaNeural",
        "categoria": "chilenas"
    },
    "edge:es-CL-CatalinaNeural|callcenter": {
        "nombre": "Ejecutiva Call Center Chile (Amable & Clara)",
        "motor": "edge",
        "voice_code": "es-CL-CatalinaNeural",
        "categoria": "callcenter"
    },
    "edge:es-CO-SalomeNeural": {
        "nombre": "Salomé — Ejecutiva Call Center Latino (Atención VIP)",
        "motor": "edge",
        "voice_code": "es-CO-SalomeNeural",
        "categoria": "callcenter"
    },
    "edge:es-MX-DaliaNeural": {
        "nombre": "Dalia — Asistente Ejecutiva México",
        "motor": "edge",
        "voice_code": "es-MX-DaliaNeural",
        "categoria": "callcenter"
    },
    "edge:es-MX-JorgeNeural": {
        "nombre": "Jorge — Locutor Doblaje Mexicano",
        "motor": "edge",
        "voice_code": "es-MX-JorgeNeural",
        "categoria": "caricaturas"
    },
    "edge:es-AR-TomasNeural": {
        "nombre": "Tomás — Relator Fútbol Sudamericano",
        "motor": "edge",
        "voice_code": "es-AR-TomasNeural",
        "categoria": "futbol"
    }
}

def cargar_config_voz() -> Dict[str, Any]:
    if os.path.exists(CONFIG_VOZ_PATH):
        try:
            with open(CONFIG_VOZ_PATH, "r", encoding="utf-8") as f:
                data = json.load(f)
                if "voces_ocultas" not in data:
                    data["voces_ocultas"] = []
                return data
        except Exception:
            pass
    return {
        "fish_api_key": os.getenv("FISH_API_KEY", ""),
        "fish_modelo": "s3-pro-free",
        "voces_fish": [],
        "perfiles_clonados": [],
        "voces_ocultas": []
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
    categoria: Optional[str] = "frutinovelas"

class EliminarVozRequest(BaseModel):
    voz_id: str

def limpiar_texto_tts(texto: str) -> str:
    texto = re.sub(r"https?://\S+", "enlace web", texto)
    texto = re.sub(r"[*#_`>|/«»]", " ", texto)
    texto = re.sub(r"\s+", " ", texto).strip()
    return texto

@app.post("/api/voces/precargar-categorias")
async def precargar_voces_por_categoria():
    """Busca y descarga voces de Frutinovelas, Chilenas Flaites, Torneo de Cell, TV Chile, Anime y Famosos."""
    cfg = cargar_config_voz()
    fish_key = cfg.get("fish_api_key") or os.getenv("FISH_API_KEY", "")
    headers = {"Accept": "application/json"}
    if fish_key:
        headers["Authorization"] = f"Bearer {fish_key}"

    consultas_por_categoria = [
        # 1. Frutinovelas & Chilenas Flaites / Calle
        ("frutinovelas", "frutinovelas", 10),
        ("frutinovelas", "fruti novelas", 8),
        ("frutinovelas", "frutinovela", 8),
        ("frutinovelas", "flaite", 12),
        ("frutinovelas", "chileno flaite", 10),
        ("frutinovelas", "flaites", 8),
        ("frutinovelas", "shia", 6),
        ("frutinovelas", "corte", 6),
        ("frutinovelas", "weon", 6),
        ("frutinovelas", "pastero", 5),
        ("frutinovelas", "marciano", 6),
        ("frutinovelas", "marcianeke", 6),
        ("frutinovelas", "jordan 23", 6),
        ("frutinovelas", "pailita", 6),
        ("frutinovelas", "cris mj", 6),
        ("frutinovelas", "el bananero", 6),

        # 2. Torneo de Cell, Farándula Chilena, JB The Voice & TV Chile
        ("chilenas", "piñera", 8),
        ("chilenas", "pinera", 5),
        ("chilenas", "loco rene", 6),
        ("chilenas", "ñackson", 6),
        ("chilenas", "nackson", 5),
        ("chilenas", "papi micky", 6),
        ("chilenas", "carlitos vera", 6),
        ("chilenas", "jb the voice", 8),
        ("chilenas", "torneo de cell", 8),
        ("chilenas", "chile", 10),
        ("chilenas", "chileno", 10),
        ("chilenas", "julio cesar rodriguez", 5),
        ("chilenas", "felipe camiroaga", 5),
        ("chilenas", "don francisco", 5),
        ("chilenas", "31 minutos", 6),

        # 3. Las voces más famosas del mundo
        ("famosos", "spanish", 20),
        ("famosos", "latino", 15),
        ("famosos", "dross", 5),
        ("famosos", "auronplay", 5),
        ("famosos", "ibai", 5),
        ("famosos", "messi", 5),
        ("famosos", "jarvis", 6),

        # 4. Animes más vistos (Latino)
        ("anime", "goku latino", 5),
        ("anime", "vegeta latino", 5),
        ("anime", "cell latino", 5),
        ("anime", "naruto latino", 5),
        ("anime", "luffy español", 5),
        ("anime", "gojo latino", 4),
        ("anime", "tanjiro latino", 4),
        ("anime", "eren latino", 4),
        ("anime", "freezer latino", 4),
        ("anime", "mario castañeda", 5),

        # 5. Caricaturas & Doblaje Latino
        ("caricaturas", "rick sanchez", 6),
        ("caricaturas", "rick y morty", 6),
        ("caricaturas", "homero simpson", 6),
        ("caricaturas", "bob esponja", 5),
        ("caricaturas", "shrek latino", 5),

        # 6. Actores de Película (Audio Latino)
        ("peliculas", "iron man latino", 5),
        ("peliculas", "batman latino", 5),
        ("peliculas", "deadpool latino", 5),
        ("peliculas", "darth vader latino", 4),
        ("peliculas", "joker latino", 4),

        # 7. Comentaristas de Fútbol
        ("futbol", "claudio palma", 6),
        ("futbol", "mariano closs", 5),
        ("futbol", "christian martinoli", 5),
        ("futbol", "perro bermudez", 5),
        ("futbol", "relator futbol", 5),

        # 8. Ejecutivas de Call Center
        ("callcenter", "call center español", 6),
        ("callcenter", "asistente virtual español", 6),
        ("callcenter", "atencion al cliente", 5),
    ]

    curadas: Dict[str, Dict[str, str]] = {}

    async with httpx.AsyncClient(timeout=35.0) as client:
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

        # También buscar por tags de Fish Audio (ej. "chile", "flaite", "frutinovelas")
        for tag_query in ["chile", "flaite", "frutinovelas"]:
            try:
                resp_tag = await client.get(
                    "https://api.fish.audio/model",
                    params={"tag": tag_query, "page_size": 20, "page_number": 1, "sort_by": "task_count"},
                    headers=headers
                )
                if resp_tag.status_code == 200:
                    for item in resp_tag.json().get("items", []):
                        mid = item.get("_id")
                        titulo = (item.get("title") or "").strip()
                        if mid and titulo and mid not in curadas:
                            curadas[mid] = {"id": mid, "nombre": titulo, "categoria": "frutinovelas"}
            except Exception:
                continue

    cfg["voces_fish"] = list(curadas.values())
    guardar_config_voz(cfg)
    return {
        "ok": True,
        "total_cargadas": len(cfg["voces_fish"]),
        "frutinovelas_count": sum(1 for v in cfg["voces_fish"] if v["categoria"] == "frutinovelas"),
        "chilenas_count": sum(1 for v in cfg["voces_fish"] if v["categoria"] == "chilenas"),
        "anime_count": sum(1 for v in cfg["voces_fish"] if v["categoria"] == "anime")
    }

@app.get("/api/voces")
async def listar_voces():
    cfg = cargar_config_voz()
    ocultas = set(cfg.get("voces_ocultas", []))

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
                "nombre": f"★ Mi Voz Clonada: {perfil['nombre']}",
                "motor": "fish_clone",
                "voice_code": perfil["id"],
                "categoria": "clonadas"
            }

    for vid, info in VOCES_BASE.items():
        if vid not in ocultas:
            catalogo[vid] = info

    for vf in cfg.get("voces_fish", []):
        vid = f"fish_id:{vf['id']}"
        if vid not in ocultas:
            catalogo[vid] = {
                "nombre": vf["nombre"],
                "motor": "fish_id",
                "voice_code": vf["id"],
                "categoria": vf.get("categoria", "frutinovelas")
            }

    return {
        "voces": catalogo,
        "tiene_fish": bool(cfg.get("fish_api_key")),
        "total_voces": len(catalogo),
        "perfiles_clonados": cfg.get("perfiles_clonados", [])
    }

@app.post("/api/voces/eliminar")
async def eliminar_voz(req: EliminarVozRequest):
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
                    "descripcion": (item.get("description") or "")[:90],
                    "tags": item.get("tags") or [],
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
            "categoria": req.categoria or "frutinovelas"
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
            print(f"⚠️ Error Fish Audio: {e}")
            traceback.print_exc()

    raw_code = req.voz.split(":", 1)[1] if req.voz.startswith("edge:") else "es-CL-LorenzoNeural"
    voice_code = raw_code.split("|")[0]
    pitch = "+4Hz" if "|callcenter" in raw_code else ("-2Hz" if "|flaite" in raw_code else "+0Hz")
    rate = "+10%" if "|flaite" in raw_code else req.rate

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
            "Frutinovelas, Chilenas Flaites y Torneo de Cell cargados",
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
    return {"estado": "SISTEMAS EN LÍNEA", "version": "20.0.0", "nodos": len(manager.active_connections)}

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
'@ | Set-Content -Path "backend/app/main.py" -Encoding UTF8

# ==============================================================================
# 2. FRONTEND: AGREGAR CATEGORÍA FRUTINOVELAS & CHILENAS FLAITES EN LeftCore.tsx
# ==============================================================================
@'
import { useState, useEffect, useMemo } from 'react';
import { voice, VelocidadVoz, VozInfo } from '../../utils/voiceEngine';
import { sfx } from '../../utils/soundEngine';
import { getBackendUrls } from '../../services/config';
import { VoiceStudioModal } from '../modals/VoiceStudioModal';

interface LeftCoreProps {
  estadoCore: string;
  escuchando: boolean;
  onToggleMicrofono: () => void;
  onDiagnostico: () => void;
}

const CATEGORIAS_LABELS: Record<string, string> = {
  todas: 'Todas las categorías',
  frutinovelas: '🍓 Frutinovelas & Chilenas Flaites',
  chilenas: '🇨🇱 Torneo de Cell, TV & Chile',
  famosos: '⭐ Las Más Famosas del Mundo',
  anime: '🔥 Animes Más Vistos (Latino)',
  caricaturas: '🎬 Caricaturas & Doblaje',
  peliculas: '🎥 Actores de Película (Latino)',
  futbol: '⚽ Comentaristas de Fútbol',
  callcenter: '🎧 Ejecutivas Call Center',
  clonadas: '★ Mi Voz Clonada',
};

export function LeftCore({ estadoCore, escuchando, onToggleMicrofono, onDiagnostico }: LeftCoreProps) {
  const [vozActiva, setVozActiva] = useState(true);
  const [catalogoVoces, setCatalogoVoces] = useState<Record<string, VozInfo>>({});
  const [categoriaActiva, setCategoriaActiva] = useState<string>('frutinovelas');
  const [vozSeleccionada, setVozSeleccionada] = useState(voice.getVozActual());
  const [velocidad, setVelocidad] = useState<VelocidadVoz>(voice.getVelocidadActual());
  const [volumen, setVolumen] = useState<number>(voice.getVolumenActual());
  const [sfxActivo, setSfxActivo] = useState<boolean>(sfx.isEnabled());
  const [modalEstudioAbierto, setModalEstudioAbierto] = useState(false);

  const cargarVoces = () => {
    voice.obtenerVocesDisponibles().then((voces) => {
      setCatalogoVoces(voces);
      const filtradas = Object.entries(voces).filter(([, info]) => (info as any).categoria === categoriaActiva);
      const ids = filtradas.length > 0 ? filtradas.map(([id]) => id) : Object.keys(voces);
      if (ids.length > 0 && !ids.includes(voice.getVozActual())) {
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

  const vocesFiltradas = useMemo(() => {
    const entries = Object.entries(catalogoVoces);
    if (categoriaActiva === 'todas') return entries;
    return entries.filter(([, info]) => (info as any).categoria === categoriaActiva);
  }, [catalogoVoces, categoriaActiva]);

  const cambiarCategoria = (nuevaCat: string) => {
    setCategoriaActiva(nuevaCat);
    const filtradas = nuevaCat === 'todas'
      ? Object.entries(catalogoVoces)
      : Object.entries(catalogoVoces).filter(([, info]) => (info as any).categoria === nuevaCat);

    if (filtradas.length > 0) {
      const primeraId = filtradas[0][0];
      setVozSeleccionada(primeraId);
      voice.setVoz(primeraId);
    }
  };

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
    if (vozActiva) voice.hablar('Qué pasa mi sangre, sistemas de Harvis listos.', true);
  };

  const eliminarVozActual = async () => {
    if (!vozSeleccionada) return;
    try {
      const { apiUrl } = getBackendUrls();
      await fetch(`${apiUrl}/voces/eliminar`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ voz_id: vozSeleccionada }),
      });
      sfx.playClick();
      const copia = { ...catalogoVoces };
      delete copia[vozSeleccionada];
      setCatalogoVoces(copia);

      const restantes = categoriaActiva === 'todas'
        ? Object.keys(copia)
        : Object.entries(copia)
            .filter(([, info]) => (info as any).categoria === categoriaActiva)
            .map(([id]) => id);

      const siguiente = restantes[0] || Object.keys(copia)[0] || '';
      if (siguiente) {
        setVozSeleccionada(siguiente);
        voice.setVoz(siguiente);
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

        {/* Identidad Vocal por Categorías + Botón X */}
        <div style={{ background: 'var(--bg-card)', padding: '0.8rem', borderRadius: '12px', border: '1px solid var(--border-subtle)', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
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
                onClick={() => voice.hablar('Qué pasa mi sangre, sistemas de Harvis en línea y listos.', true)}
                style={{ fontSize: '0.66rem', background: 'var(--accent-soft)', color: 'var(--accent)', border: '1px solid var(--border-strong)', borderRadius: '6px', padding: '2px 7px', cursor: 'pointer', fontWeight: 600 }}
              >
                Probar
              </button>
            </div>
          </div>

          <select
            value={categoriaActiva}
            onChange={(e) => cambiarCategoria(e.target.value)}
            style={{ width: '100%', padding: '0.45rem 0.6rem', background: 'var(--bg-input)', color: 'var(--accent)', border: '1px solid var(--border-strong)', borderRadius: '8px', fontSize: '0.75rem', fontWeight: 600, outline: 'none' }}
          >
            {Object.entries(CATEGORIAS_LABELS).map(([key, label]) => (
              <option key={key} value={key} style={{ background: '#11161d', color: '#f3f5f8' }}>
                {label}
              </option>
            ))}
          </select>

          <div style={{ display: 'flex', gap: '0.35rem', alignItems: 'center' }}>
            <select
              value={vozSeleccionada}
              onChange={(e) => cambiarVoz(e.target.value)}
              style={{ flex: 1, minWidth: 0, padding: '0.5rem 0.6rem', background: 'var(--bg-input)', color: 'var(--text-primary)', border: '1px solid var(--border-strong)', borderRadius: '8px', fontSize: '0.76rem', outline: 'none' }}
            >
              {vocesFiltradas.length === 0 ? (
                <option value="" style={{ background: '#11161d', color: '#9ca3af' }}>
                  Sin voces en esta categoría
                </option>
              ) : (
                vocesFiltradas.map(([id, info]) => (
                  <option key={id} value={id} style={{ background: '#11161d', color: '#f3f5f8' }}>
                    {info.nombre}
                  </option>
                ))
              )}
            </select>

            <button
              type="button"
              title="Eliminar esta voz de la lista"
              onClick={eliminarVozActual}
              style={{ flexShrink: 0, width: '30px', height: '32px', background: 'rgba(239, 68, 68, 0.14)', border: '1px solid rgba(239, 68, 68, 0.45)', color: '#f87171', borderRadius: '8px', fontWeight: 700, fontSize: '0.78rem', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}
            >
              ✕
            </button>
          </div>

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
'@ | Set-Content -Path "frontend/src/components/hud/LeftCore.tsx" -Encoding UTF8

# ==============================================================================
# 3. REINICIAR SERVICIOS Y CARGAR VOCES DE FRUTINOVELAS & FLAITES
# ==============================================================================
docker compose restart backend frontend
Start-Sleep -Seconds 3
$res = Invoke-RestMethod -Uri "http://localhost:8005/api/voces/precargar-categorias" -Method Post
Write-Host "`nListo! Total cargadas: $($res.total_cargadas) voces (Frutinovelas/Flaites: $($res.frutinovelas_count), Chile/Torneo Cell: $($res.chilenas_count))!" -ForegroundColor Green