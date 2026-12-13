Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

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

app = FastAPI(title="H.A.R.V.I.S. Doblaje Mexicano, Caricaturas & Personajes Core", version="17.0.0")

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

# Respaldos únicamente con acento mexicano / latino
VOCES_GRATIS = {
    "edge:es-MX-JorgeNeural": {"nombre": "Jorge (Respaldo — Doblaje México)", "motor": "edge", "voice_code": "es-MX-JorgeNeural"},
    "edge:es-MX-DaliaNeural": {"nombre": "Dalia (Respaldo — Femenina México)", "motor": "edge", "voice_code": "es-MX-DaliaNeural"},
    "edge:es-CL-LorenzoNeural": {"nombre": "Lorenzo (Respaldo — Chile)", "motor": "edge", "voice_code": "es-CL-LorenzoNeural"},
}

def cargar_config_voz() -> Dict[str, Any]:
    if os.path.exists(CONFIG_VOZ_PATH):
        try:
            with open(CONFIG_VOZ_PATH, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            pass
    return {
        "fish_api_key": os.getenv("FISH_API_KEY", ""),
        "fish_modelo": "s3-pro-free",
        "voces_fish": [],
        "perfiles_clonados": []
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
    voz: str = "edge:es-MX-JorgeNeural"
    rate: str = "+0%"

class FishConfigRequest(BaseModel):
    fish_api_key: Optional[str] = None
    nuevo_famoso_nombre: Optional[str] = None
    nuevo_famoso_id: Optional[str] = None

def limpiar_texto_tts(texto: str) -> str:
    texto = re.sub(r"https?://\S+", "enlace web", texto)
    texto = re.sub(r"[*#_`>|/«»]", " ", texto)
    texto = re.sub(r"\s+", " ", texto).strip()
    return texto

@app.post("/api/voces/precargar-latam")
async def precargar_voces_latam_y_caricaturas():
    """Busca y guarda voces de doblaje mexicano/latino, caricaturas (Rick & Morty, Goku, etc.) y personajes como Piñera."""
    cfg = cargar_config_voz()
    fish_key = cfg.get("fish_api_key") or os.getenv("FISH_API_KEY", "")
    headers = {"Accept": "application/json"}
    if fish_key:
        headers["Authorization"] = f"Bearer {fish_key}"

    # Consultas dirigidas exclusivamente a doblaje latino/mexicano, caricaturas y personajes solicitados
    consultas = [
        {"title": "piñera", "page_size": 8, "sort_by": "task_count"},
        {"title": "pinera", "page_size": 5, "sort_by": "task_count"},
        {"title": "rick sanchez", "page_size": 8, "sort_by": "task_count"},
        {"title": "rick y morty", "page_size": 8, "sort_by": "task_count"},
        {"title": "morty", "page_size": 6, "sort_by": "task_count"},
        {"title": "doblaje latino", "page_size": 15, "sort_by": "task_count"},
        {"title": "mexicano", "page_size": 12, "sort_by": "task_count"},
        {"title": "goku", "page_size": 6, "sort_by": "task_count"},
        {"title": "vegeta", "page_size": 5, "sort_by": "task_count"},
        {"title": "homero", "page_size": 6, "sort_by": "task_count"},
        {"title": "bob esponja", "page_size": 6, "sort_by": "task_count"},
        {"title": "shrek", "page_size": 5, "sort_by": "task_count"},
        {"title": "batman latino", "page_size": 5, "sort_by": "task_count"},
        {"title": "iron man latino", "page_size": 5, "sort_by": "task_count"},
        {"title": "mario castañeda", "page_size": 5, "sort_by": "task_count"},
        {"title": "humberto velez", "page_size": 5, "sort_by": "task_count"},
    ]

    # Limpiar lista anterior para dejar solo las solicitadas
    curadas: Dict[str, Dict[str, str]] = {}

    async with httpx.AsyncClient(timeout=25.0) as client:
        for params in consultas:
            try:
                params["page_number"] = 1
                resp = await client.get("https://api.fish.audio/model", params=params, headers=headers)
                if resp.status_code == 200:
                    for item in resp.json().get("items", []):
                        mid = item.get("_id")
                        titulo = (item.get("title") or "").strip()
                        if mid and titulo and mid not in curadas:
                            curadas[mid] = {"id": mid, "nombre": titulo}
            except Exception:
                continue

    cfg["voces_fish"] = list(curadas.values())[:75]
    guardar_config_voz(cfg)
    return {"ok": True, "total_cargadas": len(cfg["voces_fish"])}

@app.get("/api/voces")
async def listar_voces():
    cfg = cargar_config_voz()
    if len(cfg.get("voces_fish", [])) == 0 and (cfg.get("fish_api_key") or os.getenv("FISH_API_KEY")):
        try:
            await precargar_voces_latam_y_caricaturas()
            cfg = cargar_config_voz()
        except Exception:
            pass

    catalogo: Dict[str, Any] = {}

    # 1. Voces clonadas del usuario
    for perfil in cfg.get("perfiles_clonados", []):
        catalogo[f"fish_clone:{perfil['id']}"] = {
            "nombre": f"★ Mi Voz Clonada: {perfil['nombre']}",
            "motor": "fish_clone",
            "voice_code": perfil["id"]
        }

    # 2. Voces de Doblaje Latino, Caricaturas & Personajes
    for vf in cfg.get("voces_fish", []):
        catalogo[f"fish_id:{vf['id']}"] = {
            "nombre": f"Doblaje / Personaje: {vf['nombre']}",
            "motor": "fish_id",
            "voice_code": vf["id"]
        }

    catalogo.update(VOCES_GRATIS)

    return {
        "voces": catalogo,
        "tiene_fish": bool(cfg.get("fish_api_key")),
        "total_famosos": len(cfg.get("voces_fish", [])),
        "perfiles_clonados": cfg.get("perfiles_clonados", [])
    }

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

    voz_seleccionada = "edge:es-MX-JorgeNeural"
    if req.nuevo_famoso_nombre and req.nuevo_famoso_id:
        fid = req.nuevo_famoso_id.strip().split("/")[-1]
        lista = [v for v in cfg.get("voces_fish", []) if v["id"] != fid]
        lista.insert(0, {"id": fid, "nombre": req.nuevo_famoso_nombre.strip()})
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

            if req.voz.startswith("fish_default:"):
                audio_bytes = await asyncio.to_thread(generar_fish_sync, fish_key, texto_limpio)
                if audio_bytes:
                    return Response(content=audio_bytes, media_type="audio/mpeg")
        except Exception as e:
            print(f"⚠️ Error Fish Audio: {e}")
            traceback.print_exc()

    voice_code = req.voz.split(":", 1)[1] if req.voz.startswith("edge:") else "es-MX-JorgeNeural"
    communicate = edge_tts.Communicate(text=texto_limpio, voice=voice_code, rate=req.rate, pitch="+0Hz")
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
            "Doblaje Mexicano, Caricaturas (Rick & Morty) y Piñera cargados",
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
    return {"estado": "SISTEMAS EN LÍNEA", "version": "17.0.0", "nodos": len(manager.active_connections)}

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

docker compose restart backend
Start-Sleep -Seconds 3
$res = Invoke-RestMethod -Uri "http://localhost:8005/api/voces/precargar-latam" -Method Post
Write-Host "`nListo! Se cargaron $($res.total_cargadas) voces de doblaje mexicano, caricaturas (Rick & Morty) y Piñera!" -ForegroundColor Green