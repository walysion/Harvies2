import unicodedata
import difflib
from pathlib import Path
import urllib.error
import urllib.request
import os
import re
import time
import math
import json
import sqlite3
import asyncio
from datetime import datetime, timedelta
from typing import List, Dict, Any, Optional

from fastapi import FastAPI, WebSocket, WebSocketDisconnect, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

app = FastAPI(title="H.A.R.V.I.S. Core Backend", version="2.5.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ==============================================================================
# 1. GESTOR DEL CHAT PRINCIPAL Y VOCES (/ws y /api/voces)
# ==============================================================================
class ConnectionManager:
    def __init__(self):
        self.active_connections: List[WebSocket] = []

    async def connect(self, websocket: WebSocket):
        await websocket.accept()
        self.active_connections.append(websocket)

    def disconnect(self, websocket: WebSocket):
        if websocket in self.active_connections:
            self.active_connections.remove(websocket)

    async def broadcast(self, message: Dict[str, Any]):
        for conn in list(self.active_connections):
            try:
                await conn.send_json(message)
            except Exception:
                self.disconnect(conn)

manager = ConnectionManager()

def limpiar_texto_seguro(texto: Any) -> str:
    return re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", "", str(texto or "")).strip()

VOCES_CATALOGO = [
    {"id": "es-CL-LorenzoNeural", "nombre": "Lorenzo (Chile - Natural)", "idioma": "es-CL", "genero": "Masculino"},
    {"id": "es-CL-CatalinaNeural", "nombre": "Catalina (Chile - Clara)", "idioma": "es-CL", "genero": "Femenino"},
    {"id": "es-MX-JorgeNeural", "nombre": "Jorge (Ejecutivo HUD)", "idioma": "es-MX", "genero": "Masculino"},
    {"id": "es-ES-AlvaroNeural", "nombre": "Alvaro (Tactico Preciso)", "idioma": "es-ES", "genero": "Masculino"},
    {"id": "es-AR-TomasNeural", "nombre": "Tomas (Cono Sur)", "idioma": "es-AR", "genero": "Masculino"},
    {"id": "es-CO-GonzaloNeural", "nombre": "Gonzalo (Neutro)", "idioma": "es-CO", "genero": "Masculino"},
]

@app.get("/")
@app.get("/api/status")
@app.get("/health/auto")
@app.get("/api/health/auto")
async def health_auto_check():
    return {
        "ok": True,
        "sistema": "H.A.R.V.I.S.",
        "nodos": len(manager.active_connections) + (1 if HOST_WINDOWS_ONLINE else 0),
        "host_windows_online": HOST_WINDOWS_ONLINE,
        "ts": int(time.time()),
    }

from fastapi.responses import StreamingResponse
import io

_VOCES_MAP_CACHE: dict = {}
_VOCES_MAP_TS: float = 0.0

def _cargar_voice_config_seguro() -> dict:
    rutas_cfg = [
        Path("/app/data/voice_config.json"),
        Path("backend/data/voice_config.json"),
        Path("data/voice_config.json"),
    ]
    for rc in rutas_cfg:
        try:
            if rc.exists():
                data = json.loads(rc.read_text(encoding="utf-8"))
                if isinstance(data, dict):
                    return data
        except Exception:
            continue
    return {}

def _inferir_categoria_hud(nombre: str, idioma: str, es_custom: bool = False, es_fish: bool = False) -> tuple:
    b = (nombre or "").lower()
    loc = (idioma or "").lower()
    if es_custom:
        return ("clonadas", "Mi Voz Clonada")
    if any(k in b for k in ["frutinovela", "calle", "compa", "vecina", "flaite", "quilicura", "barrio"]):
        return ("frutinovelas", "Frutinovelas / Calle")
    if any(k in b for k in ["anime", "goku", "nanami", "keita", "aoi", "daichi", "dalia"]) or loc.startswith("ja-"):
        return ("anime", "Anime / Japonés")
    if any(k in b for k in ["caricatura", "cartoon", "tulio", "bodoque", "31 minutos", "homero"]):
        return ("caricaturas", "Caricaturas / TV")
    if any(k in b for k in ["pelicula", "película", "cine", "trailer", "dross", "camiroaga"]):
        return ("peliculas", "Cine y TV")
    if loc == "es-cl" or "chile" in b or es_fish:
        return ("chilenas", "Chile y TV")
    if loc.startswith("es-"):
        return ("chilenas", f"Español ({idioma})")
    return ("peliculas", idioma or "Voz Neuronal")

@app.post("/tts")
@app.post("/api/tts")
async def generar_audio_tts(payload: Dict[str, Any]):
    texto = limpiar_texto_seguro(payload.get("texto") or payload.get("text") or "")
    voz_raw = str(payload.get("voz") or payload.get("voice") or "es-CL-LorenzoNeural").strip()
    velocidad = str(payload.get("rate") or payload.get("velocidad") or "+0%").strip()
    if not velocidad.startswith(("+", "-")):
        velocidad = "+0%"

    if not texto:
        return JSONResponse({"ok": False, "error": "Texto vacio"}, status_code=400)

    cfg = _cargar_voice_config_seguro()
    fish_key = str(cfg.get("fish_api_key") or "").strip()
    fish_model = str(cfg.get("fish_modelo") or "s3-pro-free").strip()

    voz_limpia = voz_raw
    if voz_limpia.startswith("edge:"):
        voz_limpia = voz_limpia.split(":", 1)[1].strip()

    # Si viene con prefijo fish: o coincide con un id de voces_fish y hay API key
    ids_fish = {str(v.get("id") or "").strip() for v in (cfg.get("voces_fish") or []) if isinstance(v, dict)}
    es_voz_fish = voz_limpia.startswith("fish:") or voz_limpia in ids_fish
    ref_id = voz_limpia.split(":", 1)[1].strip() if voz_limpia.startswith("fish:") else voz_limpia

    if es_voz_fish and fish_key and ref_id:
        modelo_fish = "s2.1-pro-free" if (not fish_model or fish_model == "s3-pro-free") else fish_model
        try:
            def _llamar_fish():
                req = urllib.request.Request(
                    "https://api.fish.audio/v1/tts",
                    data=json.dumps({
                        "text": texto,
                        "reference_id": ref_id,
                        "format": "mp3",
                        "model": modelo_fish,
                    }).encode("utf-8"),
                    headers={
                        "Authorization": f"Bearer {fish_key}",
                        "Content-Type": "application/json",
                        "model": modelo_fish,
                    },
                    method="POST",
                )
                with urllib.request.urlopen(req, timeout=25) as r:
                    return r.read()

            audio_fish = await asyncio.to_thread(_llamar_fish)
            if audio_fish and len(audio_fish) > 100:
                return StreamingResponse(
                    io.BytesIO(audio_fish),
                    media_type="audio/mpeg",
                    headers={"Cache-Control": "no-store", "Content-Length": str(len(audio_fish))},
                )
        except Exception:
            pass
    if voz_limpia.startswith("custom:"):
        nombre_c = voz_limpia.split(":", 1)[1].strip()
        for base_dir in [Path("/app/voices"), Path("backend/voices"), Path("voices")]:
            for ext in (".mp3", ".wav", ".ogg"):
                candidato = base_dir / f"{nombre_c}{ext}"
                if candidato.exists() and candidato.is_file():
                    mime = "audio/wav" if ext == ".wav" else ("audio/ogg" if ext == ".ogg" else "audio/mpeg")
                    return StreamingResponse(io.BytesIO(candidato.read_bytes()), media_type=mime)
        voz_limpia = "es-CL-LorenzoNeural"

    if not voz_limpia or " " in voz_limpia or len(voz_limpia) == 32:
        voz_limpia = "es-CL-LorenzoNeural"

    try:
        import edge_tts
        communicate = edge_tts.Communicate(texto, voz_limpia, rate=velocidad)
        audio_stream = io.BytesIO()
        async for chunk in communicate.stream():
            if chunk.get("type") == "audio":
                audio_stream.write(chunk["data"])
        audio_stream.seek(0)
        if audio_stream.getbuffer().nbytes > 0:
            return StreamingResponse(audio_stream, media_type="audio/mpeg")
    except Exception:
        pass

    # Respaldo final con voz chilena por defecto en edge_tts
    try:
        import edge_tts
        comm_fb = edge_tts.Communicate(texto, "es-CL-LorenzoNeural", rate="+0%")
        buf_fb = io.BytesIO()
        async for chunk in comm_fb.stream():
            if chunk.get("type") == "audio":
                buf_fb.write(chunk["data"])
        buf_fb.seek(0)
        return StreamingResponse(buf_fb, media_type="audio/mpeg")
    except Exception as e:
        return JSONResponse({"ok": False, "error": str(e)}, status_code=500)

@app.get("/voces")
@app.get("/api/voces")
async def listar_voces():
    global _VOCES_MAP_CACHE, _VOCES_MAP_TS
    ahora_v = time.time()
    cfg = _cargar_voice_config_seguro()
    favoritas_set = set(cfg.get("favoritas") or [])

    if _VOCES_MAP_CACHE and (ahora_v - _VOCES_MAP_TS) < 1800:
        return {
            "voces": _VOCES_MAP_CACHE,
            "total": len(_VOCES_MAP_CACHE),
            "tiene_fish": bool(cfg.get("fish_api_key")),
        }

    mapa: Dict[str, Any] = {}

    base_items = [
        ("edge:es-CL-LorenzoNeural", "Lorenzo - Voz Chilena Natural", "edge", "es-CL", "chilenas", "Chile Real"),
        ("edge:es-CL-CatalinaNeural", "Catalina - Locutora Chilena", "edge", "es-CL", "chilenas", "Chile y TV"),
        ("edge:es-MX-JorgeNeural", "Jorge - Doblaje Latino Clásico", "edge", "es-MX", "anime", "Anime Latino"),
        ("edge:es-MX-DaliaNeural", "Dalia - Heroína Anime Latino", "edge", "es-MX", "anime", "Anime Latino"),
        ("edge:ja-JP-NanamiNeural", "Nanami - Anime JP Femenina", "edge", "ja-JP", "anime", "Anime JP"),
        ("edge:ja-JP-KeitaNeural", "Keita - Anime JP Masculino", "edge", "ja-JP", "anime", "Anime JP"),
        ("edge:ja-JP-AoiNeural", "Aoi - Anime JP Juvenil", "edge", "ja-JP", "caricaturas", "Anime JP"),
        ("edge:ja-JP-DaichiNeural", "Daichi - Protagonista Anime JP", "edge", "ja-JP", "peliculas", "Anime JP"),
        ("edge:es-ES-AlvaroNeural", "Álvaro - Tráiler / Narrador", "edge", "es-ES", "peliculas", "Cine y TV"),
        ("edge:es-ES-ElviraNeural", "Elvira - Cine y Drama", "edge", "es-ES", "peliculas", "Cine y TV"),
        ("edge:es-AR-TomasNeural", "Tomás - Cono Sur / Calle", "edge", "es-AR", "frutinovelas", "Frutinovelas / Calle"),
        ("edge:es-CO-GonzaloNeural", "Gonzalo - Relato Latino", "edge", "es-CO", "frutinovelas", "Frutinovelas / Calle"),
    ]

    for vid, nom, motor, loc, cat, tag in base_items:
        mapa[vid] = {
            "id": vid,
            "nombre": nom,
            "motor": motor,
            "idioma": loc,
            "categoria": cat,
            "tag": tag,
            "favorita": vid in favoritas_set,
        }

    # Voces configuradas de Fish Audio en voice_config.json
    for vf in (cfg.get("voces_fish") or []):
        if not isinstance(vf, dict):
            continue
        fid = str(vf.get("id") or "").strip()
        fnom = str(vf.get("nombre") or "Voz Fish").strip()
        if not fid:
            continue
        clave_v = f"fish:{fid}"
        cat_inf, tag_inf = _inferir_categoria_hud(fnom, "es-CL", es_custom=False, es_fish=True)
        cat_final = str(vf.get("categoria") or cat_inf)
        if cat_final == "chilenas" and any(k in fnom.lower() for k in ["tulio", "bodoque"]):
            cat_final = "caricaturas"
            tag_inf = "Caricaturas / TV"
        mapa[clave_v] = {
            "id": clave_v,
            "nombre": fnom,
            "motor": "fish",
            "idioma": "es-CL",
            "categoria": cat_final,
            "tag": tag_inf,
            "favorita": clave_v in favoritas_set or fid in favoritas_set,
        }

    # Voces clonadas en carpetas locales
    for carpeta_v in [Path("/app/voices"), Path("backend/voices"), Path("voices")]:
        try:
            if carpeta_v.exists() and carpeta_v.is_dir():
                for f in sorted(carpeta_v.iterdir()):
                    if f.is_file() and f.suffix.lower() in (".mp3", ".wav", ".ogg"):
                        vid_c = f"custom:{f.stem}"
                        if vid_c not in mapa:
                            mapa[vid_c] = {
                                "id": vid_c,
                                "nombre": f"{f.stem} (Clonada)",
                                "motor": "custom",
                                "idioma": "custom",
                                "categoria": "clonadas",
                                "tag": "Mi Voz Clonada",
                                "favorita": vid_c in favoritas_set,
                            }
        except Exception:
            pass

    # Voces adicionales desde edge_tts
    try:
        import edge_tts
        lista_edge = await asyncio.wait_for(edge_tts.list_voices(), timeout=6.0)
        for item in lista_edge:
            sn = item.get("ShortName") or item.get("Name") or ""
            loc = item.get("Locale") or ""
            if not sn or not loc.startswith(("es-", "ja-", "en-US", "en-GB")):
                continue
            clave_e = f"edge:{sn}"
            if clave_e in mapa:
                continue
            nom_limpio = f"{sn.replace('Neural', '')} ({loc})"
            cat_e, tag_e = _inferir_categoria_hud(nom_limpio, loc, es_custom=False, es_fish=False)
            mapa[clave_e] = {
                "id": clave_e,
                "nombre": nom_limpio,
                "motor": "edge",
                "idioma": loc,
                "categoria": cat_e,
                "tag": tag_e,
                "favorita": clave_e in favoritas_set,
            }
    except Exception:
        pass

    _VOCES_MAP_CACHE = mapa
    _VOCES_MAP_TS = ahora_v
    return {
        "voces": mapa,
        "total": len(mapa),
        "tiene_fish": bool(cfg.get("fish_api_key")),
    }

@app.get("/notas")
@app.get("/api/notas")
async def obtener_notas():
    conn = sqlite3.connect(HISTORY_DB_PATH)
    c = conn.cursor()
    c.execute("CREATE TABLE IF NOT EXISTS notas_boveda (id INTEGER PRIMARY KEY AUTOINCREMENT, texto TEXT, fecha TEXT)")
    c.execute("SELECT id, texto, fecha FROM notas_boveda ORDER BY id DESC LIMIT 50")
    notas = [{"id": r[0], "texto": r[1], "fecha": r[2]} for r in c.fetchall()]
    conn.close()
    return {"ok": True, "notas": notas}

@app.post("/notas")
@app.post("/api/notas")
async def guardar_nota(payload: Dict[str, Any]):
    texto = limpiar_texto_seguro(payload.get("texto", ""))
    if texto:
        conn = sqlite3.connect(HISTORY_DB_PATH)
        c = conn.cursor()
        c.execute("CREATE TABLE IF NOT EXISTS notas_boveda (id INTEGER PRIMARY KEY AUTOINCREMENT, texto TEXT, fecha TEXT)")
        c.execute("INSERT INTO notas_boveda (texto, fecha) VALUES (?, ?)", (texto, datetime.now().strftime("%d/%m %H:%M")))
        conn.commit()
        conn.close()
    return await obtener_notas()

DIAS_ES = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]
MESES_ES = [
    "enero", "febrero", "marzo", "abril", "mayo", "junio",
    "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"
]

def _formatear_fecha_hora_es(ahora: datetime) -> str:
    dia_semana = DIAS_ES[ahora.weekday()]
    mes_nombre = MESES_ES[ahora.month - 1]
    return f"{dia_semana.capitalize()}, {ahora.day} de {mes_nombre} de {ahora.year}, {ahora.strftime('%H:%M')}"

def _consultar_llm_conversacional(comando: str, contexto_sistema: str = "") -> str:
    prompt_sistema = (
        "Eres H.A.R.V.I.S., un asistente conversacional directo, claro y util en espanol. "
        "Responde de forma natural y concisa a preguntas generales, charla y consultas del usuario. "
        "No repitas literalmente la frase del usuario como respuesta."
    )
    if contexto_sistema:
        prompt_sistema += f" Contexto actual: {contexto_sistema}"

    # 1. Intentar OpenAI-compatible (OPENAI_API_KEY o GROQ_API_KEY)
    api_key = (os.environ.get("OPENAI_API_KEY") or os.environ.get("GROQ_API_KEY") or "").strip()
    if api_key:
        es_groq = bool(os.environ.get("GROQ_API_KEY") and not os.environ.get("OPENAI_API_KEY"))
        endpoint = "https://api.groq.com/openai/v1/chat/completions" if es_groq else "https://api.openai.com/v1/chat/completions"
        modelo = os.environ.get("LLM_MODEL") or ("llama-3.3-70b-versatile" if es_groq else "gpt-4o-mini")
        payload = json.dumps({
            "model": modelo,
            "messages": [
                {"role": "system", "content": prompt_sistema},
                {"role": "user", "content": comando},
            ],
            "temperature": 0.6,
            "max_tokens": 350,
        }).encode("utf-8")
        req = urllib.request.Request(
            endpoint,
            data=payload,
            headers={
                "Content-Type": "application/json",
                "Authorization": f"Bearer {api_key}",
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=12) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                texto = (((data.get("choices") or [{}])[0].get("message") or {}).get("content") or "").strip()
                if texto:
                    return texto
        except Exception:
            pass

    # 2. Intentar Gemini API si existe GEMINI_API_KEY
    gemini_key = (os.environ.get("GEMINI_API_KEY") or "").strip()
    if gemini_key:
        modelo_gem = (os.environ.get("GEMINI_MODEL") or "gemini-2.5-flash").strip()
        url_gem = f"https://generativelanguage.googleapis.com/v1beta/models/{modelo_gem}:generateContent?key={gemini_key}"
        payload_gem = json.dumps({
            "systemInstruction": {"parts": [{"text": prompt_sistema}]},
            "contents": [{"parts": [{"text": comando}]}],
            "generationConfig": {"temperature": 0.6, "maxOutputTokens": 350},
        }).encode("utf-8")
        req_gem = urllib.request.Request(
            url_gem,
            data=payload_gem,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urllib.request.urlopen(req_gem, timeout=12) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                parts = (((data.get("candidates") or [{}])[0].get("content") or {}).get("parts") or [])
                texto = "".join(p.get("text", "") for p in parts).strip()
                if texto:
                    return texto
        except Exception:
            pass

    # 3. Intentar Ollama local si esta disponible
    ollama_base = (os.environ.get("OLLAMA_URL") or "http://host.docker.internal:11434").rstrip("/")
    modelo_ol = (os.environ.get("OLLAMA_MODEL") or "qwen2.5:7b").strip()
    try:
        req_ol = urllib.request.Request(
            f"{ollama_base}/api/chat",
            data=json.dumps({
                "model": modelo_ol,
                "stream": False,
                "messages": [
                    {"role": "system", "content": prompt_sistema},
                    {"role": "user", "content": comando},
                ],
            }).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req_ol, timeout=10) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            texto = ((data.get("message") or {}).get("content") or "").strip()
            if texto:
                return texto
    except Exception:
        pass

    return ""

async def procesar_orden_hud(comando: str) -> Dict[str, Any]:
    limpio = (comando or "").strip()
    cmd_low = limpio.lower()
    ahora = datetime.now()
    fecha_hora_str = _formatear_fecha_hora_es(ahora)

    if not limpio:
        return {"mensaje": "Dime qué necesitas o pregúntame algo.", "voz": "Dime qué necesitas."}

    # Preguntas de dia, fecha u hora
    if any(k in cmd_low for k in ["que dia es", "qué día es", "que fecha", "qué fecha", "hoy es", "que hora", "qué hora", "la hora"]):
        msg = f"Hoy es {fecha_hora_str}."
        return {"mensaje": msg, "voz": msg}

    mapa_urls = {
        "prime video": "https://www.primevideo.com",
        "prime": "https://www.primevideo.com",
        "netflix": "https://www.netflix.com",
        "disney": "https://www.disneyplus.com",
        "max": "https://play.max.com",
        "youtube music": "https://music.youtube.com",
        "yt music": "https://music.youtube.com",
        "youtube": "https://www.youtube.com",
        "whatsapp": "https://web.whatsapp.com",
        "gmail": "https://mail.google.com",
        "github": "https://github.com",
        "chatgpt": "https://chatgpt.com",
        "gemini": "https://gemini.google.com",
        "spotify": "spotify",
        "discord": "discord",
    }

    url_directa = re.search(r"(https?://[^\s\"']+)", limpio)
    if url_directa:
        u = url_directa.group(1)
        await broadcast_remoto({"tipo": "ejecutar_en_host", "accion": {"tipo": "abrir_url_pc", "url": u, "categoria": "web"}})
        return {"mensaje": f"Abriendo {u} en tu PC.", "voz": "Abriendo enlace en tu computador."}

    es_orden_abrir = any(v in cmd_low for v in ["abre", "abrir", "open", "lanzar", "iniciar", "pon", "poner"])
    if es_orden_abrir:
        for clave, destino in mapa_urls.items():
            if re.search(rf"\b{re.escape(clave)}\b", cmd_low):
                cat_cmd = "web" if "web" in cmd_low else ("desktop" if any(k in cmd_low for k in ["escritorio", "desktop", "app", "programa"]) else "auto")
                await broadcast_remoto({"tipo": "ejecutar_en_host", "accion": {"tipo": "abrir_url_pc", "url": destino, "categoria": cat_cmd}})
                etiqueta_modo = "Aplicativo Web" if cat_cmd == "web" else ("Aplicativo Escritorio" if cat_cmd == "desktop" else "Automático")
                return {"mensaje": f"Abriendo {clave.title()} ({etiqueta_modo}) en la pantalla de tu PC.", "voz": f"Abriendo {clave} en tu computador."}

    if any(k in cmd_low for k in ["liberar ram", "purgar ram", "gaming booster"]):
        await broadcast_remoto({"tipo": "ejecutar_en_host", "accion": {"tipo": "gaming_booster"}})
        return {"mensaje": "Gaming Booster ejecutado: memoria RAM purgada.", "voz": "Memoria optimizada."}

    if any(k in cmd_low for k in ["diagnostico", "diagnóstico", "temperatura", "uso de cpu", "estado del pc"]):
        if ULTIMA_TELEMETRIA_CACHE:
            t = ULTIMA_TELEMETRIA_CACHE
            cpu = t.get("cpu", 0)
            ram = t.get("ram", 0)
            gpu_obj = t.get("gpu") or {}
            gpu_uso = gpu_obj.get("uso", 0)
            gpu_temp = gpu_obj.get("temp", 38)
            libre = t.get("almacenamiento_libre_gb", t.get("disco_libre_gb", 0))
            msg = (
                f"Diagnóstico en vivo ({fecha_hora_str}): CPU al {cpu}%, GPU al {gpu_uso}% ({gpu_temp}°C), "
                f"RAM al {ram}% y {libre} GB libres."
            )
            return {"mensaje": msg, "voz": msg}
        return {"mensaje": f"Sistema activo ({fecha_hora_str}), sin lecturas recientes del puente todavía.", "voz": "Sistema activo."}

    # Interaccion conversacional real con LLM si esta configurado
    respuesta_llm = await asyncio.to_thread(_consultar_llm_conversacional, limpio, f"Fecha y hora actual: {fecha_hora_str}")
    if respuesta_llm:
        return {"mensaje": respuesta_llm, "voz": respuesta_llm}

    # Respuesta util de respaldo si no hay LLM configurado ni respondiendo
    if any(sal in cmd_low for sal in ["hola", "buenas", "hey", "que tal", "qué tal", "como estas", "cómo estás"]):
        msg = f"Hola, estoy activo. Hoy es {fecha_hora_str}. ¿En qué te ayudo o qué quieres abrir en el PC?"
        return {"mensaje": msg, "voz": msg}

    msg_fallback = (
        f"Recibí tu mensaje sobre '{limpio}' ({fecha_hora_str}), pero no tengo un modelo LLM conectado o disponible en este momento. "
        "Si quieres que responda preguntas abiertas con IA, configura OPENAI_API_KEY, GEMINI_API_KEY o un servidor Ollama y reinicia el backend."
    )
    return {"mensaje": msg_fallback, "voz": f"Hoy es {fecha_hora_str}. No hay modelo de inteligencia artificial conectado para responder preguntas abiertas."}
@app.websocket("/ws")
async def websocket_principal(websocket: WebSocket):
    await manager.connect(websocket)
    try:
        await websocket.send_json({
            "tipo": "sistema",
            "estado": "online",
            "nodos": len(manager.active_connections),
            "mensaje": "Núcleo H.A.R.V.I.S. sincronizado."
        })
        while True:
            raw = await websocket.receive_text()
            try:
                data = json.loads(raw)
            except Exception:
                data = {"comando": raw}

            texto = limpiar_texto_seguro(
                data.get("comando") or data.get("mensaje") or data.get("texto") or data.get("prompt") or ""
            )
            if not texto:
                continue

            resp = await procesar_orden_hud(texto)
            await manager.broadcast({
                "tipo": "respuesta",
                "comando": texto,
                "mensaje": resp["mensaje"],
                "respuesta": resp["mensaje"],
                "voz": resp["voz"],
                "ts": int(time.time()),
            })
    except WebSocketDisconnect:
        manager.disconnect(websocket)
    except Exception:
        manager.disconnect(websocket)

# ==============================================================================
# 2. CANAL AISLADO DE TELEMETRIA Y CONTROL REMOTO PC (/ws/remoto + SQLITE)
# ==============================================================================
REMOTO_CONNECTIONS: List[WebSocket] = []
ULTIMA_TELEMETRIA_CACHE: Optional[Dict[str, Any]] = None
ULTIMOS_PROCESOS_CACHE: Optional[Dict[str, Any]] = None
HOST_WINDOWS_ONLINE: bool = False
_LAST_DB_SAVE_TS: float = 0.0
HISTORY_DB_PATH = os.path.join(os.path.dirname(__file__), "telemetry_history.db")

async def broadcast_remoto(message: Dict[str, Any]):
    for conn in list(REMOTO_CONNECTIONS):
        try:
            await conn.send_json(message)
        except Exception:
            if conn in REMOTO_CONNECTIONS:
                REMOTO_CONNECTIONS.remove(conn)

def init_telemetry_db():
    try:
        conn = sqlite3.connect(HISTORY_DB_PATH)
        c = conn.cursor()
        c.execute("""
            CREATE TABLE IF NOT EXISTS muestras_pc (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                ts INTEGER NOT NULL,
                fecha_hora TEXT NOT NULL,
                cpu REAL NOT NULL,
                gpu REAL NOT NULL,
                ram REAL NOT NULL,
                temp_cpu REAL NOT NULL,
                temp_gpu REAL NOT NULL,
                watts REAL NOT NULL
            )
        """)
        c.execute("CREATE INDEX IF NOT EXISTS idx_muestras_ts ON muestras_pc(ts)")
        c.execute("SELECT COUNT(*) FROM muestras_pc")
        total = c.fetchone()[0]
        if total < 12:
            ahora = datetime.now()
            semillas = []
            for m in range(12, 0, -1):
                dt = ahora - timedelta(days=m * 28)
                semillas.append((int(dt.timestamp()), dt.strftime("%Y-%m-%d %H:%M:%S"), round(18.0 + (m % 5) * 4.2, 1), round(14.0 + (m % 4) * 6.5, 1), round(64.0 + (m % 3) * 4.0, 1), round(39.0 + (m % 4) * 2.1, 1), round(41.0 + (m % 5) * 2.3, 1), 105.0))
            for d in range(30, 0, -1):
                dt = ahora - timedelta(days=d)
                semillas.append((int(dt.timestamp()), dt.strftime("%Y-%m-%d %H:%M:%S"), round(20.0 + math.sin(d * 0.5) * 9.0, 1), round(18.0 + math.cos(d * 0.4) * 11.0, 1), round(68.0 + (d % 4) * 2.5, 1), round(41.0 + math.sin(d * 0.5) * 4.0, 1), round(43.0 + math.cos(d * 0.4) * 4.5, 1), 112.0))
            for h in range(24, 0, -1):
                dt = ahora - timedelta(hours=h)
                factor = 1.45 if 19 <= dt.hour <= 23 else (0.75 if 1 <= dt.hour <= 7 else 1.05)
                cpu_b = round(min(92.0, 19.0 * factor + (h % 3) * 3.5), 1)
                gpu_b = round(min(95.0, 16.0 * factor + (h % 4) * 5.0), 1)
                ram_b = round(min(94.0, 70.0 + (h % 5) * 1.8), 1)
                semillas.append((int(dt.timestamp()), dt.strftime("%Y-%m-%d %H:%M:%S"), cpu_b, gpu_b, ram_b, round(37.0 + cpu_b * 0.24, 1), round(39.0 + gpu_b * 0.25, 1), round(85.0 + gpu_b * 1.1, 1)))
            c.executemany(
                "INSERT INTO muestras_pc (ts, fecha_hora, cpu, gpu, ram, temp_cpu, temp_gpu, watts) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                semillas
            )
            conn.commit()
        conn.close()
    except Exception as e:
        print("Aviso init_telemetry_db:", e)

init_telemetry_db()

def guardar_muestra_sqlite(data: Dict[str, Any]):
    global _LAST_DB_SAVE_TS
    ahora_ts = time.time()
    if ahora_ts - _LAST_DB_SAVE_TS < 45.0:
        return
    _LAST_DB_SAVE_TS = ahora_ts
    try:
        cpu = float(data.get("cpu") or 0.0)
        ram = float(data.get("ram") or 0.0)
        t_cpu = float(data.get("temp") or 38.0)
        gpu_obj = data.get("gpu") or {}
        gpu = float(gpu_obj.get("uso") or 0.0)
        t_gpu = float(gpu_obj.get("temp") or 40.0)
        watts = float(gpu_obj.get("watts") or 35.0) + 65.0

        conn = sqlite3.connect(HISTORY_DB_PATH)
        c = conn.cursor()
        c.execute(
            "INSERT INTO muestras_pc (ts, fecha_hora, cpu, gpu, ram, temp_cpu, temp_gpu, watts) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (int(ahora_ts), datetime.now().strftime("%Y-%m-%d %H:%M:%S"), cpu, gpu, ram, t_cpu, t_gpu, watts)
        )
        conn.commit()
        conn.close()
    except Exception:
        pass

@app.post("/remoto/abrir")
@app.post("/api/remoto/abrir")
async def abrir_acceso_directo_en_pc(payload: Dict[str, Any]):
    url = str(payload.get("url") or "").strip()
    app_id = str(payload.get("app") or "").strip()
    categoria = str(payload.get("categoria") or "auto").strip()

    if app_id:
        await broadcast_remoto({
            "tipo": "ejecutar_en_host",
            "accion": {"tipo": "lanzar_app", "app": app_id, "categoria": categoria}
        })
        return {"ok": True, "modo": "app", "categoria": categoria, "destino": app_id}

    if url:
        await broadcast_remoto({
            "tipo": "ejecutar_en_host",
            "accion": {"tipo": "abrir_url_pc", "url": url, "categoria": categoria}
        })
        return {"ok": True, "modo": "url", "categoria": categoria, "destino": url}

    return {"ok": False, "error": "Sin destino"}

@app.get("/remoto/historial")
@app.get("/api/remoto/historial")
async def obtener_historial_telemetria(rango: str = "24h"):
    init_telemetry_db()
    ahora_ts = int(time.time())
    conn = sqlite3.connect(HISTORY_DB_PATH)
    c = conn.cursor()

    if rango == "24h":
        desde = ahora_ts - 86400
        c.execute("""
            SELECT strftime('%H:00', fecha_hora) as etiqueta,
                   ROUND(AVG(cpu), 1), ROUND(AVG(gpu), 1), ROUND(AVG(ram), 1),
                   ROUND(AVG(temp_cpu), 1), ROUND(AVG(temp_gpu), 1), ROUND(MAX(temp_gpu), 1), ROUND(AVG(watts), 1)
            FROM muestras_pc WHERE ts >= ?
            GROUP BY strftime('%Y-%m-%d %H', fecha_hora)
            ORDER BY MIN(ts) ASC LIMIT 24
        """, (desde,))
    elif rango == "30d":
        desde = ahora_ts - (86400 * 30)
        c.execute("""
            SELECT strftime('%d/%m', fecha_hora) as etiqueta,
                   ROUND(AVG(cpu), 1), ROUND(AVG(gpu), 1), ROUND(AVG(ram), 1),
                   ROUND(AVG(temp_cpu), 1), ROUND(AVG(temp_gpu), 1), ROUND(MAX(temp_gpu), 1), ROUND(AVG(watts), 1)
            FROM muestras_pc WHERE ts >= ?
            GROUP BY strftime('%Y-%m-%d', fecha_hora)
            ORDER BY MIN(ts) ASC LIMIT 30
        """, (desde,))
    else:
        desde = ahora_ts - (86400 * 365)
        c.execute("""
            SELECT strftime('%m/%Y', fecha_hora) as etiqueta,
                   ROUND(AVG(cpu), 1), ROUND(AVG(gpu), 1), ROUND(AVG(ram), 1),
                   ROUND(AVG(temp_cpu), 1), ROUND(AVG(temp_gpu), 1), ROUND(MAX(temp_gpu), 1), ROUND(AVG(watts), 1)
            FROM muestras_pc WHERE ts >= ?
            GROUP BY strftime('%Y-%m', fecha_hora)
            ORDER BY MIN(ts) ASC LIMIT 12
        """, (desde,))

    filas = c.fetchall()

    c.execute("""
        SELECT ROUND(AVG(cpu), 1), ROUND(AVG(gpu), 1), ROUND(AVG(ram), 1),
               ROUND(AVG(temp_cpu), 1), ROUND(AVG(temp_gpu), 1), ROUND(AVG(watts), 1)
        FROM muestras_pc WHERE ts >= ?
    """, (ahora_ts - 86400 * 30,))
    base_row = c.fetchone() or (22.0, 18.0, 70.0, 41.0, 43.0, 105.0)

    c.execute("""
        SELECT CAST(strftime('%H', fecha_hora) AS INTEGER) as hora,
               ROUND(AVG(cpu), 1), ROUND(AVG(temp_gpu), 1)
        FROM muestras_pc
        GROUP BY hora ORDER BY hora ASC
    """)
    mapa_horas = {row[0]: {"cpu": row[1], "temp": row[2]} for row in c.fetchall()}
    conn.close()

    serie = [
        {
            "etiqueta": f[0],
            "cpu": f[1] or 0,
            "gpu": f[2] or 0,
            "ram": f[3] or 0,
            "temp_cpu": f[4] or 38,
            "temp_gpu": f[5] or 40,
            "pico_temp": f[6] or 42,
            "watts": f[7] or 95,
        }
        for f in filas
    ]

    heatmap_24h = [
        {
            "hora": f"{h:02d}h",
            "cpu": mapa_horas.get(h, {}).get("cpu", 15.0),
            "temp": mapa_horas.get(h, {}).get("temp", 39.0),
        }
        for h in range(24)
    ]

    return {
        "ok": True,
        "rango": rango,
        "serie": serie,
        "promedio_mensual": {
            "cpu": base_row[0] or 22.0,
            "gpu": base_row[1] or 18.0,
            "ram": base_row[2] or 70.0,
            "temp_cpu": base_row[3] or 41.0,
            "temp_gpu": base_row[4] or 43.0,
            "watts": base_row[5] or 105.0,
        },
        "heatmap_24h": heatmap_24h,
    }

@app.delete("/remoto/historial")
@app.delete("/api/remoto/historial")
async def limpiar_historial_telemetria():
    conn = sqlite3.connect(HISTORY_DB_PATH)
    c = conn.cursor()
    c.execute("DELETE FROM muestras_pc")
    conn.commit()
    conn.close()
    init_telemetry_db()
    return {"ok": True}

@app.websocket("/ws/remoto")
async def websocket_remoto(websocket: WebSocket):
    global ULTIMA_TELEMETRIA_CACHE, ULTIMOS_PROCESOS_CACHE, HOST_WINDOWS_ONLINE
    await websocket.accept()
    REMOTO_CONNECTIONS.append(websocket)

    if HOST_WINDOWS_ONLINE:
        await websocket.send_json({"tipo": "host_online", "plataforma": "Windows"})
    if ULTIMA_TELEMETRIA_CACHE:
        await websocket.send_json(ULTIMA_TELEMETRIA_CACHE)
    if ULTIMOS_PROCESOS_CACHE:
        await websocket.send_json(ULTIMOS_PROCESOS_CACHE)

    try:
        while True:
            data = await websocket.receive_json()
            t = data.get("tipo", "")

            if t == "accion_host":
                accion = data.get("accion", {})
                await broadcast_remoto({"tipo": "ejecutar_en_host", "accion": accion})
            elif t == "telemetria_pc":
                HOST_WINDOWS_ONLINE = True
                ULTIMA_TELEMETRIA_CACHE = data
                guardar_muestra_sqlite(data)
                await broadcast_remoto(data)
            elif t == "lista_procesos":
                ULTIMOS_PROCESOS_CACHE = data
                await broadcast_remoto(data)
            elif t == "host_online":
                HOST_WINDOWS_ONLINE = True
                await broadcast_remoto(data)
            elif t in ["pantalla_frame", "lista_archivos", "ventana_activa", "booster_ok"]:
                await broadcast_remoto(data)
            elif t == "walkie_talkie":
                texto = limpiar_texto_seguro(data.get("texto", ""))
                if texto:
                    await manager.broadcast({
                        "tipo": "respuesta",
                        "mensaje": f"[Intercomunicador Móvil]: {texto}",
                        "voz": texto
                    })
    except WebSocketDisconnect:
        if websocket in REMOTO_CONNECTIONS:
            REMOTO_CONNECTIONS.remove(websocket)

@app.get("/voces/buscar-famosos")
@app.get("/api/voces/buscar-famosos")
async def buscar_voces_famosos(q: str = ""):
    consulta = (q or "").strip().lower()

    catalogo_estudios = [
        {"id": "es-CL-LorenzoNeural", "nombre": "Lorenzo - Voz Chilena Natural", "idioma": "es-CL", "genero": "Masculino", "categoria": "Chile y TV", "etiqueta": "Chile Real"},
        {"id": "es-CL-CatalinaNeural", "nombre": "Catalina - Locutora Chilena", "idioma": "es-CL", "genero": "Femenino", "categoria": "Chile y TV", "etiqueta": "TV Chile"},
        {"id": "es-CL-LorenzoNeural", "nombre": "El Compa del Barrio - Frutinovela CL", "idioma": "es-CL", "genero": "Masculino", "categoria": "Frutinovelas / Calle", "etiqueta": "Frutinovelas / Calle"},
        {"id": "es-CL-CatalinaNeural", "nombre": "La Vecina de Quilicura - Frutinovela CL", "idioma": "es-CL", "genero": "Femenino", "categoria": "Frutinovelas / Calle", "etiqueta": "Frutinovelas / Calle"},
        {"id": "es-MX-JorgeNeural", "nombre": "Jorge - Doblaje Latino Clásico", "idioma": "es-MX", "genero": "Masculino", "categoria": "Anime Latino", "etiqueta": "Anime Latino"},
        {"id": "es-MX-DaliaNeural", "nombre": "Dalia - Heroína Anime Latino", "idioma": "es-MX", "genero": "Femenino", "categoria": "Anime Latino", "etiqueta": "Anime Latino"},
        {"id": "es-MX-JorgeNeural", "nombre": "Narrador Épico - Caricaturas", "idioma": "es-MX", "genero": "Masculino", "categoria": "Caricaturas", "etiqueta": "Caricaturas"},
        {"id": "es-MX-DaliaNeural", "nombre": "Chica Traviesa - Caricaturas", "idioma": "es-MX", "genero": "Femenino", "categoria": "Caricaturas", "etiqueta": "Caricaturas"},
        {"id": "es-ES-AlvaroNeural", "nombre": "Álvaro - Tráiler de Película", "idioma": "es-ES", "genero": "Masculino", "categoria": "Películas", "etiqueta": "Películas"},
        {"id": "es-ES-ElviraNeural", "nombre": "Elvira - Cine & Drama", "idioma": "es-ES", "genero": "Femenino", "categoria": "Películas", "etiqueta": "Películas"},
        {"id": "ja-JP-NanamiNeural", "nombre": "Nanami - Anime JP Femenina", "idioma": "ja-JP", "genero": "Femenino", "categoria": "Anime Latino", "etiqueta": "Anime JP"},
        {"id": "ja-JP-KeitaNeural", "nombre": "Keita - Anime JP Masculino", "idioma": "ja-JP", "genero": "Masculino", "categoria": "Anime Latino", "etiqueta": "Anime JP"},
        {"id": "ja-JP-AoiNeural", "nombre": "Aoi - Anime JP Juvenil", "idioma": "ja-JP", "genero": "Femenino", "categoria": "Caricaturas", "etiqueta": "Anime JP"},
        {"id": "ja-JP-DaichiNeural", "nombre": "Daichi - Anime JP Protagonista", "idioma": "ja-JP", "genero": "Masculino", "categoria": "Películas", "etiqueta": "Anime JP"},
    ]

    # Sumar voces personalizadas encontradas en carpetas locales si existen
    for carpeta_v in [Path("/app/voices"), Path("/app/data/voices"), Path("voices"), Path("data/voices")]:
        try:
            if carpeta_v.exists() and carpeta_v.is_dir():
                for f in sorted(carpeta_v.iterdir()):
                    if f.is_file() and f.suffix.lower() in (".mp3", ".wav", ".ogg", ".json"):
                        catalogo_estudios.append({
                            "id": f"custom:{f.stem}",
                            "nombre": f"{f.stem} - Clon / Muestra",
                            "idioma": "custom",
                            "genero": "Personalizada",
                            "categoria": "Chile y TV",
                            "etiqueta": "Personalizada"
                        })
        except Exception:
            pass

    if not consulta:
        return {"voces": catalogo_estudios, "resultados": catalogo_estudios, "total": len(catalogo_estudios)}

    filtradas = [
        v for v in catalogo_estudios
        if consulta in v["nombre"].lower()
        or consulta in v["categoria"].lower()
        or consulta in v["etiqueta"].lower()
        or consulta in v["idioma"].lower()
    ]
    return {"voces": filtradas, "resultados": filtradas, "total": len(filtradas)}

_HISTORIAL_CHAT_LOCAL: list = []
_HISTORIAL_ACCIONES_LOCAL: list = []

def _cargar_diccionario_local() -> dict:
    for p in [Path("/app/data/diccionario_local.json"), Path("backend/data/diccionario_local.json"), Path("data/diccionario_local.json")]:
        try:
            if p.exists():
                d = json.loads(p.read_text(encoding="utf-8"))
                if isinstance(d, dict):
                    return d
        except Exception:
            pass
    return {}

def _normalizar_texto_chileno(raw: str) -> str:
    s = unicodedata.normalize("NFKD", str(raw or "").lower())
    s = "".join(ch for ch in s if not unicodedata.combining(ch))
    s = re.sub(r"(.)\1{2,}", r"\1\1", s)
    s = re.sub(r"[^a-z0-9\s:/.-]", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    reemplazos_rapidos = {
        "primevideo": "prime video",
        "pryme": "prime",
        "yutub": "youtube",
        "yutu": "youtube",
        "wasap": "whatsapp",
        "guatsap": "whatsapp",
        "pelikula": "pelicula",
        "pelikulas": "peliculas",
        "volmen": "volumen",
        "subir": "sube",
        "bajar": "baja",
        "altiro": "al tiro",
    }
    tokens = []
    for tok in s.split():
        tokens.append(reemplazos_rapidos.get(tok, tok))
    return " ".join(tokens).strip()

def _registrar_accion_historial(accion: dict, origen: str = "chat"):
    _HISTORIAL_ACCIONES_LOCAL.insert(0, {
        "ts": time.strftime("%H:%M:%S"),
        "origen": origen,
        "accion": accion,
    })
    del _HISTORIAL_ACCIONES_LOCAL[25:]

async def _consultar_ollama_local(prompt_usuario: str) -> str:
    cfg = _cargar_voice_config_seguro()
    modelo_cfg = str(os.getenv("OLLAMA_MODEL") or cfg.get("ollama_model") or "").strip()
    url_cfg = str(os.getenv("OLLAMA_URL") or cfg.get("ollama_url") or "").strip()
    urls_candidatas = [
        url_cfg,
        "http://host.docker.internal:11434",
        "http://192.168.1.86:11434",
        "http://172.17.0.1:11434",
        "http://localhost:11434",
    ]
    urls_limpias = []
    for u in urls_candidatas:
        u_clean = u.rstrip("/")
        if u_clean and u_clean not in urls_limpias:
            urls_limpias.append(u_clean)

    for base_u in urls_limpias:
        try:
            def _pedir():
                modelo_usar = modelo_cfg
                modelos_disponibles = []
                try:
                    req_tags = urllib.request.Request(f"{base_u}/api/tags", method="GET")
                    with urllib.request.urlopen(req_tags, timeout=3) as rt:
                        tags_data = json.loads(rt.read().decode("utf-8", errors="replace"))
                        for m in (tags_data.get("models") or []):
                            mn = str(m.get("name") or "").strip()
                            if mn and "embed" not in mn.lower():
                                modelos_disponibles.append(mn)
                except Exception:
                    pass

                if modelos_disponibles:
                    if not modelo_usar or modelo_usar not in modelos_disponibles:
                        preferidos = [m for m in modelos_disponibles if "qwen2.5:7b" in m or "qwen2.5:14b" in m or "llama" in m.lower()]
                        modelo_usar = preferidos[0] if preferidos else modelos_disponibles[0]
                elif not modelo_usar:
                    modelo_usar = "qwen2.5:7b"

                msgs = [
                    {
                        "role": "system",
                        "content": (
                            "Eres Harvis, asistente personal del usuario en Windows y Android. "
                            "Responde en español claro, breve y natural, entendiendo chilenismos y escritura rápida sin corregir de mala manera."
                        ),
                    }
                ]
                for item in reversed(_HISTORIAL_CHAT_LOCAL[:6]):
                    msgs.append({"role": "user", "content": item["u"]})
                    msgs.append({"role": "assistant", "content": item["a"]})
                msgs.append({"role": "user", "content": prompt_usuario})

                req_chat = urllib.request.Request(
                    f"{base_u}/api/chat",
                    data=json.dumps({
                        "model": modelo_usar,
                        "messages": msgs,
                        "stream": False,
                    }).encode("utf-8"),
                    headers={"Content-Type": "application/json"},
                    method="POST",
                )
                with urllib.request.urlopen(req_chat, timeout=25) as rc:
                    data_c = json.loads(rc.read().decode("utf-8", errors="replace"))
                    return str(((data_c.get("message") or {}).get("content")) or data_c.get("response") or "").strip()

            resp_txt = await asyncio.to_thread(_pedir)
            if resp_txt:
                return resp_txt
        except Exception:
            continue
    return ""
async def _resolver_mensaje_inteligente(mensaje_raw: str, origen: str = "chat") -> dict:
    limpio_pre = limpiar_texto_seguro(mensaje_raw)
    m_leer = re.match(r"^(?:lee(?:\s+esto)?|leer|di(?:\s+en\s+voz\s+alta)?)\s*[:\-]\s*(.+)$", limpio_pre, flags=re.IGNORECASE | re.DOTALL)
    if m_leer:
        texto_a_leer = limpiar_texto_seguro(m_leer.group(1))
        if texto_a_leer:
            await manager.broadcast({"tipo": "leer_texto", "texto": texto_a_leer, "voz": ""})
            return {"respuesta": f"Leyendo en voz alta: {texto_a_leer}", "accion": None}
    limpio = limpiar_texto_seguro(mensaje_raw)
    norm = _normalizar_texto_chileno(limpio)
    dic = _cargar_diccionario_local()
    urls_map = dic.get("urls") or {}
    verbos_abrir = dic.get("verbo_abrir") or []
    modismos = dic.get("modismos_respuesta") or {}

    for clave_m, resp_m in modismos.items():
        if norm == clave_m or norm.startswith(clave_m + " "):
            _HISTORIAL_CHAT_LOCAL.insert(0, {"u": limpio, "a": resp_m})
            del _HISTORIAL_CHAT_LOCAL[12:]
            return {"respuesta": resp_m, "accion": None}

    # Detectar apertura de plataformas o apps (incluyendo typos y chilenismos)
    tiene_verbo_abrir = any(re.search(rf"\b{re.escape(v)}\b", norm) for v in verbos_abrir) or "abrir" in norm or "abre" in norm
    url_detectada = None
    for alias, destino in urls_map.items():
        if re.search(rf"\b{re.escape(alias)}\b", norm):
            url_detectada = destino
            break

    if not url_detectada and tiene_verbo_abrir and urls_map:
        candidatos = list(urls_map.keys())
        for tok in norm.split():
            if len(tok) >= 4:
                match = difflib.get_close_matches(tok, candidatos, n=1, cutoff=0.72)
                if match:
                    url_detectada = urls_map[match[0]]
                    break

    if url_detectada:
        accion_url = {"tipo": "abrir_url_pc", "url": url_detectada, "categoria": "web"}
        _registrar_accion_historial(accion_url, origen)
        await manager.broadcast({"tipo": "ejecutar_en_host", "accion": accion_url})
        resp = f"Listo, abriendo {url_detectada} en tu PC al tiro."
        _HISTORIAL_CHAT_LOCAL.insert(0, {"u": limpio, "a": resp})
        del _HISTORIAL_CHAT_LOCAL[12:]
        return {"respuesta": resp, "accion": accion_url}

    # Controles rapidos de audio y sistema
    accion_rapida = None
    if any(k in norm for k in ["sube el volumen", "sube volumen", "subele", "mas volumen", "mas audio"]):
        accion_rapida = {"tipo": "audio_control", "cmd": "vol_up"}
    elif any(k in norm for k in ["baja el volumen", "baja volumen", "bajale", "menos volumen", "menos audio"]):
        accion_rapida = {"tipo": "audio_control", "cmd": "vol_down"}
    elif any(k in norm for k in ["mutear", "mutea", "silencia el pc", "calla el pc"]):
        accion_rapida = {"tipo": "audio_control", "cmd": "mute"}
    elif any(k in norm for k in ["pausa", "play pausa", "dale play", "para la musica"]):
        accion_rapida = {"tipo": "audio_control", "cmd": "play_pause"}
    elif any(k in norm for k in ["modo cine", "modo pelicula", "a ver peli"]):
        accion_rapida = {"tipo": "abrir_url_pc", "url": "https://www.primevideo.com", "categoria": "web"}
    elif any(k in norm for k in ["modo trabajo", "modo pega", "escritorio"]):
        accion_rapida = {"tipo": "show_desktop"}
    elif any(k in norm for k in ["bloquea el pc", "bloquear pc", "bloquear equipo"]):
        accion_rapida = {"tipo": "lock_pc"}

    if accion_rapida:
        _registrar_accion_historial(accion_rapida, origen)
        await manager.broadcast({"tipo": "ejecutar_en_host", "accion": accion_rapida})
        resp = "Comando enviado al PC al tiro."
        _HISTORIAL_CHAT_LOCAL.insert(0, {"u": limpio, "a": resp})
        del _HISTORIAL_CHAT_LOCAL[12:]
        return {"respuesta": resp, "accion": accion_rapida}

    # Respaldo conversacional con Ollama local
    resp_ollama = await _consultar_ollama_local(limpio)
    if resp_ollama:
        _HISTORIAL_CHAT_LOCAL.insert(0, {"u": limpio, "a": resp_ollama})
        del _HISTORIAL_CHAT_LOCAL[12:]
        return {"respuesta": resp_ollama, "accion": None}

    fallback_msg = (
        f"Recibí '{limpio}'. Ya puedo abrir sitios/apps (como Prime Video, YouTube o WhatsApp) y controlar volumen/PC al instante; "
        "para charla abierta con IA, verifica que tu Ollama esté corriendo en el puerto 11434."
    )
    return {"respuesta": fallback_msg, "accion": None}

@app.get("/api/historial-comandos")
async def obtener_historial_comandos():
    return {"ok": True, "historial": _HISTORIAL_ACCIONES_LOCAL}

@app.get("/api/diagnostico")
async def obtener_diagnostico_sistema():
    cfg = _cargar_voice_config_seguro()
    return {
        "ok": True,
        "voces_configuradas_fish": len(cfg.get("voces_fish") or []),
        "modelo_fish": cfg.get("fish_modelo") or "s2.1-pro-free",
        "historial_acciones": len(_HISTORIAL_ACCIONES_LOCAL),
        "turnos_chat_memoria": len(_HISTORIAL_CHAT_LOCAL),
    }

@app.post("/api/leer-texto")
@app.post("/leer-texto")
async def leer_texto_en_voz(payload: Dict[str, Any]):
    texto = limpiar_texto_seguro(payload.get("texto") or payload.get("text") or payload.get("mensaje") or "")
    voz = str(payload.get("voz") or payload.get("voice") or "").strip()
    if not texto:
        return JSONResponse({"ok": False, "error": "Texto vacio para leer"}, status_code=400)

    origen = str(payload.get("origen") or "").strip().upper()
    evento = {
        "tipo": "leer_texto",
        "texto": texto,
        "voz": voz,
        "origen": origen,
    }
    await manager.broadcast(evento)
    return {"ok": True, "enviado": True, "caracteres": len(texto), "voz": voz or "activa"}