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

app = FastAPI(title="H.A.R.V.I.S. Ultra-Realistic Spanish Voice Engine", version="22.0.0")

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

# Voces neuronales reales garantizadas (100% espanol, sin simbolos corruptos)
VOCES_BASE = {
    "edge:es-CL-LorenzoNeural": {
        "nombre": "Lorenzo - Chileno Natural (Voz Real)",
        "motor": "edge",
        "voice_code": "es-CL-LorenzoNeural",
        "categoria": "chilenas",
        "tag": "Chile Real"
    },
    "edge:es-CL-CatalinaNeural": {
        "nombre": "Catalina - Chilena Natural (Femenina)",
        "motor": "edge",
        "voice_code": "es-CL-CatalinaNeural",
        "categoria": "chilenas",
        "tag": "Chile Real"
    },
    "edge:es-CL-CatalinaNeural|callcenter": {
        "nombre": "Ejecutiva Call Center Chile (Atencion VIP)",
        "motor": "edge",
        "voice_code": "es-CL-CatalinaNeural",
        "categoria": "callcenter",
        "tag": "Call Center CL"
    },
    "edge:es-CO-SalomeNeural": {
        "nombre": "Salome - Ejecutiva Call Center Colombia",
        "motor": "edge",
        "voice_code": "es-CO-SalomeNeural",
        "categoria": "callcenter",
        "tag": "Call Center CO"
    },
    "edge:es-MX-DaliaNeural": {
        "nombre": "Dalia - Ejecutiva Atencion al Cliente Mexico",
        "motor": "edge",
        "voice_code": "es-MX-DaliaNeural",
        "categoria": "callcenter",
        "tag": "Call Center MX"
    },
    "edge:es-MX-JorgeNeural": {
        "nombre": "Jorge - Actor Doblaje Latino",
        "motor": "edge",
        "voice_code": "es-MX-JorgeNeural",
        "categoria": "peliculas",
        "tag": "Doblaje Latino"
    },
    "edge:es-AR-TomasNeural": {
        "nombre": "Tomas - Relator Deportivo Sudamericano",
        "motor": "edge",
        "voice_code": "es-AR-TomasNeural",
        "categoria": "futbol",
        "tag": "Relator Futbol"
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

def limpiar_texto_seguro(texto: str) -> str:
    # Elimina emojis y caracteres corruptos dejando solo ASCII + tildes espanolas
    limpio = re.sub(r"[^\x20-\x7E\u00C0-\u017F]", "", texto or "")
    return re.sub(r"\s+", " ", limpio).strip()

def es_modelo_espanol_valido(item: Dict[str, Any], palabras_clave: List[str]) -> bool:
    """Verifica estrictamente que el modelo hable espanol y su titulo coincida con la categoria."""
    langs = [str(l).lower() for l in (item.get("languages") or [])]
    titulo = (item.get("title") or "").lower()
    desc = (item.get("description") or "").lower()
    tags = [str(t).lower() for t in (item.get("tags") or [])]
    texto_total = f"{titulo} {desc} {' '.join(tags)}"

    # Descartar basura en chino, japones, ruso o sin idioma espanol
    if re.search(r"[\u4e00-\u9fff\u3040-\u30ff\u0400-\u04ff]", titulo):
        return False

    tiene_es = ("es" in langs) or any(w in texto_total for w in ["español", "espanol", "latino", "chile", "chileno", "mexicano", "castellano"])
    if not tiene_es:
        return False

    # Debe coincidir con al menos una palabra clave real de la categoria
    return any(pk in titulo for pk in palabras_clave)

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
    """Carga unicamente voces verificadas en espanol/latino con categorizacion estricta."""
    cfg = cargar_config_voz()
    fish_key = cfg.get("fish_api_key") or os.getenv("FISH_API_KEY", "")
    headers = {"Accept": "application/json"}
    if fish_key:
        headers["Authorization"] = f"Bearer {fish_key}"

    busquedas = [
        # (categoria, query_api, palabras_obligatorias_en_titulo)
        ("chilenas", "chile", ["chile", "chileno", "chilena"]),
        ("chilenas", "piñera", ["piñera", "pinera"]),
        ("chilenas", "loco rene", ["rene", "rené"]),
        ("chilenas", "papi micky", ["micky", "papi"]),
        ("chilenas", "31 minutos", ["31 minutos", "tulio", "bodoque", "calcetin", "juanin"]),
        ("chilenas", "julio cesar", ["julio cesar", "rodriguez"]),
        ("chilenas", "camiroaga", ["camiroaga", "felipe"]),
        ("chilenas", "don francisco", ["don francisco"]),
        ("chilenas", "kramer", ["kramer"]),
        ("chilenas", "guru guru", ["guru"]),

        ("frutinovelas", "frutinovelas", ["fruti"]),
        ("frutinovelas", "flaite", ["flaite", "flaites"]),
        ("frutinovelas", "marcianeke", ["marcianeke"]),
        ("frutinovelas", "jordan 23", ["jordan"]),
        ("frutinovelas", "pailita", ["pailita"]),
        ("frutinovelas", "cris mj", ["cris mj"]),
        ("frutinovelas", "bananero", ["bananero"]),

        ("anime", "goku latino", ["goku"]),
        ("anime", "vegeta latino", ["vegeta"]),
        ("anime", "cell latino", ["cell"]),
        ("anime", "naruto latino", ["naruto", "itachi", "madara", "kakashi"]),
        ("anime", "luffy latino", ["luffy", "zoro"]),
        ("anime", "gojo latino", ["gojo", "sukuna"]),
        ("anime", "freezer latino", ["freezer"]),
        ("anime", "mario castañeda", ["castañeda", "castaneda"]),

        ("caricaturas", "rick sanchez", ["rick"]),
        ("caricaturas", "morty latino", ["morty"]),
        ("caricaturas", "homero simpson", ["homero", "simpson"]),
        ("caricaturas", "bob esponja", ["bob esponja", "patricio", "calamardo"]),
        ("caricaturas", "shrek latino", ["shrek", "burro"]),
        ("caricaturas", "chavo del 8", ["chavo", "don ramon", "quico"]),

        ("peliculas", "iron man latino", ["iron man", "tony stark"]),
        ("peliculas", "batman latino", ["batman", "guason", "joker"]),
        ("peliculas", "deadpool latino", ["deadpool"]),
        ("peliculas", "darth vader latino", ["vader"]),
        ("peliculas", "doblaje latino", ["doblaje", "latino", "narrador"]),

        ("futbol", "claudio palma", ["palma"]),
        ("futbol", "mariano closs", ["closs"]),
        ("futbol", "martinoli", ["martinoli"]),
        ("futbol", "perro bermudez", ["bermudez"]),
        ("futbol", "relator futbol", ["futbol", "fútbol", "relator", "comentarista"]),

        ("callcenter", "asistente español", ["asistente", "virtual", "locutora", "recepcion"]),
        ("famosos", "dross", ["dross"]),
        ("famosos", "auronplay", ["auron"]),
        ("famosos", "ibai", ["ibai"]),
        ("famosos", "messi", ["messi"]),
        ("famosos", "jarvis", ["jarvis"]),
    ]

    curadas: Dict[str, Dict[str, str]] = {}

    async with httpx.AsyncClient(timeout=35.0) as client:
        for categoria, query, palabras_ok in busquedas:
            try:
                resp = await client.get(
                    "https://api.fish.audio/model",
                    params={
                        "title": query,
                        "language": "es",
                        "page_size": 15,
                        "page_number": 1,
                        "sort_by": "task_count"
                    },
                    headers=headers
                )
                if resp.status_code == 200:
                    for item in resp.json().get("items", []):
                        mid = item.get("_id")
                        titulo = limpiar_texto_seguro(item.get("title", ""))
                        if mid and titulo and mid not in curadas and es_modelo_espanol_valido(item, palabras_ok):
                            curadas[mid] = {
                                "id": mid,
                                "nombre": titulo,
                                "categoria": categoria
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

    catalogo: Dict[str, Any] = {}

    for perfil in cfg.get("perfiles_clonados", []):
        vid = f"fish_clone:{perfil['id']}"
        if vid not in ocultas:
            catalogo[vid] = {
                "nombre": f"Mi Voz Clonada: {limpiar_texto_seguro(perfil['nombre'])}",
                "motor": "fish_clone",
                "voice_code": perfil["id"],
                "categoria": "clonadas",
                "tag": "Voz Clonada Real",
                "favorita": vid in favoritas
            }

    for vid, info in VOCES_BASE.items():
        if vid not in ocultas:
            item = dict(info)
            item["nombre"] = limpiar_texto_seguro(item["nombre"])
            item["tag"] = limpiar_texto_seguro(item.get("tag", "Voz Real"))
            item["favorita"] = vid in favoritas
            catalogo[vid] = item

    tag_map = {
        "chilenas": "Chile / Personaje",
        "frutinovelas": "Frutinovelas / Urbano",
        "anime": "Anime Latino",
        "caricaturas": "Caricatura Latino",
        "peliculas": "Peliculas Latino",
        "futbol": "Relator Futbol",
        "callcenter": "Call Center",
        "famosos": "Famoso Espanol"
    }

    for vf in cfg.get("voces_fish", []):
        vid = f"fish_id:{vf['id']}"
        if vid not in ocultas:
            cat = vf.get("categoria", "chilenas")
            catalogo[vid] = {
                "nombre": limpiar_texto_seguro(vf["nombre"]),
                "motor": "fish_id",
                "voice_code": vf["id"],
                "categoria": cat,
                "tag": tag_map.get(cat, "Fish S3-Pro"),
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
                params={"title": q.strip(), "page_size": 25, "page_number": 1, "sort_by": "task_count"},
                headers=headers
            )
            if resp.status_code != 200:
                return {"ok": False, "resultados": [], "error": f"Fish API respondio {resp.status_code}"}

            items = resp.json().get("items", [])
            resultados = []
            for item in items:
                autor = item.get("author") or {}
                resultados.append({
                    "id": item.get("_id"),
                    "titulo": limpiar_texto_seguro(item.get("title", "Sin titulo")),
                    "usos": item.get("task_count", 0),
                    "autor": limpiar_texto_seguro(autor.get("nickname", "Comunidad"))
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
            "nombre": limpiar_texto_seguro(req.nuevo_famoso_nombre),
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
            description="Voz clonada realista desde H.A.R.V.I.S."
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
    nombre_limpio = limpiar_texto_seguro(nombre)
    perfil_id = re.sub(r"[^a-zA-Z0-9_-]", "_", nombre_limpio.lower())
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
        fish_model_id = await asyncio.to_thread(crear_modelo_persistente_fish, fish_key, nombre_limpio, wav_bytes)

    perfiles = [p for p in cfg.get("perfiles_clonados", []) if p["id"] != perfil_id]
    perfiles.append({
        "id": perfil_id,
        "nombre": nombre_limpio,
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
    pitch = "+4Hz" if "|callcenter" in raw_code else "+0Hz"

    communicate = edge_tts.Communicate(text=texto_limpio, voice=voice_code, rate=req.rate, pitch=pitch)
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
            "Motor de Voces Reales en Espanol y Clonacion S3-Pro activo",
            "Sincronizacion PC - Movil activa"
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
        return {"tipo": "tarjeta", "titulo": "DESPLEGANDO NETFLIX", "mensaje": "Abriendo catalogo de Netflix.", "voz": "Abriendo Netflix.", "accion_pc": {"tipo": "abrir_web", "valor": "https://www.netflix.com"}, "badge": "CINE"}

    if "youtube" in cmd_lower:
        return {"tipo": "tarjeta", "titulo": "DESPLEGANDO YOUTUBE", "mensaje": "Abriendo plataforma YouTube.", "voz": "Abriendo YouTube.", "accion_pc": {"tipo": "abrir_web", "valor": "https://www.youtube.com"}, "badge": "MEDIA"}

    if any(p in cmd_lower for p in ["lloviendo", "lluvia", "clima", "temperatura"]):
        return {"tipo": "tarjeta", "titulo": "RADAR METEOROLOGICO", "mensaje": "Conectando con satelite Windy para verificar precipitaciones.", "voz": "Abriendo el radar del clima para verificar si esta lloviendo.", "accion_pc": {"tipo": "abrir_web", "valor": "https://www.windy.com"}, "badge": "CLIMA"}

    if cmd_lower.startswith("abrir_web:"):
        url = cmd.split(":", 1)[1]
        return {"tipo": "tarjeta", "titulo": "ENLACE DESPLEGADO", "mensaje": f"Abriendo: {url}", "voz": "Enlace desplegado.", "accion_pc": {"tipo": "abrir_web", "valor": url}, "badge": "RED // OK"}

    if any(p in cmd_lower for p in ["hola", "buenos dias", "buenos días", "buenas tardes", "buenas noches"]):
        return {"tipo": "respuesta", "mensaje": "Sistemas en linea. Todos los modulos estan operativos.", "voz": "Sistemas en linea. Todos los modulos estan operativos."}

    if "hora" in cmd_lower:
        ahora = datetime.now().strftime("%H:%M")
        return {"tipo": "respuesta", "mensaje": f"La hora actual del sistema es {ahora}.", "voz": f"Son las {ahora}."}

    if "diagnóstico" in cmd_lower or "diagnostico" in cmd_lower or "estado" in cmd_lower:
        return {"tipo": "tarjeta", "titulo": "DIAGNOSTICO DE INTEGRIDAD", "mensaje": f"Nodos activos: {len(manager.active_connections)} | Base SQLite: Operativa.", "voz": f"Diagnostico completado. Tenemos {len(manager.active_connections)} dispositivos en linea.", "badge": "100% OK"}

    return {"tipo": "respuesta", "mensaje": f"Instruccion procesada: {cmd}.", "voz": f"Instruccion procesada: {cmd}."}

@app.get("/api/status")
async def status():
    return {"estado": "SISTEMAS EN LINEA", "version": "22.0.0", "nodos": len(manager.active_connections)}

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
# ==============================================================================
# MODULO DE CONTROL REMOTO TOTAL PC <-> MOVIL (20 MEJORAS)
# ==============================================================================
ALARMAS_ACTIVAS: List[Dict[str, Any]] = []
ULTIMA_PANTALLA_B64: str = ""

class AlarmaCreate(BaseModel):
    hora: str
    etiqueta: str = "Alarma H.A.R.V.I.S."

@app.get("/api/remoto/alarmas")
async def listar_alarmas():
    return {"alarmas": ALARMAS_ACTIVAS}

@app.post("/api/remoto/alarmas")
async def crear_alarma(req: AlarmaCreate):
    item = {
        "id": f"alm_{int(datetime.now().timestamp() * 1000)}",
        "hora": req.hora.strip(),
        "etiqueta": limpiar_texto_seguro(req.etiqueta),
        "activa": True
    }
    ALARMAS_ACTIVAS.append(item)
    return {"ok": True, "alarma": item, "alarmas": ALARMAS_ACTIVAS}

@app.delete("/api/remoto/alarmas/{alarma_id}")
async def borrar_alarma(alarma_id: str):
    global ALARMAS_ACTIVAS
    ALARMAS_ACTIVAS = [a for a in ALARMAS_ACTIVAS if a["id"] != alarma_id]
    return {"ok": True, "alarmas": ALARMAS_ACTIVAS}

@app.post("/api/remoto/subir-archivo")
async def recibir_archivo_movil(archivo: UploadFile = File(...)):
    os.makedirs("/app/data/recibidos_movil", exist_ok=True)
    nombre_seguro = re.sub(r"[^a-zA-Z0-9._-]", "_", archivo.filename or "archivo_movil.bin")
    destino = os.path.join("/app/data/recibidos_movil", f"{int(datetime.now().timestamp())}_{nombre_seguro}")
    data = await archivo.read()
    with open(destino, "wb") as f:
        f.write(data)
    await manager.broadcast({
        "tipo": "respuesta",
        "mensaje": f"Archivo recibido desde el celular: {nombre_seguro} ({round(len(data)/1024, 1)} KB)",
        "voz": f"Archivo {nombre_seguro} transferido desde tu celular."
    })
    return {"ok": True, "archivo": nombre_seguro, "bytes": len(data)}

async def vigilante_alarmas_loop():
    disparadas_minuto = set()
    while True:
        try:
            ahora_hhmm = datetime.now().strftime("%H:%M")
            for alm in list(ALARMAS_ACTIVAS):
                clave = f"{alm['id']}_{ahora_hhmm}"
                if alm.get("activa") and alm.get("hora") == ahora_hhmm and clave not in disparadas_minuto:
                    disparadas_minuto.add(clave)
                    await manager.broadcast({
                        "tipo": "alarma_disparada",
                        "titulo": f"ALARMA {ahora_hhmm}",
                        "mensaje": alm["etiqueta"],
                        "voz": f"Atencion, son las {ahora_hhmm}. {alm['etiqueta']}"
                    })
        except Exception:
            pass
        await asyncio.sleep(5)

@app.on_event("startup")
async def iniciar_tareas_remotas():
    asyncio.create_task(vigilante_alarmas_loop())

@app.websocket("/ws/remoto")
async def websocket_remoto(websocket: WebSocket):
    await manager.connect(websocket)
    try:
        while True:
            data = await websocket.receive_json()
            t = data.get("tipo", "")

            if t == "accion_host":
                accion = data.get("accion", {})
                await manager.broadcast({"tipo": "ejecutar_en_host", "accion": accion})
            elif t in ["pantalla_frame", "lista_procesos", "telemetria_pc", "host_online"]:
                await manager.broadcast(data)
            elif t == "walkie_talkie":
                texto = limpiar_texto_seguro(data.get("texto", ""))
                if texto:
                    await manager.broadcast({
                        "tipo": "respuesta",
                        "mensaje": f"[Intercomunicador Movil]: {texto}",
                        "voz": texto
                    })
    except WebSocketDisconnect:
        manager.disconnect(websocket)