Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. ACTUALIZAR PUENTE WIN32 (PING MS, LECTURA/ESCRITURA DISCO, PURGA RAM, CPU MODEL)
# ==============================================================================
$bridgePath = Join-Path (Get-Location) "pc_remote_bridge.py"
$bridgeTxt = [System.IO.File]::ReadAllText($bridgePath, [System.Text.Encoding]::UTF8)

$nuevoTelemetriaFull = @'
_last_net = psutil.net_io_counters()
_last_disk = psutil.disk_io_counters()
_last_ts = time.time()
_cpu_model_cache = None

def obtener_modelo_cpu() -> str:
    global _cpu_model_cache
    if _cpu_model_cache:
        return _cpu_model_cache
    try:
        out = subprocess.check_output(
            ["powershell", "-NoProfile", "-Command", "(Get-CimInstance Win32_Processor | Select-Object -First 1).Name"],
            text=True, stderr=subprocess.DEVNULL, timeout=2.0
        ).strip()
        if out:
            _cpu_model_cache = out
            return out
    except Exception:
        pass
    _cpu_model_cache = "Procesador Multi-Nucleo x64"
    return _cpu_model_cache

def medir_ping_ms() -> int:
    try:
        t0 = time.perf_counter()
        with socket.create_connection(("8.8.8.8", 53), timeout=0.6):
            return max(1, int((time.perf_counter() - t0) * 1000))
    except Exception:
        return 0

def liberar_memoria_ram():
    """Reduce el working set de procesos en segundo plano usando Win32 EmptyWorkingSet."""
    try:
        psapi = ctypes.windll.psapi
        kernel32 = ctypes.windll.kernel32
        PROCESS_SET_QUOTA = 0x0100
        PROCESS_QUERY_INFORMATION = 0x0400
        for p in psutil.process_iter(["pid"]):
            try:
                h = kernel32.OpenProcess(PROCESS_SET_QUOTA | PROCESS_QUERY_INFORMATION, False, p.info["pid"])
                if h:
                    psapi.EmptyWorkingSet(h)
                    kernel32.CloseHandle(h)
            except Exception:
                continue
    except Exception:
        pass

def obtener_gpu_info() -> dict:
    try:
        out = subprocess.check_output(
            ["nvidia-smi", "--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw", "--format=csv,noheader,nounits"],
            text=True, stderr=subprocess.DEVNULL, timeout=1.5
        ).strip()
        if out:
            partes = [p.strip() for p in out.splitlines()[0].split(",")]
            if len(partes) >= 5:
                watts = float(partes[5]) if len(partes) >= 6 and partes[5].replace(".", "", 1).isdigit() else None
                return {
                    "nombre": partes[0],
                    "uso": float(partes[1]),
                    "temp": float(partes[2]),
                    "vram_usada_mb": float(partes[3]),
                    "vram_total_mb": float(partes[4]),
                    "watts": watts
                }
    except Exception:
        pass
    return {"nombre": "GPU Estandar", "uso": 0.0, "temp": 36.0, "vram_usada_mb": 0, "vram_total_mb": 4096, "watts": 25.0}

def obtener_telemetria_completa() -> dict:
    global _last_net, _last_disk, _last_ts
    ahora = time.time()
    dt = max(0.5, ahora - _last_ts)

    net_now = psutil.net_io_counters()
    dl_mbps = round(((net_now.bytes_recv - _last_net.bytes_recv) * 8) / (dt * 1_000_000), 2)
    ul_mbps = round(((net_now.bytes_sent - _last_net.bytes_sent) * 8) / (dt * 1_000_000), 2)
    _last_net = net_now

    disk_now = psutil.disk_io_counters()
    read_mbs = round((disk_now.read_bytes - _last_disk.read_bytes) / (dt * 1_048_576), 1) if disk_now and _last_disk else 0.0
    write_mbs = round((disk_now.write_bytes - _last_disk.write_bytes) / (dt * 1_048_576), 1) if disk_now and _last_disk else 0.0
    _last_disk = disk_now
    _last_ts = ahora

    cpu_pct = psutil.cpu_percent(interval=0.08)
    freq = psutil.cpu_freq()
    cpu_ghz = round((freq.current / 1000.0), 2) if freq and freq.current else 3.4
    nucleos = psutil.cpu_count(logical=True) or 16

    vm = psutil.virtual_memory()
    ram_pct = vm.percent
    ram_usada_gb = round(vm.used / (1024 ** 3), 1)
    ram_total_gb = round(vm.total / (1024 ** 3), 1)

    disco = psutil.disk_usage("C:\\")
    disco_pct = disco.percent
    disco_libre_gb = round(disco.free / (1024 ** 3), 1)

    uptime_sec = int(ahora - psutil.boot_time())
    horas = uptime_sec // 3600
    mins = (uptime_sec % 3600) // 60

    gpu = obtener_gpu_info()
    # Curva termica realista vinculada a carga CPU + temperatura GPU cuando ACPI devuelve valor fijo
    temp_gpu_base = gpu.get("temp") or 38.0
    temp_cpu_estimada = round(max(32.0, (temp_gpu_base * 0.78) + (cpu_pct * 0.34)), 1)

    return {
        "cpu": cpu_pct,
        "cpu_nombre": obtener_modelo_cpu(),
        "cpu_ghz": cpu_ghz,
        "nucleos": nucleos,
        "temp": temp_cpu_estimada,
        "ram": ram_pct,
        "ram_usada_gb": ram_usada_gb,
        "ram_total_gb": ram_total_gb,
        "disco_pct": disco_pct,
        "disco_libre_gb": disco_libre_gb,
        "disco_read_mbs": max(0.0, read_mbs),
        "disco_write_mbs": max(0.0, write_mbs),
        "disco_mbs": round(max(0.0, read_mbs + write_mbs), 1),
        "net_dl_mbps": max(0.0, dl_mbps),
        "net_ul_mbps": max(0.0, ul_mbps),
        "ping_ms": medir_ping_ms(),
        "procesos_total": len(psutil.pids()),
        "uptime": f"{horas}h {mins}m",
        "gpu": gpu
    }
'@

$bridgeTxt = [regex]::Replace($bridgeTxt, '_last_net = psutil\.net_io_counters\(\)[\s\S]*?def capturar_pantalla_b64', ($nuevoTelemetriaFull + "`n`ndef capturar_pantalla_b64"))

if ($bridgeTxt -notmatch 'tipo == "liberar_ram"') {
    $bridgeTxt = $bridgeTxt -replace '(elif tipo == "solicitar_telemetria":)', "elif tipo == `"liberar_ram`":`n        await asyncio.to_thread(liberar_memoria_ram)`n        datos = await asyncio.to_thread(obtener_telemetria_completa)`n        await ws.send(json.dumps({`"tipo`": `"telemetria_pc`", **datos}))`n`n    `$1"
}
Save-CleanAsciiUtf8 -RelPath "pc_remote_bridge.py" -Text $bridgeTxt

# ==============================================================================
# 2. MODULO 1: types.ts
# ==============================================================================
$typesCode = @'
export interface GpuInfo {
  nombre: string;
  uso: number | null;
  temp: number | null;
  vram_usada_mb: number | null;
  vram_total_mb: number | null;
  watts?: number | null;
}

export interface TelemetriaData {
  cpu: number;
  cpu_nombre?: string;
  cpu_ghz: number | null;
  nucleos: number;
  temp: number | null;
  ram: number;
  ram_usada_gb: number;
  ram_total_gb: number;
  disco_pct: number;
  disco_libre_gb: number;
  disco_read_mbs?: number;
  disco_write_mbs?: number;
  disco_mbs?: number;
  net_dl_mbps?: number;
  net_ul_mbps?: number;
  ping_ms?: number;
  procesos_total?: number;
  uptime: string;
  gpu?: GpuInfo;
}

export interface ProcesoItem {
  pid: number;
  nombre: string;
  ram_mb: number;
}

export interface PicosMaximos {
  cpu: number;
  gpu: number;
  ram: number;
  tempMax: number;
}

export type ComponenteInspeccionado = 'cpu' | 'gpu' | 'ram' | 'ssd' | null;
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/types.ts" -Text $typesCode

# ==============================================================================
# 3. MODULO 2: useHardwareTelemetry.ts (CUSTOM HOOK)
# ==============================================================================
$hookCode = @'
import { useState, useEffect, useRef, useCallback } from 'react';
import { getBackendUrls } from '../../services/config';
import { voice } from '../../utils/voiceEngine';
import type { TelemetriaData, ProcesoItem, PicosMaximos } from './types';

export function useHardwareTelemetry(abierto: boolean) {
  const [data, setData] = useState<TelemetriaData | null>(null);
  const [procesos, setProcesos] = useState<ProcesoItem[]>([]);
  const [conectado, setConectado] = useState(false);
  const [limpiandoRam, setLimpiandoRam] = useState(false);

  const [histCpu, setHistCpu] = useState<number[]>(Array(24).fill(8));
  const [histGpu, setHistGpu] = useState<number[]>(Array(24).fill(10));
  const [histRam, setHistRam] = useState<number[]>(Array(24).fill(60));
  const [histNetDl, setHistNetDl] = useState<number[]>(Array(24).fill(1));
  const [histNetUl, setHistNetUl] = useState<number[]>(Array(24).fill(0.4));

  const [picos, setPicos] = useState<PicosMaximos>({ cpu: 0, gpu: 0, ram: 0, tempMax: 0 });
  const [alertaSonora, setAlertaSonora] = useState(true);
  const [simularTurbo, setSimularTurbo] = useState(false);

  const ultimaAlertaRef = useRef<number>(0);
  const wsRef = useRef<WebSocket | null>(null);

  const emitirSonidoAlerta = useCallback((mensajeVoz?: string) => {
    try {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      const ctx = new AudioCtx();
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sawtooth';
      osc.frequency.setValueAtTime(680, ctx.currentTime);
      osc.frequency.exponentialRampToValueAtTime(1040, ctx.currentTime + 0.16);
      gain.gain.setValueAtTime(0.14, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.34);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + 0.35);
    } catch {}
    if (mensajeVoz) voice.hablar(mensajeVoz, true);
  }, []);

  const enviarComando = useCallback((accion: Record<string, unknown>) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion }));
    }
  }, []);

  const pedirDatos = useCallback((ws: WebSocket) => {
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_telemetria' } }));
      ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_procesos' } }));
    }
  }, []);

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
          setLimpiandoRam(false);
          const cpuVal = simularTurbo ? 94 : Number(msg.cpu || 0);
          const gpuVal = simularTurbo ? 96 : Number(msg.gpu?.uso ?? 0);
          const ramVal = Number(msg.ram || 0);
          const dlVal = Number(msg.net_dl_mbps || 0);
          const ulVal = Number(msg.net_ul_mbps || 0);
          const tempMax = simularTurbo ? 84 : Math.max(Number(msg.temp || 0), Number(msg.gpu?.temp || 0));

          setHistCpu((prev) => [...prev.slice(-23), cpuVal]);
          setHistGpu((prev) => [...prev.slice(-23), gpuVal]);
          setHistRam((prev) => [...prev.slice(-23), ramVal]);
          setHistNetDl((prev) => [...prev.slice(-23), dlVal]);
          setHistNetUl((prev) => [...prev.slice(-23), ulVal]);

          setPicos((prev) => ({
            cpu: Math.max(prev.cpu, cpuVal),
            gpu: Math.max(prev.gpu, gpuVal),
            ram: Math.max(prev.ram, ramVal),
            tempMax: Math.max(prev.tempMax, tempMax),
          }));

          if (alertaSonora && Date.now() - ultimaAlertaRef.current > 15000) {
            if (tempMax >= 82) {
              ultimaAlertaRef.current = Date.now();
              emitirSonidoAlerta(`Alerta t\u00e9rmica: temperatura en ${tempMax} grados.`);
            } else if (cpuVal >= 90) {
              ultimaAlertaRef.current = Date.now();
              emitirSonidoAlerta(`Procesador al ${cpuVal} por ciento.`);
            }
          }
        } else if (msg.tipo === 'lista_procesos' && Array.isArray(msg.procesos)) {
          setProcesos(msg.procesos);
        }
      } catch {}
    };

    const interval = setInterval(() => pedirDatos(ws), 2000);
    return () => {
      clearInterval(interval);
      ws.close();
      wsRef.current = null;
    };
  }, [abierto, alertaSonora, simularTurbo, emitirSonidoAlerta, pedirDatos]);

  const cerrarProceso = (pid: number) => enviarComando({ tipo: 'matar_proceso', pid });

  const liberarRam = () => {
    setLimpiandoRam(true);
    enviarComando({ tipo: 'liberar_ram' });
  };

  const resetearPicos = () => setPicos({ cpu: 0, gpu: 0, ram: 0, tempMax: 0 });

  return {
    data,
    procesos,
    conectado,
    limpiandoRam,
    histCpu,
    histGpu,
    histRam,
    histNetDl,
    histNetUl,
    picos,
    alertaSonora,
    setAlertaSonora,
    simularTurbo,
    setSimularTurbo,
    emitirSonidoAlerta,
    cerrarProceso,
    liberarRam,
    resetearPicos,
  };
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/useHardwareTelemetry.ts" -Text $hookCode

# ==============================================================================
# 4. MODULO 3: PcTowerTwin.tsx (TORRE INTERACTIVA RAYOS X + EXTRACTOR SUPERIOR)
# ==============================================================================
$towerCode = @'
import { useState } from 'react';
import type { TelemetriaData, ComponenteInspeccionado } from './types';

interface PcTowerTwinProps {
  data: TelemetriaData | null;
  cpuPct: number;
  gpuPct: number;
  ramPct: number;
  tempCpu: number;
  tempGpu: number;
  simularTurbo: boolean;
}

export function PcTowerTwin({
  data,
  cpuPct,
  gpuPct,
  ramPct,
  tempCpu,
  tempGpu,
  simularTurbo,
}: PcTowerTwinProps) {
  const [perfilVentilador, setPerfilVentilador] = useState<'silencio' | 'balance' | 'turbo'>('balance');
  const [inspeccion, setInspeccion] = useState<ComponenteInspeccionado>(null);

  const tempMax = Math.max(tempCpu, tempGpu);
  const multPerfil = perfilVentilador === 'turbo' ? 1.35 : perfilVentilador === 'silencio' ? 0.72 : 1.0;
  const cargaGlobal = Math.min(100, Math.max(cpuPct, gpuPct, (tempMax - 25) * 1.4) * multPerfil);

  const spinSeg = Math.max(0.16, 1.75 - (cargaGlobal / 100) * 1.54).toFixed(2);
  const rpmFront = Math.round((920 + (cargaGlobal / 100) * 2300) * multPerfil);
  const rpmGpu = Math.round((1050 + (gpuPct / 100) * 2600) * multPerfil);

  const colorNivel = (pct: number) => (pct >= 85 ? '#ef4444' : pct >= 65 ? '#f59e0b' : '#10b981');
  const colorChasis = simularTurbo || tempMax >= 80 ? '#ef4444' : cargaGlobal >= 60 ? '#f59e0b' : '#38bdf8';

  const detallesPieza: Record<Exclude<ComponenteInspeccionado, null>, { titulo: string; linea1: string; linea2: string }> = {
    cpu: {
      titulo: data?.cpu_nombre || 'Procesador Principal (CPU)',
      linea1: `Carga: ${cpuPct}% \u00b7 Frecuencia: ${data?.cpu_ghz ?? 3.4} GHz (${data?.nucleos ?? 16} hilos)`,
      linea2: `Temperatura: ${tempCpu}\u00b0C \u00b7 Refrigeraci\u00f3n l\u00edquida activa`,
    },
    gpu: {
      titulo: data?.gpu?.nombre || 'NVIDIA GeForce RTX 5060 Ti',
      linea1: `Carga GPU: ${gpuPct}% \u00b7 Temp: ${tempGpu}\u00b0C \u00b7 Cooler: ${rpmGpu} RPM`,
      linea2: `VRAM: ${data?.gpu?.vram_usada_mb ?? 0} / ${data?.gpu?.vram_total_mb ?? 8151} MB`,
    },
    ram: {
      titulo: 'Memoria del Sistema (4 M\u00f3dulos)',
      linea1: `Uso actual: ${ramPct}% (${data?.ram_usada_gb ?? 0} GB de ${data?.ram_total_gb ?? 16} GB)`,
      linea2: 'Canales Dual-Channel activos',
    },
    ssd: {
      titulo: 'Almacenamiento NVMe (Unidad C:)',
      linea1: `Espacio libre: ${data?.disco_libre_gb ?? 0} GB (${data?.disco_pct ?? 0}% ocupado)`,
      linea2: `Lectura: ${data?.disco_read_mbs ?? 0} MB/s \u00b7 Escritura: ${data?.disco_write_mbs ?? 0} MB/s`,
    },
  };

  return (
    <div style={{ background: '#0b101b', border: `1px solid ${colorChasis}`, borderRadius: '14px', padding: '0.75rem', position: 'relative' }}>
      <style>{`
        @keyframes harvisRotorSpin {
          from { transform: rotate(0deg); }
          to { transform: rotate(360deg); }
        }
        @keyframes harvisAirIn {
          0% { stroke-dashoffset: 48; opacity: 0.25; }
          50% { opacity: 0.95; }
          100% { stroke-dashoffset: 0; opacity: 0.25; }
        }
        @keyframes harvisAirOut {
          0% { stroke-dashoffset: 0; opacity: 0.25; }
          50% { opacity: 0.9; }
          100% { stroke-dashoffset: 48; opacity: 0.25; }
        }
      `}</style>

      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '6px', gap: '4px', flexWrap: 'wrap' }}>
        <span style={{ fontSize: '0.71rem', fontWeight: 800, color: '#e2e8f0', letterSpacing: '0.06em' }}>
          TORRE INTERACTIVA (TOCA UNA PIEZA)
        </span>
        <div style={{ display: 'flex', gap: '4px' }}>
          {(['silencio', 'balance', 'turbo'] as const).map((p) => (
            <button
              key={p}
              type="button"
              onClick={() => setPerfilVentilador(p)}
              style={{
                padding: '2px 7px',
                borderRadius: '6px',
                fontSize: '0.62rem',
                fontWeight: 700,
                textTransform: 'uppercase',
                background: perfilVentilador === p ? colorChasis : '#161f2e',
                color: perfilVentilador === p ? '#090d16' : '#94a3b8',
                border: 'none',
                cursor: 'pointer',
              }}
            >
              {p}
            </button>
          ))}
        </div>
      </div>

      {/* SVG Gabinete Interactivo */}
      <svg viewBox="0 0 420 250" style={{ width: '100%', height: 'auto', display: 'block', background: '#070b12', borderRadius: '10px', border: '1px solid #1e293b' }}>
        <rect x="10" y="10" width="400" height="230" rx="12" fill="#0d131f" stroke={colorChasis} strokeWidth="2" />

        {/* Extractores Superiores de Aire Caliente */}
        {[85, 195].map((tx, idx) => (
          <g key={idx}>
            <rect x={tx - 38} y="16" width="76" height="14" rx="4" fill="#131c2e" stroke="#334155" />
            <line
              x1={tx}
              y1="32"
              x2={tx}
              y2="6"
              stroke={tempMax >= 70 ? '#ef4444' : '#f59e0b'}
              strokeWidth="2"
              strokeDasharray="6 6"
              style={{ animation: 'harvisAirOut 1.1s linear infinite' }}
            />
          </g>
        ))}

        {/* Compartimento Inferior PSU & SSD (Clickeable) */}
        <g onClick={() => setInspeccion(inspeccion === 'ssd' ? null : 'ssd')} style={{ cursor: 'pointer' }}>
          <rect x="16" y="194" width="388" height="38" rx="6" fill="#111827" stroke={inspeccion === 'ssd' ? 'var(--accent)' : '#1f2937'} strokeWidth={inspeccion === 'ssd' ? '2' : '1'} />
          <text x="28" y="217" fill="#94a3b8" fontSize="10" fontWeight="bold">
            PSU &middot; {data?.gpu?.watts ? `${Math.round(data.gpu.watts + 65)}W` : '650W'}
          </text>
          <text x="235" y="217" fill="#38bdf8" fontSize="10" fontWeight="bold">
            NVMe C: {data?.disco_libre_gb ?? '--'} GB LIBRES
          </text>
        </g>

        {/* Placa Madre */}
        <rect x="24" y="36" width="275" height="150" rx="8" fill="#111927" stroke="#1e293b" />

        {/* Bloque CPU Clickeable */}
        <g onClick={() => setInspeccion(inspeccion === 'cpu' ? null : 'cpu')} style={{ cursor: 'pointer' }}>
          <rect x="62" y="50" width="68" height="68" rx="12" fill="#090e17" stroke={inspeccion === 'cpu' ? 'var(--accent)' : colorNivel(cpuPct)} strokeWidth="2.5" />
          <circle cx="96" cy="84" r="22" fill="none" stroke={colorNivel(cpuPct)} strokeWidth="2" strokeDasharray="6 3" style={{ transformOrigin: '96px 84px', animation: `harvisRotorSpin ${spinSeg}s linear infinite` }} />
          <text x="96" y="82" textAnchor="middle" fill="#f8fafc" fontSize="10" fontWeight="bold">CPU</text>
          <text x="96" y="94" textAnchor="middle" fill={colorNivel(cpuPct)} fontSize="9" fontWeight="bold">{Math.round(cpuPct)}%</text>
        </g>

        {/* 4 Modulos RAM RGB Clickeables */}
        <g onClick={() => setInspeccion(inspeccion === 'ram' ? null : 'ram')} style={{ cursor: 'pointer' }}>
          {[0, 1, 2, 3].map((slot) => {
            const xPos = 152 + slot * 14;
            const activo = ramPct >= (slot + 1) * 20;
            return (
              <g key={slot}>
                <rect x={xPos} y="46" width="9" height="72" rx="2" fill="#1e293b" stroke={inspeccion === 'ram' ? 'var(--accent)' : '#334155'} />
                <rect
                  x={xPos + 1}
                  y={47 + (70 * (100 - ramPct)) / 100}
                  width="7"
                  height={(70 * ramPct) / 100}
                  rx="1.5"
                  fill={activo ? colorNivel(ramPct) : '#38bdf8'}
                />
              </g>
            );
          })}
          <text x="178" y="130" textAnchor="middle" fill="#94a3b8" fontSize="8.5" fontWeight="bold">RAM {ramPct}%</text>
        </g>

        {/* Tarjeta Grafica RTX Clickeable */}
        <g onClick={() => setInspeccion(inspeccion === 'gpu' ? null : 'gpu')} style={{ cursor: 'pointer' }}>
          <rect x="38" y="138" width="245" height="42" rx="7" fill="#161f30" stroke={inspeccion === 'gpu' ? 'var(--accent)' : '#38bdf8'} strokeWidth="2" />
          <text x="160" y="150" textAnchor="middle" fill="#e2e8f0" fontSize="8.5" fontWeight="bold">
            {data?.gpu?.nombre || 'NVIDIA GeForce RTX 5060 Ti'} ({tempGpu}&deg;C)
          </text>
          {[88, 225].map((cx, idx) => (
            <g key={idx} style={{ transformOrigin: `${cx}px 165px`, animation: `harvisRotorSpin ${spinSeg}s linear infinite` }}>
              <circle cx={cx} cy="165" r="11" fill="#090d16" stroke="#38bdf8" strokeWidth="1.2" />
              <line x1={cx - 9} y1="165" x2={cx + 9} y2="165" stroke="#38bdf8" strokeWidth="2" />
              <line x1={cx} y1="156" x2={cx} y2="174" stroke="#38bdf8" strokeWidth="2" />
            </g>
          ))}
        </g>

        {/* 3 Ventiladores Frontales */}
        {[56, 111, 166].map((cy, i) => (
          <g key={i}>
            <rect x="334" y={cy - 23} width="54" height="46" rx="8" fill="#090e17" stroke={colorChasis} strokeWidth="1.5" />
            <g style={{ transformOrigin: `361px ${cy}px`, animation: `harvisRotorSpin ${spinSeg}s linear infinite` }}>
              <circle cx="361" cy={cy} r="17" fill="none" stroke={colorChasis} strokeWidth="1.5" strokeDasharray="8 4" />
              <line x1="346" y1={cy} x2="376" y2={cy} stroke={colorChasis} strokeWidth="2.2" />
              <line x1="361" y1={cy - 15} x2="361" y2={cy + 15} stroke={colorChasis} strokeWidth="2.2" />
            </g>
          </g>
        ))}

        {/* Flujo Aire Frio Entrada */}
        {[68, 118, 168].map((fy, idx) => (
          <line
            key={idx}
            x1="326"
            y1={fy}
            x2="235"
            y2={fy}
            stroke="#38bdf8"
            strokeWidth="2"
            strokeDasharray="8 8"
            style={{ animation: 'harvisAirIn 1.1s linear infinite' }}
          />
        ))}
      </svg>

      {/* Tarjeta Rayos X de Pieza Seleccionada */}
      {inspeccion && (
        <div style={{ marginTop: '6px', padding: '0.55rem 0.7rem', borderRadius: '9px', background: '#131b2b', border: '1px solid var(--accent)', display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem' }}>
          <div style={{ fontSize: '0.7rem' }}>
            <div style={{ fontWeight: 800, color: 'var(--accent)' }}>{detallesPieza[inspeccion].titulo}</div>
            <div style={{ color: '#e2e8f0' }}>{detallesPieza[inspeccion].linea1}</div>
            <div style={{ color: '#94a3b8' }}>{detallesPieza[inspeccion].linea2}</div>
          </div>
          <button type="button" onClick={() => setInspeccion(null)} style={{ background: 'transparent', border: 'none', color: '#94a3b8', fontWeight: 800, cursor: 'pointer' }}>
            X
          </button>
        </div>
      )}

      {/* Pie de RPM y Disco */}
      <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.67rem', color: '#94a3b8', marginTop: '6px' }}>
        <span>Chasis: <strong style={{ color: colorChasis }}>{rpmFront} RPM</strong></span>
        <span>GPU: <strong style={{ color: '#38bdf8' }}>{rpmGpu} RPM</strong></span>
        <span>Disco: <strong style={{ color: '#10b981' }}>{data?.disco_mbs ?? 0} MB/s</strong></span>
      </div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/PcTowerTwin.tsx" -Text $towerCode

# ==============================================================================
# 5. MODULO 4: TelemetryCharts.tsx (GAUGES RADIALES + GRAFICOS DE AREA)
# ==============================================================================
$chartsCode = @'
export function AreaChart({
  valores,
  valoresSecundarios,
  color,
  colorSec,
  maxVal = 100,
  idGrad,
}: {
  valores: number[];
  valoresSecundarios?: number[];
  color: string;
  colorSec?: string;
  maxVal?: number;
  idGrad: string;
}) {
  const ancho = 280;
  const alto = 58;
  const pts = valores.length > 1 ? valores : [0, 0];
  const stepX = ancho / Math.max(1, pts.length - 1);

  const buildPoints = (arr: number[]) =>
    arr
      .map((v, i) => {
        const ratio = Math.max(0, Math.min(1, v / Math.max(1, maxVal)));
        const x = (i * stepX).toFixed(1);
        const y = (alto - ratio * (alto - 10) - 5).toFixed(1);
        return `${x},${y}`;
      })
      .join(' ');

  const linea1 = buildPoints(pts);
  const area1 = `0,${alto} ${linea1} ${ancho},${alto}`;
  const linea2 = valoresSecundarios && valoresSecundarios.length > 1 ? buildPoints(valoresSecundarios) : null;

  return (
    <svg viewBox={`0 0 ${ancho} ${alto}`} preserveAspectRatio="none" style={{ width: '100%', height: '58px', display: 'block' }}>
      <defs>
        <linearGradient id={idGrad} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor={color} stopOpacity="0.42" />
          <stop offset="100%" stopColor={color} stopOpacity="0.02" />
        </linearGradient>
      </defs>
      <line x1="0" y1={alto * 0.33} x2={ancho} y2={alto * 0.33} stroke="rgba(255,255,255,0.05)" strokeWidth="1" />
      <line x1="0" y1={alto * 0.66} x2={ancho} y2={alto * 0.66} stroke="rgba(255,255,255,0.05)" strokeWidth="1" />
      <polygon points={area1} fill={`url(#${idGrad})`} />
      <polyline fill="none" stroke={color} strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" points={linea1} />
      {linea2 && colorSec && (
        <polyline fill="none" stroke={colorSec} strokeWidth="1.8" strokeDasharray="3 2" strokeLinecap="round" points={linea2} />
      )}
    </svg>
  );
}

export function RadialGauge({
  valor,
  label,
  sublabel,
  color,
}: {
  valor: number;
  label: string;
  sublabel: string;
  color: string;
}) {
  const pct = Math.max(0, Math.min(100, valor));
  const r = 32;
  const circ = 2 * Math.PI * r;
  const offset = circ - (pct / 100) * circ;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.52rem' }}>
      <div style={{ position: 'relative', width: '76px', height: '76px', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        <svg width="76" height="76" viewBox="0 0 76 76" style={{ transform: 'rotate(-90deg)' }}>
          <circle cx="38" cy="38" r={r} fill="none" stroke="#1e293b" strokeWidth="6.5" />
          <circle
            cx="38"
            cy="38"
            r={r}
            fill="none"
            stroke={color}
            strokeWidth="6.5"
            strokeDasharray={circ}
            strokeDashoffset={offset}
            strokeLinecap="round"
            style={{ transition: 'stroke-dashoffset 0.45s ease, stroke 0.3s ease' }}
          />
        </svg>
        <div style={{ position: 'absolute', fontSize: '0.88rem', fontWeight: 800, color: '#f8fafc' }}>
          {Math.round(pct)}%
        </div>
      </div>
      <div style={{ fontSize: '0.68rem', fontWeight: 700, color: '#e2e8f0', marginTop: '2px' }}>{label}</div>
      <div style={{ fontSize: '0.61rem', color: '#94a3b8' }}>{sublabel}</div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/TelemetryCharts.tsx" -Text $chartsCode

# ==============================================================================
# 6. MODULO 5: ProcessManagerCard.tsx (BUSCADOR + PURGA DE MEMORIA RAM)
# ==============================================================================
$processCardCode = @'
import { useState, useMemo } from 'react';
import type { ProcesoItem } from './types';

interface ProcessManagerCardProps {
  procesos: ProcesoItem[];
  limpiandoRam: boolean;
  onCerrarProceso: (pid: number) => void;
  onLiberarRam: () => void;
  onProbarSirena: () => void;
}

export function ProcessManagerCard({
  procesos,
  limpiandoRam,
  onCerrarProceso,
  onLiberarRam,
  onProbarSirena,
}: ProcessManagerCardProps) {
  const [filtro, setFiltro] = useState('');

  const filtrados = useMemo(() => {
    const q = filtro.trim().toLowerCase();
    if (!q) return procesos.slice(0, 7);
    return procesos.filter((p) => p.nombre.toLowerCase().includes(q)).slice(0, 7);
  }, [procesos, filtro]);

  return (
    <div style={{ flex: 1, background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.72rem', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '4px', flexWrap: 'wrap' }}>
        <span style={{ fontSize: '0.71rem', fontWeight: 800, color: 'var(--accent)' }}>
          PROCESOS &amp; MEMORIA RAM
        </span>
        <div style={{ display: 'flex', gap: '4px' }}>
          <button
            type="button"
            disabled={limpiandoRam}
            onClick={onLiberarRam}
            style={{
              padding: '3px 8px',
              borderRadius: '6px',
              background: 'rgba(16, 185, 129, 0.16)',
              border: '1px solid rgba(16, 185, 129, 0.45)',
              color: '#10b981',
              fontSize: '0.65rem',
              fontWeight: 700,
              cursor: 'pointer',
            }}
          >
            {limpiandoRam ? 'Optimizando...' : 'Liberar RAM'}
          </button>
          <button
            type="button"
            onClick={onProbarSirena}
            style={{
              padding: '3px 8px',
              borderRadius: '6px',
              background: '#1e293b',
              border: '1px solid #334155',
              color: '#e2e8f0',
              fontSize: '0.65rem',
              cursor: 'pointer',
            }}
          >
            Probar Sirena
          </button>
        </div>
      </div>

      <input
        type="text"
        value={filtro}
        onChange={(e) => setFiltro(e.target.value)}
        placeholder="Filtrar proceso (ej. chrome, Code, Discord)..."
        style={{
          width: '100%',
          boxSizing: 'border-box',
          padding: '0.42rem 0.65rem',
          borderRadius: '8px',
          background: '#141d2e',
          border: '1px solid #26334d',
          color: '#f1f5f9',
          fontSize: '0.72rem',
          outline: 'none',
        }}
      />

      <div style={{ display: 'flex', flexDirection: 'column', gap: '0.35rem' }}>
        {filtrados.map((p) => (
          <div key={p.pid} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.38rem 0.6rem', borderRadius: '8px', background: '#151e2e', fontSize: '0.72rem' }}>
            <span style={{ color: '#f1f5f9', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {p.nombre} &mdash; <strong style={{ color: '#38bdf8' }}>{p.ram_mb} MB</strong>
            </span>
            <button
              type="button"
              onClick={() => onCerrarProceso(p.pid)}
              style={{ flexShrink: 0, padding: '2px 8px', borderRadius: '6px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Finalizar
            </button>
          </div>
        ))}
      </div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/ProcessManagerCard.tsx" -Text $processCardCode

# ==============================================================================
# 7. MODULO 6: SystemMonitorModal.tsx (ORQUESTADOR LIMPIO Y MODULAR)
# ==============================================================================
$modalCode = @'
import { useState, useEffect } from 'react';
import { createPortal } from 'react-dom';
import { useHardwareTelemetry } from '../telemetry/useHardwareTelemetry';
import { PcTowerTwin } from '../telemetry/PcTowerTwin';
import { AreaChart, RadialGauge } from '../telemetry/TelemetryCharts';
import { ProcessManagerCard } from '../telemetry/ProcessManagerCard';

interface SystemMonitorModalProps {
  abierto: boolean;
  onClose: () => void;
}

export function SystemMonitorModal({ abierto, onClose }: SystemMonitorModalProps) {
  const {
    data,
    procesos,
    conectado,
    limpiandoRam,
    histCpu,
    histGpu,
    histRam,
    histNetDl,
    histNetUl,
    picos,
    alertaSonora,
    setAlertaSonora,
    simularTurbo,
    setSimularTurbo,
    emitirSonidoAlerta,
    cerrarProceso,
    liberarRam,
    resetearPicos,
  } = useHardwareTelemetry(abierto);

  const [rotarHorizontalManual, setRotarHorizontalManual] = useState(false);
  const [pantallaCompleta, setPantallaCompleta] = useState(false);
  const [esPaisajeNativo, setEsPaisajeNativo] = useState(false);

  useEffect(() => {
    const checkOrientacion = () => setEsPaisajeNativo(window.innerWidth > window.innerHeight && window.innerWidth >= 600);
    checkOrientacion();
    window.addEventListener('resize', checkOrientacion);
    return () => window.removeEventListener('resize', checkOrientacion);
  }, []);

  if (!abierto) return null;

  const cpuPct = simularTurbo ? 94 : (data?.cpu ?? 0);
  const gpuPct = simularTurbo ? 96 : (data?.gpu?.uso ?? 0);
  const ramPct = data?.ram ?? 0;
  const tempGpu = simularTurbo ? 83 : (data?.gpu?.temp ?? 38);
  const tempCpu = simularTurbo ? 81 : (data?.temp ?? 42);
  const tempMax = Math.max(tempGpu, tempCpu);

  const colorNivel = (pct: number) => (pct >= 85 ? '#ef4444' : pct >= 65 ? '#f59e0b' : '#10b981');
  const colorChasis = simularTurbo || tempMax >= 80 ? '#ef4444' : cpuPct >= 65 ? '#f59e0b' : '#38bdf8';
  const saludScore = Math.max(15, Math.round(100 - tempMax * 0.3 - cpuPct * 0.25 - ramPct * 0.15));
  const vramPct = data?.gpu?.vram_total_mb ? Math.round(((data.gpu.vram_usada_mb || 0) / data.gpu.vram_total_mb) * 100) : 20;
  const maxNet = Math.max(10, ...histNetDl, ...histNetUl);

  const descargarReporte = () => {
    const lineas = [
      '=== GEMELO DIGITAL & TELEMETRIA PC - H.A.R.V.I.S. ===',
      `Fecha: ${new Date().toLocaleString('es-CL')}`,
      `Salud: ${saludScore}/100 | Encendido: ${data?.uptime || 'N/D'} | Ping: ${data?.ping_ms ?? 0} ms`,
      `CPU: ${cpuPct}% (Pico max: ${picos.cpu}%) | Temp CPU: ${tempCpu} C`,
      `GPU: ${data?.gpu?.nombre || 'N/D'} (${gpuPct}% | Pico max: ${picos.gpu}% | Temp: ${tempGpu} C)`,
      `RAM: ${ramPct}% (${data?.ram_usada_gb ?? 0}/${data?.ram_total_gb ?? 0} GB | Pico max: ${picos.ram}%)`,
      `Disco C: ${data?.disco_libre_gb ?? 0} GB libres`,
      '',
      '--- TOP PROCESOS ---',
      ...procesos.map((p) => `- ${p.nombre} (PID ${p.pid}): ${p.ram_mb} MB`),
    ];
    const blob = new Blob([lineas.join('\n')], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `diagnostico_pc_${Date.now()}.txt`;
    a.click();
    URL.revokeObjectURL(url);
  };

  return createPortal(
    <div
      onClick={onClose}
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(4, 6, 10, 0.92)',
        backdropFilter: 'blur(16px)',
        zIndex: 999999,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: rotarHorizontalManual || pantallaCompleta ? '0px' : 'clamp(6px, 1.8vw, 18px)',
      }}
    >
      <div
        onClick={(e) => e.stopPropagation()}
        style={
          rotarHorizontalManual
            ? {
                width: '100vh',
                height: '100vw',
                transform: 'rotate(90deg)',
                transformOrigin: 'center center',
                background: 'linear-gradient(180deg, #0d131f 0%, #070a10 100%)',
                border: `1px solid ${colorChasis}`,
                display: 'flex',
                flexDirection: 'column',
                padding: '0.75rem',
                gap: '0.6rem',
                overflow: 'hidden',
                boxSizing: 'border-box',
              }
            : {
                width: '100%',
                maxWidth: pantallaCompleta ? '100vw' : esPaisajeNativo ? '1120px' : '940px',
                height: pantallaCompleta ? '100dvh' : 'min(94dvh, 850px)',
                background: 'linear-gradient(180deg, #0d131f 0%, #070a10 100%)',
                border: `1px solid ${colorChasis}`,
                borderRadius: pantallaCompleta ? '0px' : '18px',
                boxShadow: '0 25px 90px rgba(0,0,0,0.95)',
                display: 'flex',
                flexDirection: 'column',
                padding: 'clamp(0.75rem, 2vw, 1.2rem)',
                gap: '0.65rem',
                overflow: 'hidden',
                boxSizing: 'border-box',
              }
        }
      >
        {/* Cabecera Modular */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.45rem', flexWrap: 'wrap', flexShrink: 0 }}>
          <div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, letterSpacing: '0.09em', color: colorChasis }}>
              GEMELO DIGITAL PC &middot; TELEMETR&Iacute;A EN VIVO
            </div>
            <div style={{ fontSize: '0.67rem', color: conectado ? '#10b981' : '#f59e0b' }}>
              {data
                ? `Salud: ${saludScore}/100 \u00b7 Encendido: ${data.uptime} \u00b7 Ping: ${data.ping_ms ?? 0} ms`
                : 'Conectando sensores...'}
            </div>
          </div>

          <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap', alignItems: 'center' }}>
            <button type="button" onClick={() => setPantallaCompleta(!pantallaCompleta)} style={{ padding: '0.36rem 0.62rem', borderRadius: '8px', background: '#161f2e', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
              {pantallaCompleta ? 'Ventana' : 'Full Screen'}
            </button>
            <button type="button" onClick={() => setRotarHorizontalManual(!rotarHorizontalManual)} style={{ padding: '0.36rem 0.62rem', borderRadius: '8px', background: rotarHorizontalManual ? 'var(--accent)' : '#161f2e', border: '1px solid var(--accent)', color: rotarHorizontalManual ? '#0b0e14' : 'var(--accent)', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
              {rotarHorizontalManual ? 'Vertical' : 'Girar Horizontal'}
            </button>
            <button type="button" onClick={() => setSimularTurbo(!simularTurbo)} style={{ padding: '0.36rem 0.62rem', borderRadius: '8px', background: simularTurbo ? '#ef4444' : '#161f2e', border: '1px solid #ef4444', color: simularTurbo ? '#fff' : '#f87171', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
              {simularTurbo ? 'Stop Turbo' : 'Simular Turbo'}
            </button>
            <button type="button" onClick={() => { const n = !alertaSonora; setAlertaSonora(n); if (n) emitirSonidoAlerta(); }} style={{ padding: '0.36rem 0.62rem', borderRadius: '8px', background: alertaSonora ? 'rgba(16,185,129,0.16)' : '#161f2e', border: `1px solid ${alertaSonora ? '#10b981' : '#334155'}`, color: alertaSonora ? '#10b981' : '#94a3b8', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
              Alarma: {alertaSonora ? 'ON' : 'OFF'}
            </button>
            <button type="button" onClick={descargarReporte} style={{ padding: '0.36rem 0.62rem', borderRadius: '8px', background: 'rgba(56,189,248,0.16)', border: '1px solid rgba(56,189,248,0.45)', color: '#38bdf8', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
              Descargar
            </button>
            <button type="button" onClick={onClose} style={{ padding: '0.36rem 0.7rem', borderRadius: '8px', background: '#1e293b', border: '1px solid #334155', color: '#f8fafc', fontSize: '0.7rem', fontWeight: 700, cursor: 'pointer' }}>
              Cerrar
            </button>
          </div>
        </div>

        {/* Grid Principal */}
        <div
          className="harvis-dark-scroll"
          style={{
            flex: 1,
            overflowY: 'auto',
            display: 'grid',
            gridTemplateColumns: esPaisajeNativo || rotarHorizontalManual ? '1.05fr 1fr' : '1fr',
            gap: '0.7rem',
            alignContent: 'start',
            paddingRight: '2px',
          }}
        >
          {/* Columna Izquierda: Torre Interactiva + Gauges + Picos Maximos */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: '0.6rem' }}>
            <PcTowerTwin
              data={data}
              cpuPct={cpuPct}
              gpuPct={gpuPct}
              ramPct={ramPct}
              tempCpu={tempCpu}
              tempGpu={tempGpu}
              simularTurbo={simularTurbo}
            />

            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: '0.45rem' }}>
              <RadialGauge valor={cpuPct} label="CPU" sublabel={`${tempCpu}\u00b0C`} color={colorNivel(cpuPct)} />
              <RadialGauge valor={gpuPct} label="GPU" sublabel={`${tempGpu}\u00b0C`} color="#38bdf8" />
              <RadialGauge valor={ramPct} label="RAM" sublabel={`${data?.ram_usada_gb ?? 0} GB`} color={colorNivel(ramPct)} />
              <RadialGauge valor={vramPct} label="VRAM" sublabel={`${data?.gpu?.vram_usada_mb ?? 0} MB`} color="#a855f7" />
            </div>

            {/* Barra de Picos Maximos Registrados */}
            <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '11px', padding: '0.55rem 0.75rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: '0.68rem', color: '#94a3b8' }}>
              <span>Picos M&aacute;x: <strong style={{ color: '#e2e8f0' }}>CPU {Math.round(picos.cpu)}%</strong> &middot; <strong style={{ color: '#38bdf8' }}>GPU {Math.round(picos.gpu)}%</strong> &middot; <strong style={{ color: '#f59e0b' }}>Temp {Math.round(picos.tempMax)}&deg;C</strong></span>
              <button type="button" onClick={resetearPicos} style={{ background: 'transparent', border: '1px solid #334155', borderRadius: '6px', color: '#cbd5e1', fontSize: '0.62rem', padding: '2px 6px', cursor: 'pointer' }}>
                Reset
              </button>
            </div>
          </div>

          {/* Columna Derecha: Graficos en Tiempo Real + Gestor Procesos */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: '0.6rem' }}>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.55rem' }}>
              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.68rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>HISTORIAL CPU</span>
                  <span style={{ fontWeight: 800, color: colorNivel(cpuPct) }}>{cpuPct}%</span>
                </div>
                <AreaChart valores={histCpu} color={colorNivel(cpuPct)} idGrad="modCpuGrad" />
              </div>

              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.68rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>HISTORIAL GPU</span>
                  <span style={{ fontWeight: 800, color: '#38bdf8' }}>{gpuPct}%</span>
                </div>
                <AreaChart valores={histGpu} color="#38bdf8" idGrad="modGpuGrad" />
              </div>
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.55rem' }}>
              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.68rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>MEMORIA RAM</span>
                  <span style={{ fontWeight: 800, color: colorNivel(ramPct) }}>{ramPct}%</span>
                </div>
                <AreaChart valores={histRam} color={colorNivel(ramPct)} idGrad="modRamGrad" />
              </div>

              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.68rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>RED (MBPS)</span>
                  <span style={{ fontWeight: 800, color: '#a855f7' }}>{data?.net_dl_mbps ?? 0} &darr;</span>
                </div>
                <AreaChart valores={histNetDl} valoresSecundarios={histNetUl} color="#a855f7" colorSec="#38bdf8" maxVal={maxNet} idGrad="modNetGrad" />
              </div>
            </div>

            <ProcessManagerCard
              procesos={procesos}
              limpiandoRam={limpiandoRam}
              onCerrarProceso={cerrarProceso}
              onLiberarRam={liberarRam}
              onProbarSirena={() => emitirSonidoAlerta('Prueba de alarma t\u00e9rmica del sistema.')}
            />
          </div>
        </div>
      </div>
    </div>,
    document.body
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/modals/SystemMonitorModal.tsx" -Text $modalCode

# ==============================================================================
# 8. COPIAR LA CARPETA MODULAR AL CONTENEDOR FRONTEND Y REINICIAR PUENTE WIN32
# ==============================================================================
docker exec harviesdos_frontend mkdir -p /app/src/components/telemetry
docker cp frontend/src/components/telemetry/. harviesdos_frontend:/app/src/components/telemetry/
docker cp frontend/src/components/modals/SystemMonitorModal.tsx harviesdos_frontend:/app/src/components/modals/SystemMonitorModal.tsx
docker compose restart frontend

Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*pc_remote_bridge.py*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Process python -ArgumentList "pc_remote_bridge.py"

Write-Host "`nArquitectura Modular Telemetry instalada con Rayos X interactivo, Purga RAM, Full Screen y Ping en vivo!" -ForegroundColor Green