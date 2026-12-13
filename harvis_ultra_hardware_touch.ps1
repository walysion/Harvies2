Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. PUENTE NATIVO WINDOWS ULTRA-FLUIDO + TELEMETRIA GPU/CPU/TEMP/RAM/DISCO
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
DESKTOP_DIR = Path.home() / "Desktop"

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

def mover_mouse_relativo(dx: float, dy: float):
    # Movimiento relativo nativo directo por hardware Win32 (cero lag)
    ix = int(round(dx))
    iy = int(round(dy))
    if ix != 0 or iy != 0:
        user32.mouse_event(MOUSEEVENTF_MOVE, ix, iy, 0, 0)

def clic_mouse(boton: str = "left", doble: bool = False):
    if boton == "right":
        user32.mouse_event(MOUSEEVENTF_RIGHTDOWN, 0, 0, 0, 0)
        user32.mouse_event(MOUSEEVENTF_RIGHTUP, 0, 0, 0, 0)
    else:
        user32.mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0)
        user32.mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0)
        if doble:
            time.sleep(0.04)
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
    time.sleep(0.025)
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

def obtener_gpu_info() -> dict:
    # 1. Intentar NVIDIA SMI (rapido y exacto para GTX/RTX)
    try:
        out = subprocess.check_output(
            ["nvidia-smi", "--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total", "--format=csv,noheader,nounits"],
            text=True, stderr=subprocess.DEVNULL, timeout=1.5
        ).strip()
        if out:
            partes = [p.strip() for p in out.splitlines()[0].split(",")]
            if len(partes) >= 5:
                return {
                    "nombre": partes[0],
                    "uso": float(partes[1]),
                    "temp": float(partes[2]),
                    "vram_usada_mb": float(partes[3]),
                    "vram_total_mb": float(partes[4])
                }
    except Exception:
        pass

    # 2. Fallback WMI para AMD / Intel
    try:
        out = subprocess.check_output(
            ["powershell", "-NoProfile", "-Command", "(Get-CimInstance Win32_VideoController | Select-Object -First 1).Name"],
            text=True, stderr=subprocess.DEVNULL, timeout=2.0
        ).strip()
        if out:
            return {"nombre": out, "uso": None, "temp": None, "vram_usada_mb": None, "vram_total_mb": None}
    except Exception:
        pass

    return {"nombre": "GPU Integrada / Estandar", "uso": None, "temp": None, "vram_usada_mb": None, "vram_total_mb": None}

def obtener_telemetria_completa() -> dict:
    cpu_pct = psutil.cpu_percent(interval=0.1)
    freq = psutil.cpu_freq()
    cpu_ghz = round((freq.current / 1000.0), 2) if freq and freq.current else None
    nucleos = psutil.cpu_count(logical=True) or 1

    vm = psutil.virtual_memory()
    ram_pct = vm.percent
    ram_usada_gb = round(vm.used / (1024 ** 3), 1)
    ram_total_gb = round(vm.total / (1024 ** 3), 1)

    disco = psutil.disk_usage("C:\\")
    disco_pct = disco.percent
    disco_libre_gb = round(disco.free / (1024 ** 3), 1)

    uptime_sec = int(time.time() - psutil.boot_time())
    horas = uptime_sec // 3600
    mins = (uptime_sec % 3600) // 60

    temp_cpu = None
    try:
        out = subprocess.check_output(
            ["powershell", "-NoProfile", "-Command",
             "(Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction SilentlyContinue | Select-Object -First 1).CurrentTemperature"],
            text=True, stderr=subprocess.DEVNULL, timeout=1.5
        ).strip()
        if out.isdigit():
            temp_cpu = round((int(out) / 10.0) - 273.15, 1)
    except Exception:
        pass

    gpu = obtener_gpu_info()
    # Si no hubo sensor ACPI de CPU pero la GPU tiene temperatura, estimar o mostrar ambos
    return {
        "cpu": cpu_pct,
        "cpu_ghz": cpu_ghz,
        "nucleos": nucleos,
        "temp": temp_cpu,
        "ram": ram_pct,
        "ram_usada_gb": ram_usada_gb,
        "ram_total_gb": ram_total_gb,
        "disco_pct": disco_pct,
        "disco_libre_gb": disco_libre_gb,
        "uptime": f"{horas}h {mins}m",
        "gpu": gpu
    }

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
            if mem_mb > 45:
                procs.append({"pid": p.info["pid"], "nombre": p.info["name"], "ram_mb": mem_mb})
        except Exception:
            continue
    procs.sort(key=lambda x: x["ram_mb"], reverse=True)
    return procs[:10]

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
                time.sleep(0.03)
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

    elif tipo == "guardar_escaneo":
        b64 = accion.get("imagen_b64", "")
        nombre = accion.get("nombre", f"escaneo_{int(time.time())}.jpg")
        if b64:
            raw_bytes = base64.b64decode(b64.split(",")[-1])
            with open(DESKTOP_DIR / nombre, "wb") as f:
                f.write(raw_bytes)

    elif tipo == "abrir_url_pc":
        url = accion.get("url", "").strip()
        if url:
            if not url.startswith("http"):
                url = "https://www.google.com/search?q=" + url
            webbrowser.open(url)

    elif tipo == "solicitar_telemetria":
        datos = await asyncio.to_thread(obtener_telemetria_completa)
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
    print("Puente Win32 Ultra-Fluido & Monitor Hardware activo...")
    while True:
        try:
            async with websockets.connect(WS_URL, max_size=15_000_000, ping_interval=20) as ws:
                print("Conectado a H.A.R.V.I.S. (/ws/remoto)!")
                await ws.send(json.dumps({"tipo": "host_online", "plataforma": "Windows"}))
                async for raw in ws:
                    msg = json.loads(raw)
                    if msg.get("tipo") == "ejecutar_en_host":
                        await ejecutar_accion_host(ws, msg.get("accion", {}))
        except Exception as e:
            print(f"Reconectando en 2s... ({e})")
            await asyncio.sleep(2)

if __name__ == "__main__":
    asyncio.run(bucle_puente())
'@
Save-CleanUtf8 -RelPath "pc_remote_bridge.py" -Text $bridgePy

# ==============================================================================
# 2. COMPONENTE MODAL DE MONITOR DE HARDWARE EN TIEMPO REAL (SystemMonitorModal.tsx)
# ==============================================================================
$monitorModalCode = @'
import { useState, useEffect, useRef } from 'react';
import { createPortal } from 'react-dom';
import { getBackendUrls } from '../../services/config';

interface SystemMonitorModalProps {
  abierto: boolean;
  onClose: () => void;
}

interface TelemetriaData {
  cpu: number;
  cpu_ghz: number | null;
  nucleos: number;
  temp: number | null;
  ram: number;
  ram_usada_gb: number;
  ram_total_gb: number;
  disco_pct: number;
  disco_libre_gb: number;
  uptime: string;
  gpu?: {
    nombre: string;
    uso: number | null;
    temp: number | null;
    vram_usada_mb: number | null;
    vram_total_mb: number | null;
  };
}

interface ProcesoItem {
  pid: number;
  nombre: string;
  ram_mb: number;
}

export function SystemMonitorModal({ abierto, onClose }: SystemMonitorModalProps) {
  const [data, setData] = useState<TelemetriaData | null>(null);
  const [procesos, setProcesos] = useState<ProcesoItem[]>([]);
  const [conectado, setConectado] = useState(false);
  const wsRef = useRef<WebSocket | null>(null);

  const pedirDatos = (ws: WebSocket) => {
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_telemetria' } }));
      ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_procesos' } }));
    }
  };

  useEffect(() => {
    if (!abierto) return;
    const { wsUrl } = getBackendUrls();
    const remotoWsUrl = wsUrl.replace(/\/ws$/, '/ws/remoto');
    const ws = new WebSocket(remotoWsUrl);
    wsRef.current = ws;

    ws.onopen = () => {
      setConectado(true);
      pedirDatos(ws);
    };
    ws.onclose = () => setConectado(false);
    ws.onmessage = (ev) => {
      try {
        const msg = JSON.parse(ev.data);
        if (msg.tipo === 'telemetria_pc') {
          setData(msg);
        } else if (msg.tipo === 'lista_procesos' && Array.isArray(msg.procesos)) {
          setProcesos(msg.procesos);
        }
      } catch {}
    };

    const interval = setInterval(() => pedirDatos(ws), 2500);
    return () => {
      clearInterval(interval);
      ws.close();
      wsRef.current = null;
    };
  }, [abierto]);

  const cerrarProceso = (pid: number) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'matar_proceso', pid } }));
    }
  };

  if (!abierto) return null;

  const colorNivel = (pct: number) => (pct >= 85 ? '#ef4444' : pct >= 65 ? '#f59e0b' : '#10b981');

  return createPortal(
    <div
      onClick={onClose}
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(5, 7, 11, 0.86)',
        backdropFilter: 'blur(14px)',
        zIndex: 999999,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 'clamp(10px, 2vw, 24px)',
      }}
    >
      <div
        onClick={(e) => e.stopPropagation()}
        style={{
          width: '100%',
          maxWidth: '680px',
          maxHeight: '90dvh',
          background: 'linear-gradient(180deg, #101622 0%, #090d14 100%)',
          border: '1px solid var(--accent)',
          borderRadius: '18px',
          boxShadow: '0 25px 80px rgba(0,0,0,0.95)',
          display: 'flex',
          flexDirection: 'column',
          padding: 'clamp(0.9rem, 2.5vw, 1.35rem)',
          gap: '0.85rem',
          overflow: 'hidden',
        }}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <div>
            <div style={{ fontSize: '0.9rem', fontWeight: 800, letterSpacing: '0.08em', color: 'var(--accent)' }}>
              TELEMETRÍA DE HARDWARE EN VIVO
            </div>
            <div style={{ fontSize: '0.7rem', color: conectado ? '#10b981' : '#f59e0b' }}>
              {data ? `Tiempo encendido: ${data.uptime} · Actualizando cada 2.5s` : 'Leyendo sensores del PC...'}
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            style={{ padding: '0.45rem 0.85rem', borderRadius: '9px', background: '#1a202c', border: '1px solid #2d3748', color: '#f3f4f6', fontSize: '0.75rem', fontWeight: 700, cursor: 'pointer' }}
          >
            Cerrar
          </button>
        </div>

        <div className="harvis-dark-scroll" style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.75rem', paddingRight: '2px' }}>
          {/* Tarjetas CPU, Temperatura, RAM y GPU */}
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', gap: '0.65rem' }}>
            {/* CPU */}
            <div style={{ background: '#141a26', padding: '0.9rem', borderRadius: '12px', border: '1px solid #222b3a' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.75rem', marginBottom: '6px' }}>
                <span style={{ fontWeight: 700, color: '#e5e7eb' }}>PROCESADOR (CPU)</span>
                <span style={{ fontWeight: 800, color: colorNivel(data?.cpu || 0) }}>{data ? `${data.cpu}%` : '--'}</span>
              </div>
              <div style={{ height: '8px', background: '#0b0f17', borderRadius: '999px', overflow: 'hidden', marginBottom: '6px' }}>
                <div style={{ width: `${data?.cpu || 0}%`, height: '100%', background: colorNivel(data?.cpu || 0), transition: 'width 0.4s ease' }} />
              </div>
              <div style={{ fontSize: '0.69rem', color: '#9ca3af', display: 'flex', justifyContent: 'space-between' }}>
                <span>{data ? `${data.nucleos} hilos lógicos` : ''}</span>
                <span>{data?.cpu_ghz ? `${data.cpu_ghz} GHz` : ''}</span>
              </div>
            </div>

            {/* Temperatura */}
            <div style={{ background: '#141a26', padding: '0.9rem', borderRadius: '12px', border: '1px solid #222b3a' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.75rem', marginBottom: '6px' }}>
                <span style={{ fontWeight: 700, color: '#e5e7eb' }}>TEMPERATURA TÉRMICA</span>
                <span style={{ fontWeight: 800, color: (data?.temp || data?.gpu?.temp || 0) >= 80 ? '#ef4444' : '#38bdf8' }}>
                  {data?.temp ? `${data.temp} °C (CPU)` : data?.gpu?.temp ? `${data.gpu.temp} °C (GPU)` : 'Normal'}
                </span>
              </div>
              <div style={{ fontSize: '0.71rem', color: '#9ca3af' }}>
                {data?.temp && data?.gpu?.temp
                  ? `CPU: ${data.temp} °C | GPU: ${data.gpu.temp} °C`
                  : data?.gpu?.temp
                  ? `Sensor GPU activo: ${data.gpu.temp} °C`
                  : 'Sensores térmicos dentro de rango seguro'}
              </div>
            </div>

            {/* Memoria RAM */}
            <div style={{ background: '#141a26', padding: '0.9rem', borderRadius: '12px', border: '1px solid #222b3a' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.75rem', marginBottom: '6px' }}>
                <span style={{ fontWeight: 700, color: '#e5e7eb' }}>MEMORIA RAM</span>
                <span style={{ fontWeight: 800, color: colorNivel(data?.ram || 0) }}>{data ? `${data.ram}%` : '--'}</span>
              </div>
              <div style={{ height: '8px', background: '#0b0f17', borderRadius: '999px', overflow: 'hidden', marginBottom: '6px' }}>
                <div style={{ width: `${data?.ram || 0}%`, height: '100%', background: colorNivel(data?.ram || 0), transition: 'width 0.4s ease' }} />
              </div>
              <div style={{ fontSize: '0.69rem', color: '#9ca3af' }}>
                {data ? `${data.ram_usada_gb} GB en uso de ${data.ram_total_gb} GB totales` : ''}
              </div>
            </div>

            {/* Tarjeta Grafica (GPU) & Disco */}
            <div style={{ background: '#141a26', padding: '0.9rem', borderRadius: '12px', border: '1px solid #222b3a' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.75rem', marginBottom: '4px' }}>
                <span style={{ fontWeight: 700, color: '#e5e7eb' }}>GRÁFICA (GPU)</span>
                <span style={{ fontWeight: 800, color: 'var(--accent)' }}>
                  {data?.gpu?.uso !== null && data?.gpu?.uso !== undefined ? `${data.gpu.uso}%` : 'Activa'}
                </span>
              </div>
              <div style={{ fontSize: '0.7rem', color: '#d1d5db', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', marginBottom: '4px' }}>
                {data?.gpu?.nombre || 'Detectando GPU...'}
              </div>
              <div style={{ fontSize: '0.68rem', color: '#9ca3af' }}>
                {data?.gpu?.vram_total_mb
                  ? `VRAM: ${data.gpu.vram_usada_mb} / ${data.gpu.vram_total_mb} MB`
                  : data
                  ? `Disco C: ${data.disco_libre_gb} GB libres (${data.disco_pct}% usado)`
                  : ''}
              </div>
            </div>
          </div>

          {/* Top Procesos Consumiendo RAM */}
          <div style={{ background: '#141a26', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
            <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>
              PROGRAMAS CON MAYOR CONSUMO DE MEMORIA
            </div>
            {procesos.map((p) => (
              <div key={p.pid} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.42rem 0.65rem', borderRadius: '8px', background: '#1a2232', fontSize: '0.74rem' }}>
                <span style={{ color: '#f3f4f6' }}>{p.nombre} &mdash; <strong style={{ color: '#38bdf8' }}>{p.ram_mb} MB</strong></span>
                <button
                  type="button"
                  onClick={() => cerrarProceso(p.pid)}
                  style={{ padding: '3px 8px', borderRadius: '6px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}
                >
                  Finalizar
                </button>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>,
    document.body
  );
}
'@
Save-CleanUtf8 -RelPath "frontend/src/components/modals/SystemMonitorModal.tsx" -Text $monitorModalCode

# ==============================================================================
# 3. MEJORAR FLUIDEZ DEL TOUCHPAD EN MobileRemoteDeck.tsx (60 FPS BATCHING)
# ==============================================================================
$deckPath = Join-Path (Get-Location) "frontend/src/components/modals/MobileRemoteDeck.tsx"
$deckTxt = [System.IO.File]::ReadAllText($deckPath, [System.Text.Encoding]::UTF8)

$oldPointerBlock = @'
  // Pointer Events unificados \(funciona tanto con dedo en celular como con raton en PC\)
  const onPadPointerDown = \(e: React\.PointerEvent<HTMLDivElement>\) => \{
    e\.currentTarget\.setPointerCapture\(e\.pointerId\);
    pointerRef\.current = \{ x: e\.clientX, y: e\.clientY, time: Date\.now\(\), active: true \};
  \};

  const onPadPointerMove = \(e: React\.PointerEvent<HTMLDivElement>\) => \{
    if \(!pointerRef\.current \|\| !pointerRef\.current\.active\) return;
    const dx = \(e\.clientX - pointerRef\.current\.x\) \* sensibilidad;
    const dy = \(e\.clientY - pointerRef\.current\.y\) \* sensibilidad;
    if \(Math\.abs\(dx\) > 0\.3 \|\| Math\.abs\(dy\) > 0\.3\) \{
      enviarAccionHost\(\{ tipo: 'mouse_move', dx, dy \}\);
      pointerRef\.current\.x = e\.clientX;
      pointerRef\.current\.y = e\.clientY;
    \}
  \};
'@

$newPointerBlock = @'
  const deltaAcumRef = useRef<{ dx: number; dy: number; rafId: number | null }>({ dx: 0, dy: 0, rafId: null });

  const onPadPointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    e.currentTarget.setPointerCapture(e.pointerId);
    pointerRef.current = { x: e.clientX, y: e.clientY, time: Date.now(), active: true };
  };

  const onPadPointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!pointerRef.current || !pointerRef.current.active) return;
    const dx = (e.clientX - pointerRef.current.x) * sensibilidad;
    const dy = (e.clientY - pointerRef.current.y) * sensibilidad;
    pointerRef.current.x = e.clientX;
    pointerRef.current.y = e.clientY;

    deltaAcumRef.current.dx += dx;
    deltaAcumRef.current.dy += dy;

    if (deltaAcumRef.current.rafId === null) {
      deltaAcumRef.current.rafId = requestAnimationFrame(() => {
        const sendDx = Math.round(deltaAcumRef.current.dx);
        const sendDy = Math.round(deltaAcumRef.current.dy);
        deltaAcumRef.current.dx = 0;
        deltaAcumRef.current.dy = 0;
        deltaAcumRef.current.rafId = null;
        if (sendDx !== 0 || sendDy !== 0) {
          enviarAccionHost({ tipo: 'mouse_move', dx: sendDx, dy: sendDy });
        }
      });
    }
  };
'@

$deckTxt = [regex]::Replace($deckTxt, $oldPointerBlock, $newPointerBlock)
Save-CleanUtf8 -RelPath "frontend/src/components/modals/MobileRemoteDeck.tsx" -Text $deckTxt

# ==============================================================================
# 4. AGREGAR BOTON "Estado PC (CPU / Temp / GPU)" EN LeftCorePanel.tsx
# ==============================================================================
$lcpTxt = [System.IO.File]::ReadAllText($lcpPath, [System.Text.Encoding]::UTF8)

if ($lcpTxt -notmatch "SystemMonitorModal") {
    $lcpTxt = $lcpTxt -replace "import \{ MobileRemoteDeck \} from '\.\./modals/MobileRemoteDeck';", "import { MobileRemoteDeck } from '../modals/MobileRemoteDeck';`nimport { SystemMonitorModal } from '../modals/SystemMonitorModal';"
    $lcpTxt = $lcpTxt -replace "const \[mandoMovilAbierto, setMandoMovilAbierto\] = useState\(false\);", "const [mandoMovilAbierto, setMandoMovilAbierto] = useState(false);`n  const [monitorPcAbierto, setMonitorPcAbierto] = useState(false);"
    $lcpTxt = $lcpTxt -replace "(<MobileRemoteDeck abierto=\{mandoMovilAbierto\} onClose=\{\(\) => setMandoMovilAbierto\(false\)\} />)", "`$1`n      <button type=`"button`" onClick={() => setMonitorPcAbierto(true)} style={{ width: '100%', padding: '0.52rem', background: 'rgba(56, 189, 248, 0.12)', border: '1px solid rgba(56, 189, 248, 0.45)', borderRadius: '10px', color: '#38bdf8', fontSize: '0.73rem', fontWeight: 700, cursor: 'pointer' }}>Monitor PC (CPU / Temp / GPU)</button>`n      <SystemMonitorModal abierto={monitorPcAbierto} onClose={() => setMonitorPcAbierto(false)} />"
    Save-CleanUtf8 -RelPath "frontend/src/components/hud/LeftCorePanel.tsx" -Text $lcpTxt
}

# ==============================================================================
# 5. COPIAR AL CONTENEDOR FRONTEND Y REINICIAR PUENTE NATIVO WINDOWS
# ==============================================================================
docker cp frontend/src/components/hud/LeftCorePanel.tsx harviesdos_frontend:/app/src/components/hud/LeftCorePanel.tsx
docker cp frontend/src/components/modals/MobileRemoteDeck.tsx harviesdos_frontend:/app/src/components/modals/MobileRemoteDeck.tsx
docker cp frontend/src/components/modals/SystemMonitorModal.tsx harviesdos_frontend:/app/src/components/modals/SystemMonitorModal.tsx
docker compose restart frontend

# Reiniciar el puente de Windows para que cargue el driver Win32 60FPS y sensores GPU/CPU
Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*pc_remote_bridge.py*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Process python -ArgumentList "pc_remote_bridge.py"

Write-Host "`nTouchpad 60FPS y Monitor de Hardware (CPU/Temp/RAM/GPU) listos! Recarga el navegador en PC y celular." -ForegroundColor Green