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
import ctypes.wintypes
from pathlib import Path

import websockets
import psutil
import pyperclip
from PIL import ImageGrab, ImageDraw

WS_URL = "ws://localhost:8005/ws/remoto"
DESKTOP_DIR = Path.home() / "Desktop"

user32 = ctypes.windll.user32
try:
    user32.SetProcessDPIAware()
except Exception:
    pass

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
    "c": 0x43, "v": 0x56, "d": 0x44, "w": 0x57, "t": 0x54, "f": 0x46, "f4": 0x73,
    "0": 0x30, "1": 0x31, "2": 0x32, "3": 0x33, "4": 0x34,
    "5": 0x35, "6": 0x36, "7": 0x37, "8": 0x38, "9": 0x39,
    "+": 0xBB, "-": 0xBD, "*": 0x6A, "/": 0x6F, ".": 0xBE
}

_last_net = psutil.net_io_counters()
_last_disk = psutil.disk_io_counters()
_last_ts = time.time()
_hw_specs_cache = None
_gpu_cache = {"nombre": "NVIDIA GeForce RTX 5060 Ti", "uso": 0.0, "temp": 38.0, "vram_usada_mb": 0, "vram_total_mb": 8151, "watts": 30.0}
_gpu_last_ts = 0.0
_last_ping_ms = 18
_last_ping_ts = 0.0
_ultima_url_abierta = ""
_ultimo_ts_url = 0.0

def _lanzar_app_escritorio(nombre_app: str, protocolo_fallback: str = "", url_fallback: str = "") -> bool:
    clave = (nombre_app or "").strip().lower()
    candidatos_exe = []

    if clave in ("spotify", "spotify:"):
        candidatos_exe = [
            Path(os.environ.get("APPDATA", "")) / "Spotify" / "Spotify.exe",
            Path(os.environ.get("LOCALAPPDATA", "")) / "Microsoft" / "WindowsApps" / "Spotify.exe",
        ]
    elif clave in ("discord", "discord:"):
        local_app = Path(os.environ.get("LOCALAPPDATA", "")) / "Discord"
        if local_app.exists():
            for exe in sorted(local_app.glob("app-*/Discord.exe"), reverse=True):
                candidatos_exe.append(exe)
        candidatos_exe.append(Path(os.environ.get("LOCALAPPDATA", "")) / "Discord" / "Update.exe")
    elif clave in ("steam", "steam://open/main"):
        candidatos_exe = [
            Path("C:/Program Files (x86)/Steam/steam.exe"),
            Path("C:/Program Files/Steam/steam.exe"),
        ]

    for exe_path in candidatos_exe:
        if exe_path and exe_path.exists():
            try:
                if exe_path.name.lower() == "update.exe" and "discord" in clave:
                    subprocess.Popen([str(exe_path), "--processStart", "Discord.exe"], shell=False)
                else:
                    subprocess.Popen([str(exe_path)], shell=False)
                return True
            except Exception:
                continue

    if protocolo_fallback:
        try:
            os.startfile(protocolo_fallback)
            return True
        except Exception:
            pass

    if url_fallback:
        try:
            os.startfile(url_fallback)
            return True
        except Exception:
            webbrowser.open(url_fallback, new=2, autoraise=True)
            return True

    return False

def abrir_enlace_seguro(url: str, categoria: str = "auto"):
    limpio = (url or "").strip()
    if not limpio:
        return

    baja = limpio.lower()
    cat = (categoria or "auto").strip().lower()

    if cat == "web":
        mapa_web = {
            "spotify": "https://open.spotify.com",
            "spotify:": "https://open.spotify.com",
            "discord": "https://discord.com/app",
            "discord:": "https://discord.com/app",
            "steam": "https://store.steampowered.com",
            "steam://open/main": "https://store.steampowered.com",
            "prime": "https://www.primevideo.com",
            "prime video": "https://www.primevideo.com",
            "youtube": "https://www.youtube.com",
            "netflix": "https://www.netflix.com",
        }
        destino_web = mapa_web.get(baja, limpio)
        if not destino_web.startswith(("http://", "https://")):
            destino_web = "https://www.google.com/search?q=" + destino_web
        try:
            os.startfile(destino_web)
        except Exception:
            webbrowser.open(destino_web, new=2, autoraise=True)
        return

    es_escritorio = (
        cat == "desktop"
        or baja in ("spotify", "spotify:", "discord", "discord:", "steam", "steam://open/main", "calc", "explorer")
        or baja.startswith(("spotify:", "discord:", "steam://", "ms-settings:"))
    )

    if es_escritorio:
        if "spotify" in baja:
            _lanzar_app_escritorio("spotify", "spotify:", "https://open.spotify.com")
            return
        if "discord" in baja:
            _lanzar_app_escritorio("discord", "discord:", "https://discord.com/app")
            return
        if "steam" in baja:
            _lanzar_app_escritorio("steam", "steam://open/main", "https://store.steampowered.com")
            return
        if baja == "calc":
            subprocess.Popen(["calc.exe"], shell=False)
            return
        if baja == "explorer":
            subprocess.Popen(["explorer.exe"], shell=False)
            return

    if not limpio.startswith(("http://", "https://", "spotify:", "discord:", "steam://", "ms-settings:")):
        limpio = "https://www.google.com/search?q=" + limpio

    try:
        os.startfile(limpio)
    except Exception:
        webbrowser.open(limpio, new=2, autoraise=True)

def obtener_specs_reales_pc() -> dict:
    global _hw_specs_cache
    if _hw_specs_cache:
        return _hw_specs_cache
    _hw_specs_cache = {
        "cpu_nombre": "AMD Ryzen 7 5700X 8-Core Processor",
        "placa_madre": "Placa Madre AM4",
        "ram_tipo": "DDR4",
        "ram_mhz": 3200,
        "ram_slots": 2,
        "discos_fisicos": []
    }
    return _hw_specs_cache

def obtener_particiones_reales() -> list:
    unidades = []
    for part in psutil.disk_partitions(all=False):
        if "cdrom" in part.opts or not part.fstype:
            continue
        try:
            uso = psutil.disk_usage(part.mountpoint)
            unidades.append({
                "letra": part.device.replace("\\", ""),
                "total_gb": round(uso.total / (1024 ** 3), 1),
                "libre_gb": round(uso.free / (1024 ** 3), 1),
                "usado_gb": round(uso.used / (1024 ** 3), 1),
                "pct": uso.percent
            })
        except Exception:
            continue
    return unidades

def medir_ping_ms() -> int:
    global _last_ping_ms, _last_ping_ts
    if time.time() - _last_ping_ts < 6.0:
        return _last_ping_ms
    _last_ping_ts = time.time()
    try:
        t0 = time.perf_counter()
        with socket.create_connection(("8.8.8.8", 53), timeout=0.45):
            _last_ping_ms = max(1, int((time.perf_counter() - t0) * 1000))
    except Exception:
        pass
    return _last_ping_ms

def obtener_gpu_info() -> dict:
    global _gpu_cache, _gpu_last_ts
    if time.time() - _gpu_last_ts < 0.75:
        return _gpu_cache
    _gpu_last_ts = time.time()
    try:
        out = subprocess.check_output(
            ["nvidia-smi", "--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw", "--format=csv,noheader,nounits"],
            text=True, stderr=subprocess.DEVNULL, timeout=1.0
        ).strip()
        if out:
            partes = [p.strip() for p in out.splitlines()[0].split(",")]
            if len(partes) >= 5:
                watts = float(partes[5]) if len(partes) >= 6 and partes[5].replace(".", "", 1).isdigit() else 35.0
                _gpu_cache = {
                    "nombre": partes[0],
                    "uso": float(partes[1]),
                    "temp": float(partes[2]),
                    "vram_usada_mb": float(partes[3]),
                    "vram_total_mb": float(partes[4]),
                    "watts": watts
                }
    except Exception:
        pass
    return _gpu_cache

def obtener_telemetria_rapida() -> dict:
    global _last_net, _last_disk, _last_ts
    ahora = time.time()
    dt = max(0.3, ahora - _last_ts)

    net_now = psutil.net_io_counters()
    dl_mbps = round(((net_now.bytes_recv - _last_net.bytes_recv) * 8) / (dt * 1_000_000), 2)
    ul_mbps = round(((net_now.bytes_sent - _last_net.bytes_sent) * 8) / (dt * 1_000_000), 2)
    _last_net = net_now

    disk_now = psutil.disk_io_counters()
    read_mbs = round((disk_now.read_bytes - _last_disk.read_bytes) / (dt * 1_048_576), 1) if disk_now and _last_disk else 0.0
    write_mbs = round((disk_now.write_bytes - _last_disk.write_bytes) / (dt * 1_048_576), 1) if disk_now and _last_disk else 0.0
    _last_disk = disk_now
    _last_ts = ahora

    cpu_pct = psutil.cpu_percent(interval=None)
    freq = psutil.cpu_freq()
    cpu_ghz = round((freq.current / 1000.0), 2) if freq and freq.current else 3.4
    nucleos = psutil.cpu_count(logical=True) or 16

    vm = psutil.virtual_memory()
    particiones = obtener_particiones_reales()
    total_almac = round(sum(u["total_gb"] for u in particiones), 0)
    libre_almac = round(sum(u["libre_gb"] for u in particiones), 0)
    disco_c = next((u for u in particiones if u["letra"].startswith("C")), particiones[0] if particiones else {"pct": 0, "libre_gb": 0})

    uptime_sec = int(ahora - psutil.boot_time())
    horas = uptime_sec // 3600
    mins = (uptime_sec % 3600) // 60
    segs = uptime_sec % 60

    specs = obtener_specs_reales_pc()
    gpu = obtener_gpu_info()
    temp_gpu_base = gpu.get("temp") or 38.0
    temp_cpu_estimada = round(max(32.0, (temp_gpu_base * 0.78) + (cpu_pct * 0.34)), 1)

    return {
        "cpu": cpu_pct,
        "cpu_nombre": specs.get("cpu_nombre") or "AMD Ryzen 7 5700X",
        "placa_madre": specs.get("placa_madre") or "",
        "cpu_ghz": cpu_ghz,
        "nucleos": nucleos,
        "temp": temp_cpu_estimada,
        "ram": vm.percent,
        "ram_tipo": specs.get("ram_tipo", "DDR4"),
        "ram_mhz": specs.get("ram_mhz", 3200),
        "ram_slots": specs.get("ram_slots", 2),
        "ram_usada_gb": round(vm.used / (1024 ** 3), 1),
        "ram_total_gb": round(vm.total / (1024 ** 3), 1),
        "disco_pct": disco_c["pct"],
        "disco_libre_gb": disco_c["libre_gb"],
        "almacenamiento_total_gb": total_almac,
        "almacenamiento_libre_gb": libre_almac,
        "particiones": particiones,
        "discos_fisicos": specs.get("discos_fisicos", []),
        "disco_read_mbs": max(0.0, read_mbs),
        "disco_write_mbs": max(0.0, write_mbs),
        "disco_mbs": round(max(0.0, read_mbs + write_mbs), 1),
        "net_dl_mbps": max(0.0, dl_mbps),
        "net_ul_mbps": max(0.0, ul_mbps),
        "ping_ms": medir_ping_ms(),
        "procesos_total": len(psutil.pids()),
        "uptime": f"{horas}h {mins:02d}m {segs:02d}s",
        "gpu": gpu
    }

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
    return procs[:12]

def liberar_memoria_ram():
    try:
        psapi = ctypes.windll.psapi
        kernel32 = ctypes.windll.kernel32
        for p in psutil.process_iter(["pid"]):
            try:
                h = kernel32.OpenProcess(0x0100 | 0x0400, False, p.info["pid"])
                if h:
                    psapi.EmptyWorkingSet(h)
                    kernel32.CloseHandle(h)
            except Exception:
                continue
    except Exception:
        pass

def mover_mouse_relativo(dx: float, dy: float):
    ix, iy = int(round(dx)), int(round(dy))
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

def mover_cursor_absoluto(nx: float, ny: float):
    try:
        screen_w = user32.GetSystemMetrics(0)
        screen_h = user32.GetSystemMetrics(1)
        px = int(max(0, min(screen_w - 1, round(nx * screen_w))))
        py = int(max(0, min(screen_h - 1, round(ny * screen_h))))
        user32.SetCursorPos(px, py)
    except Exception:
        pass

def mover_y_clic_absoluto(nx: float, ny: float, accion_clic: str = "left"):
    try:
        screen_w = user32.GetSystemMetrics(0)
        screen_h = user32.GetSystemMetrics(1)
        px = int(max(0, min(screen_w - 1, round(nx * screen_w))))
        py = int(max(0, min(screen_h - 1, round(ny * screen_h))))
        user32.SetCursorPos(px, py)
        time.sleep(0.015)
        if accion_clic == "left":
            clic_mouse("left", False)
        elif accion_clic == "double":
            clic_mouse("left", True)
        elif accion_clic == "right":
            clic_mouse("right", False)
    except Exception:
        pass

def scroll_mouse(dy: int):
    user32.mouse_event(MOUSEEVENTF_WHEEL, 0, 0, int(dy), 0)

def pulsar_vk(vk: int):
    user32.keybd_event(vk, 0, 0, 0)
    user32.keybd_event(vk, 0, 2, 0)

def pulsar_combinacion(teclas: list):
    vks = [VK_MAP[t.lower()] for t in teclas if t.lower() in VK_MAP]
    for vk in vks:
        user32.keybd_event(vk, 0, 0, 0)
    time.sleep(0.025)
    for vk in reversed(vks):
        user32.keybd_event(vk, 0, 2, 0)

def capturar_pantalla_optimizada(calidad_modo: str = "fluido", dibujar_cursor: bool = True) -> dict:
    img = ImageGrab.grab()
    orig_w, orig_h = img.size
    if dibujar_cursor:
        try:
            pt = ctypes.wintypes.POINT()
            user32.GetCursorPos(ctypes.byref(pt))
            if 0 <= pt.x < orig_w and 0 <= pt.y < orig_h:
                draw = ImageDraw.Draw(img)
                r = max(6, int(orig_w * 0.005))
                draw.ellipse((pt.x - r, pt.y - r, pt.x + r, pt.y + r), outline="#38bdf8", width=3)
                draw.ellipse((pt.x - 2, pt.y - 2, pt.x + 2, pt.y + 2), fill="#eab308")
        except Exception:
            pass
    escala, jpg_q = (0.82, 76) if calidad_modo == "hd" else ((1.0, 85) if calidad_modo == "ultra" else (0.52, 48))
    if escala < 1.0:
        img = img.resize((int(orig_w * escala), int(orig_h * escala)))
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=jpg_q, optimize=True)
    return {"imagen": base64.b64encode(buf.getvalue()).decode("ascii"), "w": orig_w, "h": orig_h, "modo": calidad_modo}

def listar_archivos_carpeta(carpeta_key: str) -> list:
    base_map = {"desktop": Path.home() / "Desktop", "downloads": Path.home() / "Downloads", "documents": Path.home() / "Documents"}
    ruta = base_map.get(carpeta_key, Path.home() / "Downloads")
    items = []
    if ruta.exists():
        for entry in sorted(ruta.iterdir(), key=lambda x: (not x.is_dir(), x.name.lower()))[:20]:
            try:
                tam_kb = round(entry.stat().st_size / 1024, 1) if entry.is_file() else 0
                items.append({"nombre": entry.name, "es_dir": entry.is_dir(), "tam_kb": tam_kb, "ruta": str(entry)})
            except Exception:
                continue
    return items

async def ejecutar_accion_host(ws, accion: dict):
    global _ultima_url_abierta, _ultimo_ts_url
    tipo = accion.get("tipo", "")
    if tipo == "mouse_move":
        mover_mouse_relativo(float(accion.get("dx", 0)), float(accion.get("dy", 0)))
    elif tipo == "mouse_click":
        clic_mouse(accion.get("button", "left"), bool(accion.get("double", False)))
    elif tipo == "mouse_scroll":
        scroll_mouse(int(accion.get("dy", 0)))
    elif tipo == "touch_screen_move":
        await asyncio.to_thread(mover_cursor_absoluto, float(accion.get("nx", 0.5)), float(accion.get("ny", 0.5)))
        if accion.get("frame"):
            paquete = await asyncio.to_thread(capturar_pantalla_optimizada, accion.get("calidad", "fluido"), True)
            await ws.send(json.dumps({"tipo": "pantalla_frame", **paquete}))
    elif tipo == "touch_screen_tap":
        await asyncio.to_thread(mover_y_clic_absoluto, float(accion.get("nx", 0.5)), float(accion.get("ny", 0.5)), str(accion.get("clic", "left")))
        await asyncio.sleep(0.08)
        paquete = await asyncio.to_thread(capturar_pantalla_optimizada, accion.get("calidad", "fluido"), True)
        await ws.send(json.dumps({"tipo": "pantalla_frame", **paquete}))
    elif tipo == "touch_screen_scroll":
        await asyncio.to_thread(mover_y_clic_absoluto, float(accion.get("nx", 0.5)), float(accion.get("ny", 0.5)), "move_only")
        await asyncio.to_thread(scroll_mouse, int(accion.get("dy", -240)))
        await asyncio.sleep(0.06)
        paquete = await asyncio.to_thread(capturar_pantalla_optimizada, accion.get("calidad", "fluido"), True)
        await ws.send(json.dumps({"tipo": "pantalla_frame", **paquete}))
    elif tipo in ("solicitar_pantalla_v2", "solicitar_pantalla"):
        calidad = str(accion.get("calidad", "hd" if accion.get("hd") else "fluido"))
        paquete = await asyncio.to_thread(capturar_pantalla_optimizada, calidad, True)
        await ws.send(json.dumps({"tipo": "pantalla_frame", **paquete}))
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
    elif tipo == "show_desktop":
        pulsar_combinacion(["win", "d"])
    elif tipo == "alt_tab":
        pulsar_combinacion(["alt", "tab"])
    elif tipo == "lock_pc":
        try:
            user32.LockWorkStation()
        except Exception:
            pass
    elif tipo == "clipboard_set":
        texto_clip = str(accion.get("texto", ""))
        if texto_clip:
            try:
                pyperclip.copy(texto_clip)
            except Exception:
                pass
    elif tipo == "clipboard_get":
        try:
            actual = pyperclip.paste() or ""
        except Exception:
            actual = ""
        await ws.send(json.dumps({"tipo": "clipboard_pc", "texto": actual}))
    elif tipo == "audio_control":
        cmd = accion.get("cmd", "")
        if cmd == "vol_up":
            for _ in range(3): pulsar_vk(VK_VOLUME_UP)
        elif cmd == "vol_down":
            for _ in range(3): pulsar_vk(VK_VOLUME_DOWN)
        elif cmd == "mute": pulsar_vk(VK_VOLUME_MUTE)
        elif cmd == "play_pause": pulsar_vk(VK_MEDIA_PLAY_PAUSE)
        elif cmd == "next": pulsar_vk(VK_MEDIA_NEXT_TRACK)
        elif cmd == "prev": pulsar_vk(VK_MEDIA_PREV_TRACK)
    elif tipo == "abrir_url_pc":
        url = (accion.get("url", "") or "").strip()
        categoria = (accion.get("categoria", "auto") or "auto").strip()
        clave_dedup = f"{categoria}:{url}"
        ahora_u = time.time()
        if url and (clave_dedup != _ultima_url_abierta or (ahora_u - _ultimo_ts_url) > 2.5):
            _ultima_url_abierta = clave_dedup
            _ultimo_ts_url = ahora_u
            print(f"[ACCESO REMOTO] [{categoria.upper()}] Abriendo en PC: {url}")
            await asyncio.to_thread(abrir_enlace_seguro, url, categoria)
    elif tipo == "lanzar_app":
        app_id = accion.get("app", "")
        categoria = accion.get("categoria", "desktop")
        await asyncio.to_thread(abrir_enlace_seguro, app_id, categoria)
    elif tipo in ("liberar_ram", "gaming_booster"):
        await asyncio.to_thread(liberar_memoria_ram)
        datos = await asyncio.to_thread(obtener_telemetria_rapida)
        await ws.send(json.dumps({"tipo": "telemetria_pc", **datos}))
    elif tipo == "listar_archivos":
        lista = await asyncio.to_thread(listar_archivos_carpeta, accion.get("carpeta", "downloads"))
        await ws.send(json.dumps({"tipo": "lista_archivos", "archivos": lista}))
    elif tipo == "abrir_archivo_pc":
        ruta = accion.get("ruta", "")
        if ruta and os.path.exists(ruta):
            os.startfile(ruta)
    elif tipo == "solicitar_telemetria":
        datos = await asyncio.to_thread(obtener_telemetria_rapida)
        await ws.send(json.dumps({"tipo": "telemetria_pc", **datos}))
    elif tipo == "solicitar_procesos":
        lista = await asyncio.to_thread(obtener_top_procesos)
        await ws.send(json.dumps({"tipo": "lista_procesos", "procesos": lista}))
    elif tipo == "matar_proceso":
        pid = int(accion.get("pid", 0))
        if pid > 0:
            try:
                psutil.Process(pid).terminate()
            except Exception:
                pass
            lista = await asyncio.to_thread(obtener_top_procesos)
            await ws.send(json.dumps({"tipo": "lista_procesos", "procesos": lista}))

async def stream_telemetria(ws):
    tick = 0
    psutil.cpu_percent(interval=None)
    while True:
        try:
            datos = await asyncio.to_thread(obtener_telemetria_rapida)
            await ws.send(json.dumps({"tipo": "telemetria_pc", **datos}))
            if tick % 8 == 0:
                procs = await asyncio.to_thread(obtener_top_procesos)
                await ws.send(json.dumps({"tipo": "lista_procesos", "procesos": procs}))
            tick += 1
            await asyncio.sleep(0.35)
        except Exception:
            break

async def bucle_puente():
    print("Puente Win32 H.A.R.V.I.S. iniciando...")
    while True:
        try:
            async with websockets.connect(WS_URL, max_size=15_000_000, ping_interval=15) as ws:
                print("CONECTADO A H.A.R.V.I.S. (/ws/remoto)")
                await ws.send(json.dumps({"tipo": "host_online", "plataforma": "Windows"}))
                tarea = asyncio.create_task(stream_telemetria(ws))
                try:
                    async for raw in ws:
                        msg = json.loads(raw)
                        if msg.get("tipo") == "ejecutar_en_host":
                            await ejecutar_accion_host(ws, msg.get("accion", {}))
                finally:
                    tarea.cancel()
        except Exception as e:
            print(f"Reconectando puente en 1.5s... ({e})")
            await asyncio.sleep(1.5)

if __name__ == "__main__":
    asyncio.run(bucle_puente())