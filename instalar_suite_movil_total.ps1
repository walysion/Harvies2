Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. CORREGIR TEXTO N\u00daCLEO EN LeftCorePanel.tsx
# ==============================================================================
$lcpPath = Join-Path (Get-Location) "frontend/src/components/hud/LeftCorePanel.tsx"
if (Test-Path $lcpPath) {
    $lcpTxt = [System.IO.File]::ReadAllText($lcpPath, [System.Text.Encoding]::UTF8)
    $lcpTxt = $lcpTxt -replace "N\\u00daCLEO", "NÚCLEO" -replace "Sincronizaci\\u00f3n", "Sincronización" -replace "l\\u00ednea", "línea" -replace "\\u00c1gil", "Ágil" -replace "diagn\\u00f3stico", "diagnóstico" -replace "Diagn&oacute;stico", "Diagnóstico"
    Save-CleanUtf8 -RelPath "frontend/src/components/hud/LeftCorePanel.tsx" -Text $lcpTxt
}

# ==============================================================================
# 2. PUENTE NATIVO WIN32 API DE ALTA VELOCIDAD (pc_remote_bridge.py)
# ==============================================================================
$bridgePy = @'
import os
import io
import sys
import json
import time
import socket
import base64
import asyncio
import subprocess
import webbrowser
import ctypes
from pathlib import Path

# Asegurar dependencias en Windows
for pkg in ["websockets", "pillow", "psutil", "pyperclip"]:
    try:
        __import__(pkg if pkg != "pillow" else "PIL")
    except ImportError:
        subprocess.check_call([sys.executable, "-m", "pip", "install", pkg])

import websockets
import psutil
import pyperclip
from PIL import ImageGrab

WS_URL = "ws://localhost:8005/ws/remoto"
DOWNLOADS_DIR = Path.home() / "Downloads"
DESKTOP_DIR = Path.home() / "Desktop"

# Constantes Win32 user32.dll para control de mouse y teclado instantaneo
user32 = ctypes.windll.user32
MOUSEEVENTF_MOVE = 0x0001
MOUSEEVENTF_LEFTDOWN = 0x0002
MOUSEEVENTF_LEFTUP = 0x0004
MOUSEEVENTF_RIGHTDOWN = 0x0008
MOUSEEVENTF_RIGHTUP = 0x0010
MOUSEEVENTF_WHEEL = 0x0800

VK_VOLUME_MUTE = 0xAD
VK_VOLUME_DOWN = 0xAE
VK_VOLUME_UP = 0xAF
VK_MEDIA_NEXT_TRACK = 0xB0
VK_MEDIA_PREV_TRACK = 0xB1
VK_MEDIA_PLAY_PAUSE = 0xB3

VK_MAP = {
    "enter": 0x0D, "esc": 0x1B, "tab": 0x09, "backspace": 0x08, "space": 0x20,
    "up": 0x26, "down": 0x28, "left": 0x25, "right": 0x27,
    "ctrl": 0x11, "alt": 0x12, "shift": 0x10, "win": 0x5B,
    "c": 0x43, "v": 0x56, "d": 0x44, "w": 0x57, "t": 0x54, "f": 0x46,
    "0": 0x30, "1": 0x31, "2": 0x32, "3": 0x33, "4": 0x34,
    "5": 0x35, "6": 0x36, "7": 0x37, "8": 0x38, "9": 0x39,
    "+": 0xBB, "-": 0xBD, "*": 0x6A, "/": 0x6F, ".": 0xBE
}

class POINT(ctypes.Structure):
    _fields_ = [("x", ctypes.c_long), ("y", ctypes.c_long)]

def mover_mouse_relativo(dx: float, dy: float):
    pt = POINT()
    user32.GetCursorPos(ctypes.byref(pt))
    nuevo_x = int(pt.x + dx)
    nuevo_y = int(pt.y + dy)
    user32.SetCursorPos(nuevo_x, nuevo_y)

def clic_mouse(boton: str = "left", doble: bool = False):
    if boton == "right":
        user32.mouse_event(MOUSEEVENTF_RIGHTDOWN, 0, 0, 0, 0)
        user32.mouse_event(MOUSEEVENTF_RIGHTUP, 0, 0, 0, 0)
    else:
        user32.mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0)
        user32.mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0)
        if doble:
            time.sleep(0.05)
            user32.mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0)
            user32.mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0)

def scroll_mouse(dy: int):
    user32.mouse_event(MOUSEEVENTF_WHEEL, 0, 0, int(dy), 0)

def pulsar_vk(vk: int):
    user32.keybd_event(vk, 0, 0, 0)
    user32.keybd_event(vk, 0, 2, 0)

def pulsar_combinacion(teclas: list):
    vks = [VK_MAP[t.lower()] for t in teclas if t.lower() in VK_MAP]
    if not vks:
        return
    for vk in vks:
        user32.keybd_event(vk, 0, 0, 0)
    time.sleep(0.03)
    for vk in reversed(vks):
        user32.keybd_event(vk, 0, 2, 0)

def enviar_wake_on_lan(mac_addr: str):
    mac_clean = mac_addr.replace(":", "").replace("-", "").strip()
    if len(mac_clean) != 12:
        return
    data = bytes.fromhex("FF" * 6 + mac_clean * 16)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        s.sendto(data, ("255.255.255.255", 9))

def obtener_telemetria_pc() -> dict:
    cpu = psutil.cpu_percent(interval=0.1)
    ram = psutil.virtual_memory().percent
    temp_c = None
    try:
        out = subprocess.check_output(
            ["powershell", "-NoProfile", "-Command",
             "(Get-WmiObject MSAcpi_ThermalZoneTemperature -Namespace root/wmi -ErrorAction SilentlyContinue | Select-Object -First 1).CurrentTemperature"],
            text=True, stderr=subprocess.DEVNULL
        ).strip()
        if out.isdigit():
            temp_c = round((int(out) / 10.0) - 273.15, 1)
    except Exception:
        pass
    return {"cpu": cpu, "ram": ram, "temp": temp_c}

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
            if mem_mb > 40:
                procs.append({"pid": p.info["pid"], "nombre": p.info["name"], "ram_mb": mem_mb})
        except Exception:
            continue
    procs.sort(key=lambda x: x["ram_mb"], reverse=True)
    return procs[:8]

async def ejecutar_accion_host(ws, accion: dict):
    tipo = accion.get("tipo", "")

    if tipo == "mouse_move":
        mover_mouse_relativo(float(accion.get("dx", 0)), float(accion.get("dy", 0)))

    elif tipo == "mouse_click":
        clic_mouse(accion.get("button", "left"), bool(accion.get("double", False)))

    elif tipo == "mouse_scroll":
        scroll_mouse(int(accion.get("dy", 0)))

    elif tipo == "keyboard_type":
        texto = accion.get("texto", "")
        if texto:
            pyperclip.copy(texto)
            pulsar_combinacion(["ctrl", "v"])
            if accion.get("enter"):
                time.sleep(0.04)
                pulsar_vk(VK_MAP["enter"])

    elif tipo == "keyboard_hotkey":
        pulsar_combinacion(accion.get("teclas", []))

    elif tipo == "audio_control":
        cmd = accion.get("cmd", "")
        if cmd == "vol_up":
            for _ in range(3): pulsar_vk(VK_VOLUME_UP)
        elif cmd == "vol_down":
            for _ in range(3): pulsar_vk(VK_VOLUME_DOWN)
        elif cmd == "mute":
            pulsar_vk(VK_VOLUME_MUTE)
        elif cmd == "play_pause":
            pulsar_vk(VK_MEDIA_PLAY_PAUSE)
        elif cmd == "next":
            pulsar_vk(VK_MEDIA_NEXT_TRACK)
        elif cmd == "prev":
            pulsar_vk(VK_MEDIA_PREV_TRACK)
        elif cmd == "seek_back":
            pulsar_vk(VK_MAP["left"])
        elif cmd == "seek_fwd":
            pulsar_vk(VK_MAP["right"])
        elif cmd.startswith("salida:"):
            subprocess.Popen(["powershell", "-NoProfile", "-Command", "Start-Process 'ms-settings:sound'"])

    elif tipo == "brillo":
        nivel = max(10, min(100, int(accion.get("nivel", 75))))
        subprocess.Popen([
            "powershell", "-NoProfile", "-Command",
            f"(Get-WmiObject -Namespace root/WMI -Class WmiMonitorBrightnessMethods).WmiSetBrightness(1,{nivel})"
        ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    elif tipo == "energia":
        modo = accion.get("modo", "")
        if modo == "bloquear":
            user32.LockWorkStation()
        elif modo == "suspender":
            subprocess.Popen(["rundll32.exe", "powrprof.dll,SetSuspendState", "0,1,0"])
        elif modo == "apagar_timer":
            mins = int(accion.get("minutos", 30))
            subprocess.Popen(["shutdown", "/s", "/t", str(mins * 60)])
        elif modo == "cancelar_apagado":
            subprocess.Popen(["shutdown", "/a"])
        elif modo == "wol":
            enviar_wake_on_lan(accion.get("mac", ""))

    elif tipo == "macro_escena":
        escena = accion.get("escena", "")
        if escena == "cine":
            webbrowser.open("https://www.youtube.com")
        elif escena == "trabajo":
            webbrowser.open("https://open.spotify.com")
            subprocess.Popen(["code"], shell=True)
        elif escena == "juego":
            subprocess.Popen(["powershell", "-NoProfile", "-Command", "Start-Process 'steam://'"])

    elif tipo == "guardar_escaneo":
        b64 = accion.get("imagen_b64", "")
        nombre = accion.get("nombre", f"escaneo_{int(time.time())}.jpg")
        if b64:
            raw_bytes = base64.b64decode(b64.split(",")[-1])
            ruta = DESKTOP_DIR / nombre
            with open(ruta, "wb") as f:
                f.write(raw_bytes)

    elif tipo == "abrir_url_pc":
        url = accion.get("url", "").strip()
        if url:
            if not url.startswith("http"):
                url = "https://www.google.com/search?q=" + url
            webbrowser.open(url)

    elif tipo == "solicitar_telemetria":
        datos = await asyncio.to_thread(obtener_telemetria_pc)
        await ws.send(json.dumps({"tipo": "telemetria_pc", **datos}))

    elif tipo == "solicitar_pantalla":
        full_res = bool(accion.get("hd", False))
        b64 = await asyncio.to_thread(capturar_pantalla_b64, 0.9 if full_res else 0.45, 82 if full_res else 55)
        await ws.send(json.dumps({"tipo": "pantalla_frame", "imagen": b64, "hd": full_res}))

    elif tipo == "solicitar_procesos":
        lista = await asyncio.to_thread(obtener_top_procesos)
        await ws.send(json.dumps({"tipo": "lista_procesos", "procesos": lista}))

    elif tipo == "matar_proceso":
        pid = int(accion.get("pid", 0))
        if pid > 0:
            subprocess.run(["taskkill", "/F", "/PID", str(pid)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            lista = await asyncio.to_thread(obtener_top_procesos)
            await ws.send(json.dumps({"tipo": "lista_procesos", "procesos": lista}))

async def bucle_puente():
    print("Puente Win32 H.A.R.V.I.S. activo y esperando ordenes del celular...")
    while True:
        try:
            async with websockets.connect(WS_URL, max_size=15_000_000) as ws:
                print("Conectado al servidor H.A.R.V.I.S. (/ws/remoto)!")
                await ws.send(json.dumps({"tipo": "host_online", "plataforma": "Windows"}))
                async for raw in ws:
                    msg = json.loads(raw)
                    if msg.get("tipo") == "ejecutar_en_host":
                        await ejecutar_accion_host(ws, msg.get("accion", {}))
        except Exception as e:
            print(f"Reconectando puente en 2s... ({e})")
            await asyncio.sleep(2)

if __name__ == "__main__":
    asyncio.run(bucle_puente())
'@
Save-CleanUtf8 -RelPath "pc_remote_bridge.py" -Text $bridgePy

# ==============================================================================
# 3. ACTUALIZAR /ws/remoto EN backend/app/main.py PARA REENVIAR TELEMETRIA Y HOST
# ==============================================================================
$backendMainPath = Join-Path (Get-Location) "backend/app/main.py"
$backendContent = [System.IO.File]::ReadAllText($backendMainPath, [System.Text.Encoding]::UTF8)

$nuevoWsRemoto = @'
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
'@

$backendContent = [regex]::Replace($backendContent, '@app\.websocket\("/ws/remoto"\)[\s\S]*$', $nuevoWsRemoto)
Save-CleanUtf8 -RelPath "backend/app/main.py" -Text $backendContent

# ==============================================================================
# 4. SUITE MOVIL COMPLETA (20+ FUNCIONES REALES + TOUCHPAD RATON Y TACTIL)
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

type TabRemoto = 'touchpad' | 'sensores' | 'audio' | 'camara' | 'energia' | 'pantalla';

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
  const [hostWindowsActivo, setHostWindowsActivo] = useState(false);

  // Touchpad & Numpad
  const [textoTeclado, setTextoTeclado] = useState('');
  const [mostrarNumpad, setMostrarNumpad] = useState(false);
  const [sensibilidad, setSensibilidad] = useState(2.2);

  // Sensores (Air Mouse, Volante, Agitar)
  const [airMouseActivo, setAirMouseActivo] = useState(false);
  const [shakeActivo, setShakeActivo] = useState(false);

  // Audio & Soundboard
  const [textoIntercom, setTextoIntercom] = useState('');

  // Camara & Escaner / QR
  const [urlAbrirPc, setUrlAbrirPc] = useState('');
  const [estadoEscaner, setEstadoEscaner] = useState('');

  // Energia, Alarmas & Telemetria CPU/RAM
  const [brillo, setBrillo] = useState(80);
  const [minutosApagado, setMinutosApagado] = useState(45);
  const [macWol, setMacWol] = useState('');
  const [alarmas, setAlarmas] = useState<AlarmaItem[]>([]);
  const [nuevaHora, setNuevaHora] = useState('07:30');
  const [nuevaEtiqueta, setNuevaEtiqueta] = useState('Despertar Walter');
  const [telemetria, setTelemetria] = useState<{ cpu: number; ram: number; temp: number | null }>({ cpu: 0, ram: 0, temp: null });

  // Pantalla & Procesos
  const [pantallaImg, setPantallaImg] = useState<string>('');
  const [procesos, setProcesos] = useState<ProcesoItem[]>([]);
  const [estadoArchivo, setEstadoArchivo] = useState<string>('');

  const wsRef = useRef<WebSocket | null>(null);
  const pointerRef = useRef<{ x: number; y: number; time: number; active: boolean } | null>(null);

  const vibrar = (ms = 18) => {
    if (typeof navigator !== 'undefined' && 'vibrate' in navigator) {
      try { navigator.vibrate(ms); } catch {}
    }
  };

  const enviarAccionHost = (accion: Record<string, any>) => {
    if (wsRef.current && wsRef.current.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion }));
    }
  };

  useEffect(() => {
    if (!abierto) return;
    const { wsUrl, apiUrl } = getBackendUrls();
    const remotoWsUrl = wsUrl.replace(/\/ws$/, '/ws/remoto');
    const ws = new WebSocket(remotoWsUrl);
    wsRef.current = ws;

    ws.onopen = () => {
      setWsConectado(true);
      ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_telemetria' } }));
    };
    ws.onclose = () => setWsConectado(false);
    ws.onmessage = (ev) => {
      try {
        const msg = JSON.parse(ev.data);
        if (msg.tipo === 'pantalla_frame' && msg.imagen) {
          setPantallaImg(`data:image/jpeg;base64,${msg.imagen}`);
          setHostWindowsActivo(true);
        } else if (msg.tipo === 'lista_procesos' && Array.isArray(msg.procesos)) {
          setProcesos(msg.procesos);
          setHostWindowsActivo(true);
        } else if (msg.tipo === 'telemetria_pc') {
          setTelemetria({ cpu: msg.cpu || 0, ram: msg.ram || 0, temp: msg.temp ?? null });
          setHostWindowsActivo(true);
        } else if (msg.tipo === 'host_online') {
          setHostWindowsActivo(true);
        }
      } catch {}
    };

    fetch(`${apiUrl}/remoto/alarmas`)
      .then((r) => r.json())
      .then((d) => { if (Array.isArray(d.alarmas)) setAlarmas(d.alarmas); })
      .catch(() => {});

    return () => {
      ws.close();
      wsRef.current = null;
    };
  }, [abierto]);

  // Sensor Giroscopio -> Air Mouse en el aire
  useEffect(() => {
    if (!airMouseActivo || !abierto) return;
    const onOrientation = (e: DeviceOrientationEvent) => {
      if (e.gamma === null || e.beta === null) return;
      const dx = Math.abs(e.gamma) > 3 ? e.gamma * 0.75 : 0;
      const dy = Math.abs(e.beta - 45) > 3 ? (e.beta - 45) * 0.75 : 0;
      if (dx !== 0 || dy !== 0) {
        enviarAccionHost({ tipo: 'mouse_move', dx, dy });
      }
    };
    window.addEventListener('deviceorientation', onOrientation);
    return () => window.removeEventListener('deviceorientation', onOrientation);
  }, [airMouseActivo, abierto]);

  // Sensor Acelerometro -> Agitar celular para silenciar PC
  useEffect(() => {
    if (!shakeActivo || !abierto) return;
    let lastShake = 0;
    const onMotion = (e: DeviceMotionEvent) => {
      const acc = e.accelerationIncludingGravity;
      if (!acc) return;
      const fuerza = Math.abs(acc.x || 0) + Math.abs(acc.y || 0) + Math.abs(acc.z || 0);
      if (fuerza > 36 && Date.now() - lastShake > 1500) {
        lastShake = Date.now();
        vibrar(60);
        enviarAccionHost({ tipo: 'audio_control', cmd: 'mute' });
      }
    };
    window.addEventListener('devicemotion', onMotion);
    return () => window.removeEventListener('devicemotion', onMotion);
  }, [shakeActivo, abierto]);

  // Pointer Events unificados (funciona tanto con dedo en celular como con raton en PC)
  const onPadPointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    e.currentTarget.setPointerCapture(e.pointerId);
    pointerRef.current = { x: e.clientX, y: e.clientY, time: Date.now(), active: true };
  };

  const onPadPointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!pointerRef.current || !pointerRef.current.active) return;
    const dx = (e.clientX - pointerRef.current.x) * sensibilidad;
    const dy = (e.clientY - pointerRef.current.y) * sensibilidad;
    if (Math.abs(dx) > 0.3 || Math.abs(dy) > 0.3) {
      enviarAccionHost({ tipo: 'mouse_move', dx, dy });
      pointerRef.current.x = e.clientX;
      pointerRef.current.y = e.clientY;
    }
  };

  const onPadPointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!pointerRef.current) return;
    const duracion = Date.now() - pointerRef.current.time;
    if (duracion < 190) {
      vibrar(15);
      enviarAccionHost({ tipo: 'mouse_click', button: e.button === 2 ? 'right' : 'left' });
    }
    pointerRef.current = null;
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
      if (data.ok) { vibrar(20); setAlarmas(data.alarmas); }
    } catch {}
  };

  const eliminarAlarma = async (id: string) => {
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/remoto/alarmas/${id}`, { method: 'DELETE' });
      const data = await res.json();
      if (data.ok) setAlarmas(data.alarmas);
    } catch {}
  };

  const capturarCamaraAlEscritorio = (file?: File) => {
    if (!file) return;
    setEstadoEscaner('Enviando escaneo al Escritorio del PC...');
    const reader = new FileReader();
    reader.onload = () => {
      enviarAccionHost({
        tipo: 'guardar_escaneo',
        imagen_b64: reader.result,
        nombre: `escaneo_harvis_${Date.now()}.jpg`,
      });
      vibrar(30);
      setEstadoEscaner('Guardado en el Escritorio de tu PC!');
    };
    reader.readAsDataURL(file);
  };

  const subirArchivoAlPc = async (file?: File) => {
    if (!file) return;
    setEstadoArchivo('Transfiriendo archivo...');
    try {
      const { apiUrl } = getBackendUrls();
      const fd = new FormData();
      fd.append('archivo', file);
      const res = await fetch(`${apiUrl}/remoto/subir-archivo`, { method: 'POST', body: fd });
      const data = await res.json();
      if (data.ok) {
        vibrar(25);
        setEstadoArchivo(`Recibido en PC: ${data.archivo}`);
      }
    } catch {
      setEstadoArchivo('Error de transferencia');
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
          maxWidth: '760px',
          height: 'min(93dvh, 780px)',
          background: 'linear-gradient(180deg, #10151f 0%, #090c12 100%)',
          border: '1px solid var(--accent)',
          borderRadius: '18px',
          boxShadow: '0 25px 80px rgba(0,0,0,0.95)',
          display: 'flex',
          flexDirection: 'column',
          padding: 'clamp(0.8rem, 2.2vw, 1.2rem)',
          gap: '0.7rem',
          overflow: 'hidden',
          boxSizing: 'border-box',
        }}
      >
        {/* Cabecera */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
          <div>
            <div style={{ fontSize: '0.86rem', fontWeight: 800, letterSpacing: '0.08em', color: 'var(--accent)' }}>
              SUITE MANDO REMOTO TOTAL PC
            </div>
            <div style={{ fontSize: '0.68rem', color: hostWindowsActivo ? '#10b981' : wsConectado ? '#38bdf8' : '#f59e0b' }}>
              {hostWindowsActivo ? 'Puente Windows Win32 conectado y listo' : wsConectado ? 'Enlace WebSocket activo' : 'Conectando...'}
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            style={{ padding: '0.45rem 0.8rem', borderRadius: '9px', background: '#1a202c', border: '1px solid #2d3748', color: '#f3f4f6', fontSize: '0.75rem', fontWeight: 700, cursor: 'pointer' }}
          >
            Cerrar
          </button>
        </div>

        {/* Pestanas Tactiles */}
        <div className="harvis-pills-scroll" style={{ display: 'flex', gap: '0.38rem', overflowX: 'auto', paddingBottom: '4px', flexShrink: 0 }}>
          {[
            { id: 'touchpad', label: 'Touchpad & Teclado' },
            { id: 'sensores', label: 'Air Mouse & Sensores' },
            { id: 'audio', label: 'Audio & Soundboard' },
            { id: 'camara', label: 'Camara / OCR / Web' },
            { id: 'energia', label: 'Alarmas & CPU/RAM' },
            { id: 'pantalla', label: 'Pantalla & Archivos' },
          ].map((item) => (
            <button
              key={item.id}
              type="button"
              onClick={() => { vibrar(12); setTab(item.id as TabRemoto); }}
              style={{
                padding: '0.4rem 0.8rem',
                borderRadius: '999px',
                fontSize: '0.73rem',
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

        {/* Cuerpo Scrolleable */}
        <div className="harvis-dark-scroll" style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.7rem', paddingRight: '2px' }}>
          {/* TAB 1: TOUCHPAD DE ALTA PRECISION + TECLADO + NUMPAD */}
          {tab === 'touchpad' && (
            <>
              <div style={{ display: 'flex', gap: '0.45rem', alignItems: 'stretch' }}>
                <div
                  onPointerDown={onPadPointerDown}
                  onPointerMove={onPadPointerMove}
                  onPointerUp={onPadPointerUp}
                  onContextMenu={(e) => { e.preventDefault(); enviarAccionHost({ tipo: 'mouse_click', button: 'right' }); }}
                  style={{
                    flex: 1,
                    height: '215px',
                    borderRadius: '14px',
                    background: 'radial-gradient(circle at center, rgba(234,179,8,0.1), #121722)',
                    border: '1px dashed var(--accent)',
                    display: 'flex',
                    flexDirection: 'column',
                    alignItems: 'center',
                    justifyContent: 'center',
                    userSelect: 'none',
                    touchAction: 'none',
                    color: '#9ca3af',
                    fontSize: '0.76rem',
                    textAlign: 'center',
                    padding: '1rem',
                    cursor: 'crosshair',
                  }}
                >
                  <div style={{ fontWeight: 800, color: 'var(--accent)', marginBottom: '4px' }}>TOUCHPAD WIN32 DE ALTA VELOCIDAD</div>
                  <div>Desliza para mover cursor &middot; Toque = Clic &middot; Doble clic abajo</div>
                </div>

                {/* Barra lateral de Scroll Tactil */}
                <div style={{ display: 'flex', flexDirection: 'column', gap: '0.4rem', width: '54px' }}>
                  <button
                    type="button"
                    onClick={() => { vibrar(10); enviarAccionHost({ tipo: 'mouse_scroll', dy: 240 }); }}
                    style={{ flex: 1, borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: 'var(--accent)', fontWeight: 800, fontSize: '0.72rem', cursor: 'pointer' }}
                  >
                    Subir
                  </button>
                  <button
                    type="button"
                    onClick={() => { vibrar(10); enviarAccionHost({ tipo: 'mouse_scroll', dy: -240 }); }}
                    style={{ flex: 1, borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: 'var(--accent)', fontWeight: 800, fontSize: '0.72rem', cursor: 'pointer' }}
                  >
                    Bajar
                  </button>
                </div>
              </div>

              {/* Botones Clic Izq / Doble Clic / Clic Der */}
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr 1fr', gap: '0.45rem' }}>
                <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'mouse_click', button: 'left' }); }} style={{ padding: '0.65rem', borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                  Clic Izq
                </button>
                <button type="button" onClick={() => { vibrar(20); enviarAccionHost({ tipo: 'mouse_click', button: 'left', double: true }); }} style={{ padding: '0.65rem', borderRadius: '10px', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                  Doble Clic
                </button>
                <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'mouse_click', button: 'right' }); }} style={{ padding: '0.65rem', borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                  Clic Der
                </button>
              </div>

              {/* Sensibilidad */}
              <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem', fontSize: '0.72rem', color: '#9ca3af' }}>
                <span>Velocidad cursor:</span>
                <input type="range" min={1} max={5} step={0.2} value={sensibilidad} onChange={(e) => setSensibilidad(Number(e.target.value))} style={{ flex: 1, accentColor: 'var(--accent)' }} />
                <span style={{ color: 'var(--accent)', fontWeight: 700 }}>{sensibilidad.toFixed(1)}x</span>
              </div>

              {/* Teclado Remoto + Toggle Numpad */}
              <div style={{ display: 'flex', gap: '0.4rem' }}>
                <input
                  type="text"
                  value={textoTeclado}
                  onChange={(e) => setTextoTeclado(e.target.value)}
                  placeholder="Escribir texto directo al PC..."
                  style={{ flex: 1, padding: '0.6rem 0.75rem', borderRadius: '10px', background: '#161c26', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.78rem', outline: 'none' }}
                />
                <button
                  type="button"
                  onClick={() => {
                    vibrar(15);
                    enviarAccionHost({ tipo: 'keyboard_type', texto: textoTeclado, enter: true });
                    setTextoTeclado('');
                  }}
                  style={{ padding: '0.6rem 0.85rem', borderRadius: '10px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.75rem', cursor: 'pointer' }}
                >
                  Enviar
                </button>
                <button
                  type="button"
                  onClick={() => setMostrarNumpad(!mostrarNumpad)}
                  style={{ padding: '0.6rem 0.7rem', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#e5e7eb', fontWeight: 700, fontSize: '0.72rem', cursor: 'pointer' }}
                >
                  123
                </button>
              </div>

              {mostrarNumpad && (
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: '0.38rem', background: '#131822', padding: '0.6rem', borderRadius: '11px' }}>
                  {['7', '8', '9', '/', '4', '5', '6', '*', '1', '2', '3', '-', '0', '.', 'enter', '+'].map((k) => (
                    <button
                      key={k}
                      type="button"
                      onClick={() => { vibrar(12); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: [k] }); }}
                      style={{ padding: '0.58rem', borderRadius: '8px', background: k === 'enter' ? 'var(--accent)' : '#1d2534', border: 'none', color: k === 'enter' ? '#0b0e14' : '#f3f4f6', fontWeight: 800, fontSize: '0.8rem', cursor: 'pointer' }}
                    >
                      {k === 'enter' ? 'OK' : k}
                    </button>
                  ))}
                </div>
              )}

              {/* Atajos Rapidos */}
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(88px, 1fr))', gap: '0.38rem' }}>
                {[
                  { label: 'Alt + Tab', teclas: ['alt', 'tab'] },
                  { label: 'Escritorio', teclas: ['win', 'd'] },
                  { label: 'Copiar', teclas: ['ctrl', 'c'] },
                  { label: 'Pegar', teclas: ['ctrl', 'v'] },
                  { label: 'Cerrar Tab', teclas: ['ctrl', 'w'] },
                  { label: 'Esc', teclas: ['esc'] },
                ].map((k) => (
                  <button key={k.label} type="button" onClick={() => { vibrar(12); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: k.teclas }); }} style={{ padding: '0.48rem', borderRadius: '8px', background: '#141923', border: '1px solid #252e3d', color: '#d1d5db', fontSize: '0.71rem', fontWeight: 600, cursor: 'pointer' }}>
                    {k.label}
                  </button>
                ))}
              </div>
            </>
          )}

          {/* TAB 2: AIR MOUSE GIROSCOPIO, AGITAR PARA SILENCIAR & CRUCETA */}
          {tab === 'sensores' && (
            <>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.5rem' }}>
                <button
                  type="button"
                  onClick={() => { vibrar(25); setAirMouseActivo(!airMouseActivo); }}
                  style={{
                    padding: '0.85rem',
                    borderRadius: '12px',
                    background: airMouseActivo ? 'var(--accent)' : '#161d29',
                    border: '1px solid var(--accent)',
                    color: airMouseActivo ? '#0b0e14' : 'var(--accent)',
                    fontWeight: 800,
                    fontSize: '0.76rem',
                    cursor: 'pointer',
                  }}
                >
                  {airMouseActivo ? 'Air Mouse: ACTIVO' : 'Activar Air Mouse (Giroscopio)'}
                </button>

                <button
                  type="button"
                  onClick={() => { vibrar(25); setShakeActivo(!shakeActivo); }}
                  style={{
                    padding: '0.85rem',
                    borderRadius: '12px',
                    background: shakeActivo ? '#10b981' : '#161d29',
                    border: '1px solid #10b981',
                    color: shakeActivo ? '#0b0e14' : '#10b981',
                    fontWeight: 800,
                    fontSize: '0.76rem',
                    cursor: 'pointer',
                  }}
                >
                  {shakeActivo ? 'Agitar = Mute: ON' : 'Agitar para Silenciar PC'}
                </button>
              </div>

              {/* Cruceta Direccional / Presentador */}
              <div style={{ background: '#141923', padding: '1rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>CRUCETA DIRECCIONAL / PRESENTADOR DIAPOSITIVAS</div>
                <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['up'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                  Arriba
                </button>
                <div style={{ display: 'flex', gap: '0.5rem' }}>
                  <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['left'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                    Anterior
                  </button>
                  <button type="button" onClick={() => { vibrar(20); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['enter'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 800, cursor: 'pointer' }}>
                    OK
                  </button>
                  <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['right'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                    Siguiente
                  </button>
                </div>
                <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['down'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                  Abajo
                </button>
              </div>
            </>
          )}

          {/* TAB 3: AUDIO, VOLUMEN, MULTIMEDIA Y SOUNDBOARD CHILENO */}
          {tab === 'audio' && (
            <>
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>VOLUMEN & MULTIMEDIA YOUTUBE / SPOTIFY</div>
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.45rem' }}>
                  <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'audio_control', cmd: 'vol_down' }); }} style={{ padding: '0.65rem', borderRadius: '9px', background: '#1c2331', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, cursor: 'pointer' }}>
                    Vol -
                  </button>
                  <button type="button" onClick={() => { vibrar(25); enviarAccionHost({ tipo: 'audio_control', cmd: 'mute' }); }} style={{ padding: '0.65rem', borderRadius: '9px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontWeight: 700, cursor: 'pointer' }}>
                    Mute
                  </button>
                  <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'audio_control', cmd: 'vol_up' }); }} style={{ padding: '0.65rem', borderRadius: '9px', background: '#1c2331', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, cursor: 'pointer' }}>
                    Vol +
                  </button>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(5, 1fr)', gap: '0.35rem' }}>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'prev' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}>
                    Ant
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'seek_back' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}>
                    -5s
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'play_pause' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontSize: '0.72rem', fontWeight: 800, cursor: 'pointer' }}>
                    Play
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'seek_fwd' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}>
                    +5s
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'next' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}>
                    Sig
                  </button>
                </div>

                <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'salida:sound' })} style={{ padding: '0.52rem', borderRadius: '8px', background: '#1a2230', border: '1px solid #2d384b', color: '#d1d5db', fontSize: '0.72rem', fontWeight: 600, cursor: 'pointer' }}>
                  Cambiar Salida de Audio (Audifonos / Parlantes / TV)
                </button>
              </div>

              {/* Soundboard con Voz Actual */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>SOUNDBOARD CHILENO & INTERCOMUNICADOR</div>
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.4rem' }}>
                  {[
                    'Que pasa mi sangre, estamos en linea!',
                    'Oye hermano, contesta el telefono po!',
                    'Sistemas de Harvis al cien por ciento.',
                    'Alerta maxima en la habitacion!',
                  ].map((frase) => (
                    <button
                      key={frase}
                      type="button"
                      onClick={() => {
                        vibrar(20);
                        voice.hablar(frase, true);
                        if (wsRef.current?.readyState === WebSocket.OPEN) {
                          wsRef.current.send(JSON.stringify({ tipo: 'walkie_talkie', texto: frase }));
                        }
                      }}
                      style={{ padding: '0.55rem', borderRadius: '8px', background: '#1a2230', border: '1px solid #2d3748', color: '#f3f4f6', fontSize: '0.7rem', textAlign: 'left', cursor: 'pointer' }}
                    >
                      {frase}
                    </button>
                  ))}
                </div>

                <div style={{ display: 'flex', gap: '0.4rem', marginTop: '4px' }}>
                  <input
                    type="text"
                    value={textoIntercom}
                    onChange={(e) => setTextoIntercom(e.target.value)}
                    placeholder="Escribe lo que quieres que diga el PC..."
                    style={{ flex: 1, padding: '0.55rem 0.7rem', borderRadius: '9px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.76rem' }}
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
                    style={{ padding: '0.55rem 0.8rem', borderRadius: '9px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}
                  >
                    Decir
                  </button>
                </div>
              </div>
            </>
          )}

          {/* TAB 4: ESCANER CAMARA AL ESCRITORIO & LANZADOR DE ENLACES */}
          {tab === 'camara' && (
            <>
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>ESCANER DE DOCUMENTOS / BOLETAS AL ESCRITORIO DEL PC</div>
                <div style={{ fontSize: '0.71rem', color: '#9ca3af' }}>
                  Toma una foto con la camara de tu celular y se guardara automaticamente en el Escritorio de Windows.
                </div>
                <input
                  type="file"
                  accept="image/*"
                  capture="environment"
                  onChange={(e) => capturarCamaraAlEscritorio(e.target.files?.[0])}
                  style={{ fontSize: '0.76rem', color: '#f3f4f6' }}
                />
                {estadoEscaner && <div style={{ fontSize: '0.72rem', color: '#10b981', fontWeight: 600 }}>{estadoEscaner}</div>}
              </div>

              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>ABRIR ENLACE O BUSQUEDA DIRECTO EN CHROME DEL PC</div>
                <div style={{ display: 'flex', gap: '0.4rem' }}>
                  <input
                    type="text"
                    value={urlAbrirPc}
                    onChange={(e) => setUrlAbrirPc(e.target.value)}
                    placeholder="Pega link de YouTube, TikTok o texto a buscar..."
                    style={{ flex: 1, padding: '0.58rem 0.75rem', borderRadius: '9px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.76rem' }}
                  />
                  <button
                    type="button"
                    onClick={() => {
                      if (!urlAbrirPc.trim()) return;
                      vibrar(20);
                      enviarAccionHost({ tipo: 'abrir_url_pc', url: urlAbrirPc });
                      setUrlAbrirPc('');
                    }}
                    style={{ padding: '0.58rem 0.85rem', borderRadius: '9px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.75rem', cursor: 'pointer' }}
                  >
                    Abrir en PC
                  </button>
                </div>
              </div>
            </>
          )}

          {/* TAB 5: MONITOR CPU/RAM, ALARMAS, ENERGIA Y WAKE-ON-LAN */}
          {tab === 'energia' && (
            <>
              {/* Monitor Telemetria CPU/RAM/Temp */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                <div style={{ display: 'flex', gap: '1rem', fontSize: '0.76rem' }}>
                  <span>CPU: <strong style={{ color: 'var(--accent)' }}>{telemetria.cpu}%</strong></span>
                  <span>RAM: <strong style={{ color: '#38bdf8' }}>{telemetria.ram}%</strong></span>
                  {telemetria.temp !== null && <span>Temp: <strong style={{ color: '#f87171' }}>{telemetria.temp}&deg;C</strong></span>}
                </div>
                <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_telemetria' })} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: '#1e2636', border: '1px solid #303c54', color: '#f3f4f6', fontSize: '0.7rem', cursor: 'pointer' }}>
                  Medir
                </button>
              </div>

              {/* Alarmas */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>ALARMAS DESPERTADOR EN PC</div>
                <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap' }}>
                  <input type="time" value={nuevaHora} onChange={(e) => setNuevaHora(e.target.value)} style={{ padding: '0.48rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.78rem' }} />
                  <input type="text" value={nuevaEtiqueta} onChange={(e) => setNuevaEtiqueta(e.target.value)} placeholder="Motivo..." style={{ flex: 1, minWidth: '130px', padding: '0.48rem 0.65rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.76rem' }} />
                  <button type="button" onClick={agregarAlarma} style={{ padding: '0.48rem 0.8rem', borderRadius: '8px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                    + Alarma
                  </button>
                </div>
                {alarmas.map((a) => (
                  <div key={a.id} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.42rem 0.6rem', borderRadius: '8px', background: '#1a212e', fontSize: '0.76rem' }}>
                    <span><strong style={{ color: 'var(--accent)' }}>{a.hora}</strong> &mdash; {a.etiqueta}</span>
                    <button type="button" onClick={() => eliminarAlarma(a.id)} style={{ background: 'transparent', border: 'none', color: '#f87171', fontWeight: 700, cursor: 'pointer' }}>X</button>
                  </div>
                ))}
              </div>

              {/* Brillo & Temporizador */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.73rem' }}>
                  <span style={{ fontWeight: 700, color: 'var(--accent)' }}>BRILLO PANTALLA PC</span>
                  <span>{brillo}%</span>
                </div>
                <input type="range" min={10} max={100} value={brillo} onChange={(e) => setBrillo(Number(e.target.value))} onPointerUp={() => enviarAccionHost({ tipo: 'brillo', nivel: brillo })} style={{ width: '100%', accentColor: 'var(--accent)' }} />

                <div style={{ display: 'flex', gap: '0.4rem', alignItems: 'center', flexWrap: 'wrap', marginTop: '4px' }}>
                  <input type="number" min={5} max={360} value={minutosApagado} onChange={(e) => setMinutosApagado(Number(e.target.value))} style={{ width: '70px', padding: '0.45rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.76rem' }} />
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'apagar_timer', minutos: minutosApagado })} style={{ padding: '0.48rem 0.72rem', borderRadius: '8px', background: '#1f2937', border: '1px solid #374151', color: '#f3f4f6', fontSize: '0.72rem', cursor: 'pointer' }}>
                    Apagar en {minutosApagado}m
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'cancelar_apagado' })} style={{ padding: '0.48rem 0.72rem', borderRadius: '8px', background: 'transparent', border: '1px solid #374151', color: '#9ca3af', fontSize: '0.72rem', cursor: 'pointer' }}>
                    Cancelar
                  </button>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.45rem' }}>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'bloquear' })} style={{ padding: '0.58rem', borderRadius: '9px', background: '#1e2636', border: '1px solid #2f3b52', color: '#f3f4f6', fontWeight: 700, fontSize: '0.73rem', cursor: 'pointer' }}>
                    Bloquear PC
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'suspender' })} style={{ padding: '0.58rem', borderRadius: '9px', background: 'rgba(239,68,68,0.14)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontWeight: 700, fontSize: '0.73rem', cursor: 'pointer' }}>
                    Suspender PC
                  </button>
                </div>
              </div>

              {/* Wake-on-LAN */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', gap: '0.4rem' }}>
                <input type="text" value={macWol} onChange={(e) => setMacWol(e.target.value)} placeholder="MAC PC (ej. AA:BB:CC:DD:EE:FF)" style={{ flex: 1, padding: '0.5rem 0.7rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.75rem' }} />
                <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'wol', mac: macWol })} style={{ padding: '0.5rem 0.8rem', borderRadius: '8px', background: '#10b981', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.73rem', cursor: 'pointer' }}>
                  Encender WOL
                </button>
              </div>
            </>
          )}

          {/* TAB 6: VISTA DE PANTALLA, PROCESOS Y ENVIO DE ARCHIVOS */}
          {tab === 'pantalla' && (
            <>
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <span style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>VISTA EN VIVO DEL MONITOR</span>
                  <div style={{ display: 'flex', gap: '0.35rem' }}>
                    <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_pantalla', hd: false })} style={{ padding: '0.34rem 0.6rem', borderRadius: '7px', background: '#1f2937', border: '1px solid #374151', color: '#f3f4f6', fontSize: '0.7rem', cursor: 'pointer' }}>
                      Refrescar
                    </button>
                    <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_pantalla', hd: true })} style={{ padding: '0.34rem 0.6rem', borderRadius: '7px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontSize: '0.7rem', fontWeight: 700, cursor: 'pointer' }}>
                      HD
                    </button>
                  </div>
                </div>
                {pantallaImg ? (
                  <img src={pantallaImg} alt="Monitor PC" style={{ width: '100%', borderRadius: '9px', border: '1px solid #2d3748' }} />
                ) : (
                  <div style={{ padding: '1.1rem', textAlign: 'center', color: '#9ca3af', fontSize: '0.74rem', background: '#0f131c', borderRadius: '9px' }}>
                    Toca &quot;Refrescar&quot; para ver la pantalla de tu PC aqui.
                  </div>
                )}
              </div>

              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.4rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>TRANSFERIR ARCHIVO AL PC</div>
                <input type="file" onChange={(e) => subirArchivoAlPc(e.target.files?.[0])} style={{ fontSize: '0.74rem', color: '#d1d5db' }} />
                {estadoArchivo && <div style={{ fontSize: '0.7rem', color: '#10b981' }}>{estadoArchivo}</div>}
              </div>

              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.4rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <span style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>ADMINISTRADOR DE TAREAS (RAM)</span>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_procesos' })} style={{ padding: '0.32rem 0.6rem', borderRadius: '7px', background: '#1f2937', border: '1px solid #374151', color: '#f3f4f6', fontSize: '0.7rem', cursor: 'pointer' }}>
                    Actualizar
                  </button>
                </div>
                {procesos.map((p) => (
                  <div key={p.pid} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.4rem 0.6rem', borderRadius: '8px', background: '#1a212e', fontSize: '0.73rem' }}>
                    <span style={{ color: '#e5e7eb' }}>{p.nombre} ({p.ram_mb} MB)</span>
                    <button type="button" onClick={() => enviarAccionHost({ tipo: 'matar_proceso', pid: p.pid })} style={{ padding: '2px 8px', borderRadius: '6px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
                      Cerrar
                    </button>
                  </div>
                ))}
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
# 5. COPIAR TODO A CONTENEDORES, REINICIAR Y ARRANCAR PUENTE WIN32 EN VIVO
# ==============================================================================
docker cp backend/app/main.py harviesdos_backend:/app/app/main.py
docker cp frontend/src/components/hud/LeftCorePanel.tsx harviesdos_frontend:/app/src/components/hud/LeftCorePanel.tsx
docker cp frontend/src/components/modals/MobileRemoteDeck.tsx harviesdos_frontend:/app/src/components/modals/MobileRemoteDeck.tsx

docker compose restart backend frontend
Start-Sleep -Seconds 3

# Detener instancias viejas del puente si existian e iniciar el nuevo puente Win32
Get-Process python -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like "*pc_remote_bridge*" } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Process python -ArgumentList "pc_remote_bridge.py"

Write-Host "`nSuite Movil Total instalada y Puente Win32 iniciado! Recarga http://192.168.1.86:5175 en tu celular." -ForegroundColor Green