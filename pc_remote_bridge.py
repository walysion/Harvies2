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