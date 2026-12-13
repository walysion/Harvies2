Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. AGENTE NATIVO DE WINDOWS PARA CONTROL FISICO REAL (pc_remote_bridge.py)
# ==============================================================================
$bridgePy = @'
import os
import io
import sys
import json
import time
import base64
import asyncio
import subprocess
import webbrowser
import ctypes
from pathlib import Path

try:
    import websockets
except ImportError:
    subprocess.check_call([sys.executable, "-m", "pip", "install", "websockets", "pyautogui", "pillow", "psutil", "pyperclip"])
    import websockets

import pyautogui
import psutil
import pyperclip
from PIL import ImageGrab

pyautogui.FAILSAFE = False
pyautogui.PAUSE = 0.0

WS_URL = "ws://localhost:8005/ws"
DOWNLOADS_DIR = str(Path.home() / "Downloads")

# Virtual-Key Codes de Windows para volumen y multimedia
VK_VOLUME_MUTE = 0xAD
VK_VOLUME_DOWN = 0xAE
VK_VOLUME_UP = 0xAF
VK_MEDIA_NEXT_TRACK = 0xB0
VK_MEDIA_PREV_TRACK = 0xB1
VK_MEDIA_PLAY_PAUSE = 0xB3

def pulsar_tecla_vk(vk_code: int):
    ctypes.windll.user32.keybd_event(vk_code, 0, 0, 0)
    ctypes.windll.user32.keybd_event(vk_code, 0, 2, 0)

def cambiar_salida_audio_windows(indice_o_nombre: str):
    """Cicla o cambia el dispositivo de salida de audio en Windows."""
    ps_cmd = """
    $shell = New-Object -ComObject WScript.Shell
    Start-Process 'ms-settings:sound'
    """
    try:
        # Intenta usar SoundVolumeView si existe o alterna mediante PowerShell AudioDeviceCmdlets si esta instalado
        check = subprocess.run(
            ["powershell", "-NoProfile", "-Command", "Get-Command Set-AudioDevice -ErrorAction SilentlyContinue"],
            capture_output=True, text=True
        )
        if check.stdout.strip():
            subprocess.Popen([
                "powershell", "-NoProfile", "-Command",
                f"$devs = Get-AudioDevice -List | Where-Object {{$_.Type -eq 'Playback'}}; "
                f"$target = $devs | Where-Object {{$_.Name -like '*{indice_o_nombre}*'}} | Select-Object -First 1; "
                f"if ($target) {{ Set-AudioDevice -ID $target.ID }}"
            ])
        else:
            subprocess.Popen(["powershell", "-NoProfile", "-Command", ps_cmd])
    except Exception:
        pass

def ajustar_brillo_windows(nivel: int):
    nivel = max(10, min(100, int(nivel)))
    subprocess.Popen([
        "powershell", "-NoProfile", "-Command",
        f"(Get-WmiObject -Namespace root/WMI -Class WmiMonitorBrightnessMethods).WmiSetBrightness(1,{nivel})"
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def capturar_pantalla_b64(escala: float = 0.45, calidad: int = 55) -> str:
    img = ImageGrab.grab()
    if escala < 1.0:
        w, h = img.size
        img = img.resize((int(w * escala), int(h * escala)))
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=calidad)
    return base64.b64encode(buf.getvalue()).decode("ascii")

def obtener_top_procesos():
    procs = []
    for p in psutil.process_iter(["pid", "name", "memory_info"]):
        try:
            mem_mb = round((p.info["memory_info"].rss or 0) / (1024 * 1024), 1)
            if mem_mb > 35:
                procs.append({"pid": p.info["pid"], "nombre": p.info["name"], "ram_mb": mem_mb})
        except Exception:
            continue
    procs.sort(key=lambda x: x["ram_mb"], reverse=True)
    return procs[:8]

async def ejecutar_accion_host(ws, accion: dict):
    tipo = accion.get("tipo", "")

    if tipo == "abrir_web":
        url = accion.get("valor", "")
        if url:
            webbrowser.open(url)

    elif tipo == "mouse_move":
        dx = float(accion.get("dx", 0))
        dy = float(accion.get("dy", 0))
        pyautogui.moveRel(dx, dy, duration=0)

    elif tipo == "mouse_click":
        btn = accion.get("button", "left")
        doble = bool(accion.get("double", False))
        if doble:
            pyautogui.doubleClick(button=btn)
        else:
            pyautogui.click(button=btn)

    elif tipo == "mouse_scroll":
        dy = int(accion.get("dy", 0))
        pyautogui.scroll(dy)

    elif tipo == "keyboard_type":
        texto = accion.get("texto", "")
        if texto:
            pyperclip.copy(texto)
            pyautogui.hotkey("ctrl", "v")
            if accion.get("enter"):
                pyautogui.press("enter")

    elif tipo == "keyboard_hotkey":
        teclas = accion.get("teclas", [])
        if isinstance(teclas, list) and teclas:
            pyautogui.hotkey(*teclas)

    elif tipo == "audio_control":
        cmd = accion.get("cmd", "")
        if cmd == "vol_up":
            for _ in range(3): pulsar_tecla_vk(VK_VOLUME_UP)
        elif cmd == "vol_down":
            for _ in range(3): pulsar_tecla_vk(VK_VOLUME_DOWN)
        elif cmd == "mute":
            pulsar_tecla_vk(VK_VOLUME_MUTE)
        elif cmd == "play_pause":
            pulsar_tecla_vk(VK_MEDIA_PLAY_PAUSE)
        elif cmd == "next":
            pulsar_tecla_vk(VK_MEDIA_NEXT_TRACK)
        elif cmd == "prev":
            pulsar_tecla_vk(VK_MEDIA_PREV_TRACK)
        elif cmd.startswith("salida:"):
            destino = cmd.split(":", 1)[1]
            cambiar_salida_audio_windows(destino)

    elif tipo == "brillo":
        ajustar_brillo_windows(int(accion.get("nivel", 70)))

    elif tipo == "energia":
        modo = accion.get("modo", "")
        if modo == "bloquear":
            ctypes.windll.user32.LockWorkStation()
        elif modo == "suspender":
            subprocess.Popen(["rundll32.exe", "powrprof.dll,SetSuspendState", "0,1,0"])
        elif modo == "apagar_timer":
            mins = int(accion.get("minutos", 30))
            subprocess.Popen(["shutdown", "/s", "/t", str(mins * 60)])
        elif modo == "cancelar_apagado":
            subprocess.Popen(["shutdown", "/a"])

    elif tipo == "macro_escena":
        escena = accion.get("escena", "")
        if escena == "cine":
            ajustar_brillo_windows(35)
            webbrowser.open("https://www.youtube.com")
        elif escena == "trabajo":
            ajustar_brillo_windows(85)
            webbrowser.open("https://open.spotify.com")
            subprocess.Popen(["code"], shell=True)
        elif escena == "juego":
            ajustar_brillo_windows(100)

    elif tipo == "clipboard_set":
        texto = accion.get("texto", "")
        if texto:
            pyperclip.copy(texto)

    elif tipo == "solicitar_pantalla":
        full_res = bool(accion.get("hd", False))
        b64 = await asyncio.to_thread(capturar_pantalla_b64, 0.9 if full_res else 0.42, 82 if full_res else 52)
        await ws.send(json.dumps({
            "tipo": "pantalla_frame",
            "imagen": b64,
            "hd": full_res
        }))

    elif tipo == "solicitar_procesos":
        lista = await asyncio.to_thread(obtener_top_procesos)
        await ws.send(json.dumps({
            "tipo": "lista_procesos",
            "procesos": lista
        }))

    elif tipo == "matar_proceso":
        pid = int(accion.get("pid", 0))
        if pid > 0:
            subprocess.run(["taskkill", "/F", "/PID", str(pid)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            lista = await asyncio.to_thread(obtener_top_procesos)
            await ws.send(json.dumps({"tipo": "lista_procesos", "procesos": lista}))

async def bucle_puente():
    print("Puente Nativo Windows H.A.R.V.I.S. iniciado...")
    while True:
        try:
            async with websockets.connect(WS_URL, max_size=10_000_000) as ws:
                print("Conectado al Nucleo H.A.R.V.I.S. en tiempo real.")
                await ws.send(json.dumps({"tipo": "identificar_host", "plataforma": "Windows"}))
                async for raw in ws:
                    msg = json.loads(raw)
                    if msg.get("tipo") == "ejecutar_en_host":
                        await ejecutar_accion_host(ws, msg.get("accion", {}))
        except Exception as e:
            print(f"Reconectando puente en 3s... ({e})")
            await asyncio.sleep(3)

if __name__ == "__main__":
    asyncio.run(bucle_puente())
'@
Save-CleanUtf8 -RelPath "pc_remote_bridge.py" -Text $bridgePy

# ==============================================================================
# 2. BACKEND: ALARMAS, AIRDROP DE ARCHIVOS, TOUCHPAD WS Y STREAM DE PANTALLA
# ==============================================================================
$backendMainPath = Join-Path (Get-Location) "backend/app/main.py"
$backendContent = [System.IO.File]::ReadAllText($backendMainPath, [System.Text.Encoding]::UTF8)

if ($backendContent -notmatch "/api/remoto/subir-archivo") {
    $addonBackend = @'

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
            elif t == "pantalla_frame":
                await manager.broadcast(data)
            elif t == "lista_procesos":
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
'@
    Save-CleanUtf8 -RelPath "backend/app/main.py" -Text ($backendContent + $addonBackend)
}

# ==============================================================================
# 3. COMPONENTE FRONTEND: MobileRemoteDeck.tsx (LAS 20 MEJORAS TACTILES)
# ==============================================================================
$remoteDeckCode = @'
import { useState, useRef, useEffect } from 'react';
import { createPortal } from 'react-dom';
import { getBackendUrls } from '../../services/config';
import { voice } from '../../utils/voiceEngine';

interface MobileRemoteDeckProps {
  abierto: boolean;
  onClose: () => void;
}

type TabRemoto = 'touchpad' | 'audio' | 'alarmas' | 'pantalla' | 'gamepad';

interface AlarmaItem {
  id: string;
  hora: string;
  etiqueta: string;
  activa: boolean;
}

interface ProcesoItem {
  pid: number;
  nombre: string;
  ram_mb: number;
}

export function MobileRemoteDeck({ abierto, onClose }: MobileRemoteDeckProps) {
  const [tab, setTab] = useState<TabRemoto>('touchpad');
  const [wsConectado, setWsConectado] = useState(false);
  const [textoTeclado, setTextoTeclado] = useState('');
  const [brillo, setBrillo] = useState(80);
  const [minutosApagado, setMinutosApagado] = useState(45);

  // Alarmas
  const [alarmas, setAlarmas] = useState<AlarmaItem[]>([]);
  const [nuevaHora, setNuevaHora] = useState('07:30');
  const [nuevaEtiqueta, setNuevaEtiqueta] = useState('Despertar Walter');

  // Pantalla y Procesos
  const [pantallaImg, setPantallaImg] = useState<string>('');
  const [procesos, setProcesos] = useState<ProcesoItem[]>([]);
  const [estadoArchivo, setEstadoArchivo] = useState<string>('');
  const [textoIntercom, setTextoIntercom] = useState<string>('');

  const wsRef = useRef<WebSocket | null>(null);
  const lastTouchRef = useRef<{ x: number; y: number; time: number } | null>(null);

  useEffect(() => {
    if (!abierto) return;
    const { wsUrl, apiUrl } = getBackendUrls();
    const remotoWsUrl = wsUrl.replace(/\/ws$/, '/ws/remoto');
    const ws = new WebSocket(remotoWsUrl);
    wsRef.current = ws;

    ws.onopen = () => setWsConectado(true);
    ws.onclose = () => setWsConectado(false);
    ws.onmessage = (ev) => {
      try {
        const msg = JSON.parse(ev.data);
        if (msg.tipo === 'pantalla_frame' && msg.imagen) {
          setPantallaImg(`data:image/jpeg;base64,${msg.imagen}`);
        } else if (msg.tipo === 'lista_procesos' && Array.isArray(msg.procesos)) {
          setProcesos(msg.procesos);
        }
      } catch {
        // Silencioso
      }
    };

    fetch(`${apiUrl}/remoto/alarmas`)
      .then((r) => r.json())
      .then((d) => {
        if (Array.isArray(d.alarmas)) setAlarmas(d.alarmas);
      })
      .catch(() => {});

    return () => {
      ws.close();
      wsRef.current = null;
    };
  }, [abierto]);

  const enviarAccionHost = (accion: Record<string, any>) => {
    if (wsRef.current && wsRef.current.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion }));
    }
  };

  // Touchpad Handlers
  const handleTouchStart = (e: React.TouchEvent) => {
    const t = e.touches[0];
    lastTouchRef.current = { x: t.clientX, y: t.clientY, time: Date.now() };
  };

  const handleTouchMove = (e: React.TouchEvent) => {
    if (!lastTouchRef.current) return;
    if (e.touches.length === 2) {
      const t = e.touches[0];
      const dy = (lastTouchRef.current.y - t.clientY) * 3;
      enviarAccionHost({ tipo: 'mouse_scroll', dy: Math.round(dy) });
      lastTouchRef.current = { x: t.clientX, y: t.clientY, time: lastTouchRef.current.time };
      return;
    }
    const t = e.touches[0];
    const dx = (t.clientX - lastTouchRef.current.x) * 1.85;
    const dy = (t.clientY - lastTouchRef.current.y) * 1.85;
    enviarAccionHost({ tipo: 'mouse_move', dx, dy });
    lastTouchRef.current = { x: t.clientX, y: t.clientY, time: lastTouchRef.current.time };
  };

  const handleTouchEnd = (e: React.TouchEvent) => {
    if (!lastTouchRef.current) return;
    const elapsed = Date.now() - lastTouchRef.current.time;
    if (elapsed < 180) {
      enviarAccionHost({ tipo: 'mouse_click', button: e.changedTouches.length > 1 ? 'right' : 'left' });
    }
    lastTouchRef.current = null;
  };

  const agregarAlarma = async () => {
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/remoto/alarmas`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ hora: nuevaHora, etiqueta: nuevaEtiqueta }),
      });
      const data = await res.json();
      if (data.ok) setAlarmas(data.alarmas);
    } catch {
      // Silencioso
    }
  };

  const eliminarAlarma = async (id: string) => {
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/remoto/alarmas/${id}`, { method: 'DELETE' });
      const data = await res.json();
      if (data.ok) setAlarmas(data.alarmas);
    } catch {
      // Silencioso
    }
  };

  const subirArchivoAlPc = async (file?: File) => {
    if (!file) return;
    setEstadoArchivo('Enviando al PC...');
    try {
      const { apiUrl } = getBackendUrls();
      const fd = new FormData();
      fd.append('archivo', file);
      const res = await fetch(`${apiUrl}/remoto/subir-archivo`, { method: 'POST', body: fd });
      const data = await res.json();
      if (data.ok) {
        setEstadoArchivo(`Enviado: ${data.archivo}`);
      } else {
        setEstadoArchivo('Error al enviar');
      }
    } catch {
      setEstadoArchivo('Error de red');
    }
  };

  if (!abierto) return null;

  return createPortal(
    <div
      onClick={onClose}
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(5, 7, 11, 0.88)',
        backdropFilter: 'blur(14px)',
        zIndex: 999999,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 'clamp(8px, 2vw, 20px)',
      }}
    >
      <div
        onClick={(e) => e.stopPropagation()}
        style={{
          width: '100%',
          maxWidth: '720px',
          height: 'min(92dvh, 760px)',
          background: 'linear-gradient(180deg, #10151f 0%, #090c12 100%)',
          border: '1px solid var(--accent)',
          borderRadius: '18px',
          boxShadow: '0 25px 80px rgba(0,0,0,0.95)',
          display: 'flex',
          flexDirection: 'column',
          padding: 'clamp(0.85rem, 2.5vw, 1.25rem)',
          gap: '0.75rem',
          overflow: 'hidden',
          boxSizing: 'border-box',
        }}
      >
        {/* Cabecera */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem' }}>
          <div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, letterSpacing: '0.08em', color: 'var(--accent)' }}>
              CENTRO DE MANDO REMOTO PC
            </div>
            <div style={{ fontSize: '0.68rem', color: wsConectado ? '#10b981' : '#f59e0b' }}>
              {wsConectado ? 'Enlace de baja latencia activo (20 herramientas)' : 'Conectando enlace remoto...'}
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            style={{
              padding: '0.45rem 0.8rem',
              borderRadius: '9px',
              background: '#1a202c',
              border: '1px solid #2d3748',
              color: '#f3f4f6',
              fontSize: '0.75rem',
              fontWeight: 700,
              cursor: 'pointer',
            }}
          >
            Cerrar
          </button>
        </div>

        {/* Pestanas Tactiles */}
        <div className="harvis-pills-scroll" style={{ display: 'flex', gap: '0.4rem', overflowX: 'auto', paddingBottom: '4px', flexShrink: 0 }}>
          {[
            { id: 'touchpad', label: 'Touchpad & Teclado' },
            { id: 'audio', label: 'Audio & Salidas' },
            { id: 'alarmas', label: 'Alarmas & Energia' },
            { id: 'pantalla', label: 'Pantalla & Archivos' },
            { id: 'gamepad', label: 'Macros & Mando' },
          ].map((item) => (
            <button
              key={item.id}
              type="button"
              onClick={() => setTab(item.id as TabRemoto)}
              style={{
                padding: '0.42rem 0.85rem',
                borderRadius: '999px',
                fontSize: '0.74rem',
                fontWeight: 700,
                background: tab === item.id ? 'var(--accent)' : '#161c26',
                color: tab === item.id ? '#0b0e14' : '#9ca3af',
                border: tab === item.id ? '1px solid var(--accent)' : '1px solid #252e3d',
                cursor: 'pointer',
                whiteSpace: 'nowrap',
                flexShrink: 0,
              }}
            >
              {item.label}
            </button>
          ))}
        </div>

        {/* Contenido Scrolleable */}
        <div className="harvis-dark-scroll" style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.75rem', paddingRight: '2px' }}>
          {/* TAB 1: TOUCHPAD & TECLADO */}
          {tab === 'touchpad' && (
            <>
              <div
                onTouchStart={handleTouchStart}
                onTouchMove={handleTouchMove}
                onTouchEnd={handleTouchEnd}
                style={{
                  height: '220px',
                  borderRadius: '14px',
                  background: 'radial-gradient(circle at center, rgba(234,179,8,0.08), #121722)',
                  border: '1px dashed var(--accent)',
                  display: 'flex',
                  flexDirection: 'column',
                  alignItems: 'center',
                  justifyContent: 'center',
                  userSelect: 'none',
                  touchAction: 'none',
                  color: '#9ca3af',
                  fontSize: '0.78rem',
                  textAlign: 'center',
                  padding: '1rem',
                }}
              >
                <div style={{ fontWeight: 700, color: 'var(--accent)', marginBottom: '4px' }}>SUPERFICIE TOUCHPAD MULTITACTIL</div>
                <div>Desliza 1 dedo para mover cursor &middot; Toque = Clic &middot; 2 dedos = Scroll</div>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.5rem' }}>
                <button
                  type="button"
                  onClick={() => enviarAccionHost({ tipo: 'mouse_click', button: 'left' })}
                  style={{ padding: '0.68rem', borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, fontSize: '0.76rem', cursor: 'pointer' }}
                >
                  Clic Izquierdo
                </button>
                <button
                  type="button"
                  onClick={() => enviarAccionHost({ tipo: 'mouse_click', button: 'right' })}
                  style={{ padding: '0.68rem', borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, fontSize: '0.76rem', cursor: 'pointer' }}
                >
                  Clic Derecho
                </button>
              </div>

              {/* Teclado Remoto */}
              <div style={{ display: 'flex', gap: '0.45rem' }}>
                <input
                  type="text"
                  value={textoTeclado}
                  onChange={(e) => setTextoTeclado(e.target.value)}
                  placeholder="Escribe aqui para pegar en el PC..."
                  style={{ flex: 1, padding: '0.62rem 0.8rem', borderRadius: '10px', background: '#161c26', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.8rem', outline: 'none' }}
                />
                <button
                  type="button"
                  onClick={() => {
                    enviarAccionHost({ tipo: 'keyboard_type', texto: textoTeclado, enter: true });
                    setTextoTeclado('');
                  }}
                  style={{ padding: '0.62rem 0.9rem', borderRadius: '10px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.78rem', cursor: 'pointer' }}
                >
                  Enviar + Enter
                </button>
              </div>

              {/* Atajos Rapidos */}
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(95px, 1fr))', gap: '0.4rem' }}>
                {[
                  { label: 'Alt + Tab', teclas: ['alt', 'tab'] },
                  { label: 'Escritorio', teclas: ['win', 'd'] },
                  { label: 'Copiar', teclas: ['ctrl', 'c'] },
                  { label: 'Pegar', teclas: ['ctrl', 'v'] },
                  { label: 'Enter', teclas: ['enter'] },
                  { label: 'Esc', teclas: ['esc'] },
                ].map((k) => (
                  <button
                    key={k.label}
                    type="button"
                    onClick={() => enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: k.teclas })}
                    style={{ padding: '0.5rem', borderRadius: '8px', background: '#141923', border: '1px solid #252e3d', color: '#d1d5db', fontSize: '0.72rem', fontWeight: 600, cursor: 'pointer' }}
                  >
                    {k.label}
                  </button>
                ))}
              </div>
            </>
          )}

          {/* TAB 2: AUDIO, VOLUMEN, SALIDAS Y WALKIE-TALKIE */}
          {tab === 'audio' && (
            <>
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.6rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>VOLUMEN MAESTRO & MULTIMEDIA</div>
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.45rem' }}>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'vol_down' })} style={{ padding: '0.68rem', borderRadius: '9px', background: '#1c2331', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, cursor: 'pointer' }}>
                    Vol -
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'mute' })} style={{ padding: '0.68rem', borderRadius: '9px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontWeight: 700, cursor: 'pointer' }}>
                    Silenciar
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'vol_up' })} style={{ padding: '0.68rem', borderRadius: '9px', background: '#1c2331', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, cursor: 'pointer' }}>
                    Vol +
                  </button>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.45rem' }}>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'prev' })} style={{ padding: '0.6rem', borderRadius: '9px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.74rem', fontWeight: 600, cursor: 'pointer' }}>
                    Anterior
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'play_pause' })} style={{ padding: '0.6rem', borderRadius: '9px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontSize: '0.74rem', fontWeight: 800, cursor: 'pointer' }}>
                    Play / Pausa
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'next' })} style={{ padding: '0.6rem', borderRadius: '9px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.74rem', fontWeight: 600, cursor: 'pointer' }}>
                    Siguiente
                  </button>
                </div>
              </div>

              {/* Salida de Audio Windows */}
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>SALIDA DE AUDIO (DONDE SE ESCUCHA)</div>
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(130px, 1fr))', gap: '0.45rem' }}>
                  {[
                    { label: 'Audifonos / Headset', filtro: 'Head' },
                    { label: 'Parlantes / Speakers', filtro: 'Speaker' },
                    { label: 'TV / Monitor HDMI', filtro: 'HDMI' },
                  ].map((s) => (
                    <button
                      key={s.filtro}
                      type="button"
                      onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: `salida:${s.filtro}` })}
                      style={{ padding: '0.6rem', borderRadius: '9px', background: '#1a2230', border: '1px solid #2d384b', color: '#f3f4f6', fontSize: '0.73rem', fontWeight: 600, cursor: 'pointer' }}
                    >
                      {s.label}
                    </button>
                  ))}
                </div>
              </div>

              {/* Walkie-Talkie por Parlantes del PC */}
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>INTERCOMUNICADOR (HABLAR POR PARLANTES DEL PC)</div>
                <div style={{ display: 'flex', gap: '0.45rem' }}>
                  <input
                    type="text"
                    value={textoIntercom}
                    onChange={(e) => setTextoIntercom(e.target.value)}
                    placeholder="Mensaje para que Harvis lo diga en voz alta..."
                    style={{ flex: 1, padding: '0.58rem 0.75rem', borderRadius: '9px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.78rem' }}
                  />
                  <button
                    type="button"
                    onClick={() => {
                      if (!textoIntercom.trim()) return;
                      voice.hablar(textoIntercom, true);
                      if (wsRef.current?.readyState === WebSocket.OPEN) {
                        wsRef.current.send(JSON.stringify({ tipo: 'walkie_talkie', texto: textoIntercom }));
                      }
                      setTextoIntercom('');
                    }}
                    style={{ padding: '0.58rem 0.85rem', borderRadius: '9px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.76rem', cursor: 'pointer' }}
                  >
                    Hablar
                  </button>
                </div>
              </div>
            </>
          )}

          {/* TAB 3: ALARMAS, TEMPORIZADOR DE APAGADO, BRILLO Y ENERGIA */}
          {tab === 'alarmas' && (
            <>
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>ALARMAS HABLADAS EN EL PC</div>
                <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap' }}>
                  <input
                    type="time"
                    value={nuevaHora}
                    onChange={(e) => setNuevaHora(e.target.value)}
                    style={{ padding: '0.5rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.8rem' }}
                  />
                  <input
                    type="text"
                    value={nuevaEtiqueta}
                    onChange={(e) => setNuevaEtiqueta(e.target.value)}
                    placeholder="Motivo de alarma..."
                    style={{ flex: 1, minWidth: '140px', padding: '0.5rem 0.7rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.78rem' }}
                  />
                  <button
                    type="button"
                    onClick={agregarAlarma}
                    style={{ padding: '0.5rem 0.85rem', borderRadius: '8px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.75rem', cursor: 'pointer' }}
                  >
                    + Alarma
                  </button>
                </div>

                {alarmas.map((a) => (
                  <div key={a.id} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.45rem 0.65rem', borderRadius: '8px', background: '#1a212e' }}>
                    <span style={{ fontSize: '0.78rem', color: '#f3f4f6' }}>
                      <strong style={{ color: 'var(--accent)' }}>{a.hora}</strong> &mdash; {a.etiqueta}
                    </span>
                    <button type="button" onClick={() => eliminarAlarma(a.id)} style={{ background: 'transparent', border: 'none', color: '#f87171', fontWeight: 700, cursor: 'pointer' }}>
                      X
                    </button>
                  </div>
                ))}
              </div>

              {/* Brillo Monitor */}
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.74rem', marginBottom: '6px' }}>
                  <span style={{ fontWeight: 700, color: 'var(--accent)' }}>BRILLO MONITOR PC</span>
                  <span style={{ color: '#f3f4f6', fontWeight: 700 }}>{brillo}%</span>
                </div>
                <input
                  type="range"
                  min={10}
                  max={100}
                  value={brillo}
                  onChange={(e) => setBrillo(Number(e.target.value))}
                  onMouseUp={() => enviarAccionHost({ tipo: 'brillo', nivel: brillo })}
                  onTouchEnd={() => enviarAccionHost({ tipo: 'brillo', nivel: brillo })}
                  style={{ width: '100%', accentColor: 'var(--accent)' }}
                />
              </div>

              {/* Temporizador de Apagado & Energia */}
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>ENERGIA & TEMPORIZADOR DE SUENO</div>
                <div style={{ display: 'flex', gap: '0.45rem', alignItems: 'center', flexWrap: 'wrap' }}>
                  <input
                    type="number"
                    min={5}
                    max={360}
                    value={minutosApagado}
                    onChange={(e) => setMinutosApagado(Number(e.target.value))}
                    style={{ width: '75px', padding: '0.48rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.78rem' }}
                  />
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'apagar_timer', minutos: minutosApagado })} style={{ padding: '0.5rem 0.75rem', borderRadius: '8px', background: '#1f2937', border: '1px solid #374151', color: '#f3f4f6', fontSize: '0.73rem', fontWeight: 600, cursor: 'pointer' }}>
                    Apagar en {minutosApagado}m
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'cancelar_apagado' })} style={{ padding: '0.5rem 0.75rem', borderRadius: '8px', background: 'transparent', border: '1px solid #374151', color: '#9ca3af', fontSize: '0.73rem', cursor: 'pointer' }}>
                    Cancelar
                  </button>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.45rem' }}>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'bloquear' })} style={{ padding: '0.6rem', borderRadius: '9px', background: '#1e2636', border: '1px solid #2f3b52', color: '#f3f4f6', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                    Bloquear PC (Win+L)
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'suspender' })} style={{ padding: '0.6rem', borderRadius: '9px', background: 'rgba(239,68,68,0.14)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                    Suspender PC
                  </button>
                </div>
              </div>
            </>
          )}

          {/* TAB 4: VISTA DE PANTALLA, PROCESOS Y ENVIO DE ARCHIVOS */}
          {tab === 'pantalla' && (
            <>
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>VISTA DE PANTALLA DEL PC</span>
                  <div style={{ display: 'flex', gap: '0.4rem' }}>
                    <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_pantalla', hd: false })} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: '#1f2937', border: '1px solid #374151', color: '#f3f4f6', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}>
                      Refrescar Vista
                    </button>
                    <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_pantalla', hd: true })} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontSize: '0.7rem', fontWeight: 700, cursor: 'pointer' }}>
                      Captura HD
                    </button>
                  </div>
                </div>
                {pantallaImg ? (
                  <img src={pantallaImg} alt="Pantalla PC" style={{ width: '100%', borderRadius: '9px', border: '1px solid #2d3748' }} />
                ) : (
                  <div style={{ padding: '1.2rem', textAlign: 'center', color: '#9ca3af', fontSize: '0.75rem', background: '#0f131c', borderRadius: '9px' }}>
                    Presiona &quot;Refrescar Vista&quot; para ver tu monitor desde el celular.
                  </div>
                )}
              </div>

              {/* AirDrop Local: Enviar Archivo del Celular al PC */}
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>ENVIAR FOTO O ARCHIVO AL PC</div>
                <input
                  type="file"
                  onChange={(e) => subirArchivoAlPc(e.target.files?.[0])}
                  style={{ fontSize: '0.75rem', color: '#d1d5db' }}
                />
                {estadoArchivo && <div style={{ fontSize: '0.7rem', color: '#10b981' }}>{estadoArchivo}</div>}
              </div>

              {/* Administrador de Procesos */}
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>PROCESOS ACTIVOS (RAM)</span>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_procesos' })} style={{ padding: '0.32rem 0.65rem', borderRadius: '7px', background: '#1f2937', border: '1px solid #374151', color: '#f3f4f6', fontSize: '0.7rem', cursor: 'pointer' }}>
                    Actualizar Lista
                  </button>
                </div>
                {procesos.map((p) => (
                  <div key={p.pid} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.42rem 0.6rem', borderRadius: '8px', background: '#1a212e', fontSize: '0.74rem' }}>
                    <span style={{ color: '#e5e7eb' }}>{p.nombre} ({p.ram_mb} MB)</span>
                    <button type="button" onClick={() => enviarAccionHost({ tipo: 'matar_proceso', pid: p.pid })} style={{ padding: '2px 8px', borderRadius: '6px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
                      Cerrar
                    </button>
                  </div>
                ))}
              </div>
            </>
          )}

          {/* TAB 5: MACROS DE ESCENA & GAMEPAD VIRTUAL */}
          {tab === 'gamepad' && (
            <>
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>MACROS DE UN TOQUE</div>
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.45rem' }}>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'macro_escena', escena: 'cine' })} style={{ padding: '0.7rem', borderRadius: '10px', background: '#1c2433', border: '1px solid #2f3b52', color: '#f3f4f6', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                    Modo Cine
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'macro_escena', escena: 'trabajo' })} style={{ padding: '0.7rem', borderRadius: '10px', background: '#1c2433', border: '1px solid #2f3b52', color: '#f3f4f6', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                    Modo Trabajo
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'macro_escena', escena: 'juego' })} style={{ padding: '0.7rem', borderRadius: '10px', background: '#1c2433', border: '1px solid #2f3b52', color: '#f3f4f6', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                    Modo Juego
                  </button>
                </div>
              </div>

              {/* Pad Direccional para TV / Juegos / Presentaciones */}
              <div style={{ background: '#141923', padding: '1rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>CRUCETA DIRECCIONAL & PRESENTADOR</div>
                <button type="button" onClick={() => enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['up'] })} style={{ width: '74px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                  Arriba
                </button>
                <div style={{ display: 'flex', gap: '0.5rem' }}>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['left'] })} style={{ width: '74px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                    Izq
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['enter'] })} style={{ width: '74px', height: '48px', borderRadius: '10px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 800, cursor: 'pointer' }}>
                    OK
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['right'] })} style={{ width: '74px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                    Der
                  </button>
                </div>
                <button type="button" onClick={() => enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['down'] })} style={{ width: '74px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                  Abajo
                </button>
              </div>
            </>
          )}
        </div>
      </div>
    </div>,
    document.body
  );
}
'@
Save-CleanUtf8 -RelPath "frontend/src/components/modals/MobileRemoteDeck.tsx" -Text $remoteDeckCode

# ==============================================================================
# 4. INTEGRAR BOTON "MANDO MOVIL" EN LeftCorePanel.tsx PARA ABRIRLO AL INSTANTE
# ==============================================================================
$lcpPath = Join-Path (Get-Location) "frontend/src/components/hud/LeftCorePanel.tsx"
$lcpText = [System.IO.File]::ReadAllText($lcpPath, [System.Text.Encoding]::UTF8)

if ($lcpText -notmatch "MobileRemoteDeck") {
    $lcpText = $lcpText -replace "import \{ VoiceSelectorHUD, type VozItemHUD \} from '\./VoiceSelectorHUD';", "import { VoiceSelectorHUD, type VozItemHUD } from './VoiceSelectorHUD';`nimport { MobileRemoteDeck } from '../modals/MobileRemoteDeck';"
    $lcpText = $lcpText -replace "const \[sonidoHud, setSonidoHud\] = useState\(true\);", "const [sonidoHud, setSonidoHud] = useState(true);`n  const [mandoMovilAbierto, setMandoMovilAbierto] = useState(false);"
    $lcpText = $lcpText -replace "(<div style=\{\{ display: 'flex', gap: '0\.5rem' \}\}>)", "<button type=`"button`" onClick={() => setMandoMovilAbierto(true)} style={{ width: '100%', padding: '0.58rem', background: 'linear-gradient(135deg, rgba(234,179,8,0.18), rgba(234,179,8,0.06))', border: '1px solid var(--accent)', borderRadius: '10px', color: 'var(--accent)', fontSize: '0.74rem', fontWeight: 700, cursor: 'pointer' }}>Mando Remoto PC / Touchpad</button>`n      <MobileRemoteDeck abierto={mandoMovilAbierto} onClose={() => setMandoMovilAbierto(false)} />`n      `$1"
    Save-CleanUtf8 -RelPath "frontend/src/components/hud/LeftCorePanel.tsx" -Text $lcpText
}

# ==============================================================================
# 5. COPIAR Y RECONSTRUIR CONTENEDORES + ARRANCAR PUENTE NATIVO DE WINDOWS
# ==============================================================================
docker cp backend/app/main.py harviesdos_backend:/app/app/main.py
docker cp frontend/src/components/modals/MobileRemoteDeck.tsx harviesdos_frontend:/app/src/components/modals/MobileRemoteDeck.tsx
docker cp frontend/src/components/hud/LeftCorePanel.tsx harviesdos_frontend:/app/src/components/hud/LeftCorePanel.tsx

docker compose up -d --build backend frontend

# Iniciar en segundo plano el puente nativo de Windows (Touchpad, Volumen, Audio, Pantalla)
Start-Process python -ArgumentList "pc_remote_bridge.py" -WindowStyle Minimized

Write-Host "`nLas 20 mejoras de Control Remoto (Touchpad, Audio, Alarmas, Pantalla, Archivos y Macros) estan instaladas y activas!" -ForegroundColor Green