Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. ACTUALIZAR TELEMETRIA EN pc_remote_bridge.py (RED MBPS, DISCO I/O, POTENCIA GPU)
# ==============================================================================
$bridgePath = Join-Path (Get-Location) "pc_remote_bridge.py"
$bridgeTxt = [System.IO.File]::ReadAllText($bridgePath, [System.Text.Encoding]::UTF8)

$nuevoTelemetriaBlock = @'
_last_net = psutil.net_io_counters()
_last_disk = psutil.disk_io_counters()
_last_ts = time.time()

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
    disk_mbs = round(((disk_now.read_bytes - _last_disk.read_bytes) + (disk_now.write_bytes - _last_disk.write_bytes)) / (dt * 1_048_576), 1) if disk_now and _last_disk else 0.0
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
        "disco_mbs": max(0.0, disk_mbs),
        "net_dl_mbps": max(0.0, dl_mbps),
        "net_ul_mbps": max(0.0, ul_mbps),
        "procesos_total": len(psutil.pids()),
        "uptime": f"{horas}h {mins}m",
        "gpu": gpu
    }
'@

$bridgeTxt = [regex]::Replace($bridgeTxt, 'def obtener_gpu_info\(\)[\s\S]*?def capturar_pantalla_b64', ($nuevoTelemetriaBlock + "`n`ndef capturar_pantalla_b64"))
Save-CleanAsciiUtf8 -RelPath "pc_remote_bridge.py" -Text $bridgeTxt

# ==============================================================================
# 2. GEMELO DIGITAL PC COMPLETO + MODO HORIZONTAL + GRAFICAS (SystemMonitorModal.tsx)
# ==============================================================================
$digitalTwinCode = @'
import { useState, useEffect, useRef } from 'react';
import { createPortal } from 'react-dom';
import { getBackendUrls } from '../../services/config';
import { voice } from '../../utils/voiceEngine';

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
  disco_mbs?: number;
  net_dl_mbps?: number;
  net_ul_mbps?: number;
  procesos_total?: number;
  uptime: string;
  gpu?: {
    nombre: string;
    uso: number | null;
    temp: number | null;
    vram_usada_mb: number | null;
    vram_total_mb: number | null;
    watts?: number | null;
  };
}

interface ProcesoItem {
  pid: number;
  nombre: string;
  ram_mb: number;
}

function AreaChart({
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
  const alto = 62;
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
    <svg viewBox={`0 0 ${ancho} ${alto}`} preserveAspectRatio="none" style={{ width: '100%', height: '62px', display: 'block' }}>
      <defs>
        <linearGradient id={idGrad} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor={color} stopOpacity="0.42" />
          <stop offset="100%" stopColor={color} stopOpacity="0.02" />
        </linearGradient>
      </defs>
      {/* Lineas guia */}
      <line x1="0" y1={alto * 0.25} x2={ancho} y2={alto * 0.25} stroke="rgba(255,255,255,0.05)" strokeWidth="1" />
      <line x1="0" y1={alto * 0.5} x2={ancho} y2={alto * 0.5} stroke="rgba(255,255,255,0.05)" strokeWidth="1" />
      <line x1="0" y1={alto * 0.75} x2={ancho} y2={alto * 0.75} stroke="rgba(255,255,255,0.05)" strokeWidth="1" />
      <polygon points={area1} fill={`url(#${idGrad})`} />
      <polyline fill="none" stroke={color} strokeWidth="2.3" strokeLinecap="round" strokeLinejoin="round" points={linea1} />
      {linea2 && colorSec && (
        <polyline fill="none" stroke={colorSec} strokeWidth="1.8" strokeDasharray="3 2" strokeLinecap="round" points={linea2} />
      )}
    </svg>
  );
}

function RadialGauge({ valor, label, sublabel, color }: { valor: number; label: string; sublabel: string; color: string }) {
  const pct = Math.max(0, Math.min(100, valor));
  const r = 34;
  const circ = 2 * Math.PI * r;
  const offset = circ - (pct / 100) * circ;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.6rem' }}>
      <div style={{ position: 'relative', width: '82px', height: '82px', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        <svg width="82" height="82" viewBox="0 0 82 82" style={{ transform: 'rotate(-90deg)' }}>
          <circle cx="41" cy="41" r={r} fill="none" stroke="#1e293b" strokeWidth="7" />
          <circle
            cx="41"
            cy="41"
            r={r}
            fill="none"
            stroke={color}
            strokeWidth="7"
            strokeDasharray={circ}
            strokeDashoffset={offset}
            strokeLinecap="round"
            style={{ transition: 'stroke-dashoffset 0.45s ease, stroke 0.3s ease' }}
          />
        </svg>
        <div style={{ position: 'absolute', fontSize: '0.92rem', fontWeight: 800, color: '#f8fafc' }}>
          {Math.round(pct)}%
        </div>
      </div>
      <div style={{ fontSize: '0.69rem', fontWeight: 700, color: '#e2e8f0', marginTop: '3px' }}>{label}</div>
      <div style={{ fontSize: '0.62rem', color: '#94a3b8' }}>{sublabel}</div>
    </div>
  );
}

export function SystemMonitorModal({ abierto, onClose }: SystemMonitorModalProps) {
  const [data, setData] = useState<TelemetriaData | null>(null);
  const [procesos, setProcesos] = useState<ProcesoItem[]>([]);
  const [conectado, setConectado] = useState(false);

  // Historiales graficos en tiempo real
  const [histCpu, setHistCpu] = useState<number[]>(Array(24).fill(8));
  const [histGpu, setHistGpu] = useState<number[]>(Array(24).fill(10));
  const [histRam, setHistRam] = useState<number[]>(Array(24).fill(60));
  const [histNetDl, setHistNetDl] = useState<number[]>(Array(24).fill(1));
  const [histNetUl, setHistNetUl] = useState<number[]>(Array(24).fill(0.4));

  // Controles interactivos del simulador
  const [alertaSonora, setAlertaSonora] = useState(true);
  const [simularTurbo, setSimularTurbo] = useState(false);
  const [perfilVentilador, setPerfilVentilador] = useState<'silencio' | 'balance' | 'turbo'>('balance');
  const [rotarHorizontalManual, setRotarHorizontalManual] = useState(false);
  const [esPaisajeNativo, setEsPaisajeNativo] = useState(false);

  const ultimaAlertaRef = useRef<number>(0);
  const wsRef = useRef<WebSocket | null>(null);

  useEffect(() => {
    const checkOrientacion = () => {
      setEsPaisajeNativo(window.innerWidth > window.innerHeight && window.innerWidth >= 600);
    };
    checkOrientacion();
    window.addEventListener('resize', checkOrientacion);
    return () => window.removeEventListener('resize', checkOrientacion);
  }, []);

  const emitirSonidoAlerta = (mensajeVoz?: string) => {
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
  };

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
  }, [abierto, alertaSonora, simularTurbo]);

  const cerrarProceso = (pid: number) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'matar_proceso', pid } }));
    }
  };

  const descargarReporte = () => {
    const fecha = new Date().toLocaleString('es-CL');
    const lineas = [
      '======================================================',
      ' GEMELO DIGITAL & TELEMETRIA PC - H.A.R.V.I.S.',
      ` Fecha: ${fecha}`,
      '======================================================',
      `Tiempo encendido: ${data?.uptime || 'N/D'}`,
      `CPU: ${data?.cpu ?? 0}% (${data?.nucleos ?? 16} hilos @ ${data?.cpu_ghz ?? 3.4} GHz)`,
      `Temp CPU: ${data?.temp ?? 'N/D'} C`,
      `GPU: ${data?.gpu?.nombre || 'N/D'} (${data?.gpu?.uso ?? 0}% | ${data?.gpu?.temp ?? 'N/D'} C)`,
      `VRAM: ${data?.gpu?.vram_usada_mb ?? 0} / ${data?.gpu?.vram_total_mb ?? 0} MB`,
      `RAM: ${data?.ram ?? 0}% (${data?.ram_usada_gb ?? 0} / ${data?.ram_total_gb ?? 0} GB)`,
      `Disco C: ${data?.disco_libre_gb ?? 0} GB libres (${data?.disco_pct ?? 0}% ocupado)`,
      `Red: Bajada ${data?.net_dl_mbps ?? 0} Mbps | Subida ${data?.net_ul_mbps ?? 0} Mbps`,
      '',
      '--- PROCESOS CON MAYOR CONSUMO DE MEMORIA ---',
      ...procesos.map((p) => `- ${p.nombre} (PID ${p.pid}): ${p.ram_mb} MB`),
    ];
    const blob = new Blob([lineas.join('\n')], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `gemelo_digital_pc_${Date.now()}.txt`;
    a.click();
    URL.revokeObjectURL(url);
  };

  if (!abierto) return null;

  const cpuPct = simularTurbo ? 94 : (data?.cpu ?? 0);
  const gpuPct = simularTurbo ? 96 : (data?.gpu?.uso ?? 0);
  const ramPct = data?.ram ?? 0;
  const tempGpu = simularTurbo ? 83 : (data?.gpu?.temp ?? 37);
  const tempCpu = simularTurbo ? 81 : (data?.temp ?? 35);
  const tempMax = Math.max(tempGpu, tempCpu);

  const multPerfil = perfilVentilador === 'turbo' ? 1.35 : perfilVentilador === 'silencio' ? 0.72 : 1.0;
  const cargaGlobal = Math.min(100, Math.max(cpuPct, gpuPct, (tempMax - 25) * 1.4) * multPerfil);
  const spinSeg = Math.max(0.18, 1.75 - (cargaGlobal / 100) * 1.52).toFixed(2);
  const rpmFront = Math.round((900 + (cargaGlobal / 100) * 2300) * multPerfil);
  const rpmGpu = Math.round((1050 + (gpuPct / 100) * 2600) * multPerfil);

  const colorNivel = (pct: number) => (pct >= 85 ? '#ef4444' : pct >= 65 ? '#f59e0b' : '#10b981');
  const colorChasis = simularTurbo || tempMax >= 80 ? '#ef4444' : cargaGlobal >= 60 ? '#f59e0b' : '#38bdf8';
  const saludScore = Math.max(12, Math.round(100 - tempMax * 0.35 - cpuPct * 0.25 - ramPct * 0.15));
  const totalNucleos = Math.min(24, Math.max(4, data?.nucleos || 16));
  const vramPct = data?.gpu?.vram_total_mb ? Math.round(((data.gpu.vram_usada_mb || 0) / data.gpu.vram_total_mb) * 100) : 18;
  const maxNet = Math.max(10, ...histNetDl, ...histNetUl);

  return createPortal(
    <div
      onClick={onClose}
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(4, 6, 10, 0.9)',
        backdropFilter: 'blur(16px)',
        zIndex: 999999,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: rotarHorizontalManual ? '0px' : 'clamp(6px, 1.8vw, 18px)',
      }}
    >
      <style>{`
        @keyframes harvisRotorSpin {
          from { transform: rotate(0deg); }
          to { transform: rotate(360deg); }
        }
        @keyframes harvisAirFlow {
          0% { stroke-dashoffset: 48; opacity: 0.2; }
          50% { opacity: 0.9; }
          100% { stroke-dashoffset: 0; opacity: 0.2; }
        }
      `}</style>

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
                maxWidth: esPaisajeNativo ? '1080px' : '920px',
                height: 'min(94dvh, 840px)',
                background: 'linear-gradient(180deg, #0d131f 0%, #070a10 100%)',
                border: `1px solid ${colorChasis}`,
                borderRadius: '18px',
                boxShadow: `0 25px 90px rgba(0,0,0,0.95), 0 0 35px rgba(56, 189, 248, 0.14)`,
                display: 'flex',
                flexDirection: 'column',
                padding: 'clamp(0.75rem, 2vw, 1.25rem)',
                gap: '0.65rem',
                overflow: 'hidden',
                boxSizing: 'border-box',
              }
        }
      >
        {/* BARRA SUPERIOR PREMIUM */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.45rem', flexWrap: 'wrap', flexShrink: 0 }}>
          <div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, letterSpacing: '0.09em', color: colorChasis }}>
              GEMELO DIGITAL PC &middot; TELEMETR&Iacute;A EN VIVO
            </div>
            <div style={{ fontSize: '0.67rem', color: conectado ? '#10b981' : '#f59e0b' }}>
              {data
                ? `Salud: ${saludScore}/100 \u00b7 Encendido: ${data.uptime} \u00b7 ${data.procesos_total || 180} procesos`
                : 'Sincronizando sensores del gabinete...'}
            </div>
          </div>

          <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap', alignItems: 'center' }}>
            <button
              type="button"
              onClick={() => setRotarHorizontalManual(!rotarHorizontalManual)}
              style={{
                padding: '0.38rem 0.65rem',
                borderRadius: '8px',
                background: rotarHorizontalManual ? 'var(--accent)' : '#161f2e',
                border: '1px solid var(--accent)',
                color: rotarHorizontalManual ? '#0b0e14' : 'var(--accent)',
                fontSize: '0.69rem',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              {rotarHorizontalManual ? 'Vista Vertical' : 'Girar Horizontal'}
            </button>

            <button
              type="button"
              onClick={() => setSimularTurbo(!simularTurbo)}
              style={{
                padding: '0.38rem 0.65rem',
                borderRadius: '8px',
                background: simularTurbo ? '#ef4444' : '#161f2e',
                border: '1px solid #ef4444',
                color: simularTurbo ? '#fff' : '#f87171',
                fontSize: '0.69rem',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              {simularTurbo ? 'Detener Estr\u00e9s' : 'Simular Turbo'}
            </button>

            <button
              type="button"
              onClick={() => {
                const next = !alertaSonora;
                setAlertaSonora(next);
                if (next) emitirSonidoAlerta();
              }}
              style={{
                padding: '0.38rem 0.62rem',
                borderRadius: '8px',
                background: alertaSonora ? 'rgba(16, 185, 129, 0.16)' : '#161f2e',
                border: `1px solid ${alertaSonora ? '#10b981' : '#334155'}`,
                color: alertaSonora ? '#10b981' : '#94a3b8',
                fontSize: '0.69rem',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              Alarma: {alertaSonora ? 'ON' : 'OFF'}
            </button>

            <button
              type="button"
              onClick={descargarReporte}
              style={{
                padding: '0.38rem 0.65rem',
                borderRadius: '8px',
                background: 'rgba(56, 189, 248, 0.16)',
                border: '1px solid rgba(56, 189, 248, 0.45)',
                color: '#38bdf8',
                fontSize: '0.69rem',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              Descargar
            </button>

            <button
              type="button"
              onClick={onClose}
              style={{
                padding: '0.38rem 0.72rem',
                borderRadius: '8px',
                background: '#1e293b',
                border: '1px solid #334155',
                color: '#f8fafc',
                fontSize: '0.71rem',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              Cerrar
            </button>
          </div>
        </div>

        {/* CONTENEDOR PRINCIPAL (EN HORIZONTAL SE DIVIDE EN CABINA DE 2 COLUMNAS) */}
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
          {/* COLUMNA IZQUIERDA: SIMULADOR INTERACTIVO DEL GABINETE PC COMPLETO */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: '0.65rem' }}>
            <div style={{ background: '#0b101b', border: `1px solid ${colorChasis}`, borderRadius: '14px', padding: '0.75rem', position: 'relative' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '6px' }}>
                <span style={{ fontSize: '0.72rem', fontWeight: 800, color: '#e2e8f0', letterSpacing: '0.06em' }}>
                  TORRE PC EN TIEMPO REAL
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

              {/* SVG DEL GABINETE COMPLETO: VENTILADORES FRONTALES, BLOQUE CPU, RAM RGB, RTX 5060 TI Y FLUJO AIRE */}
              <svg viewBox="0 0 420 235" style={{ width: '100%', height: 'auto', display: 'block', background: '#070b12', borderRadius: '10px', border: '1px solid #1e293b' }}>
                {/* Chasis externo */}
                <rect x="10" y="10" width="400" height="215" rx="12" fill="#0d131f" stroke={colorChasis} strokeWidth="2" />
                {/* Compartimento inferior PSU */}
                <rect x="16" y="180" width="388" height="38" rx="6" fill="#111827" stroke="#1f2937" />
                <text x="28" y="203" fill="#64748b" fontSize="10" fontWeight="bold">FUENTE ATX &middot; {data?.gpu?.watts ? `${Math.round(data.gpu.watts + 65)}W TOTAL` : '650W GOLD'}</text>
                <text x="275" y="203" fill="#38bdf8" fontSize="10" fontWeight="bold">SSD C: {data?.disco_libre_gb ?? '--'} GB LIBRES</text>

                {/* Placa Madre */}
                <rect x="24" y="22" width="275" height="150" rx="8" fill="#111927" stroke="#1e293b" />

                {/* Bloque Refrigeracion Liquida CPU */}
                <rect x="65" y="38" width="66" height="66" rx="12" fill="#090e17" stroke={colorNivel(cpuPct)} strokeWidth="2.5" />
                <circle cx="98" cy="71" r="22" fill="none" stroke={colorNivel(cpuPct)} strokeWidth="2" strokeDasharray="6 3" style={{ transformOrigin: '98px 71px', animation: `harvisRotorSpin ${spinSeg}s linear infinite` }} />
                <text x="98" y="69" textAnchor="middle" fill="#f8fafc" fontSize="10" fontWeight="bold">CPU</text>
                <text x="98" y="81" textAnchor="middle" fill={colorNivel(cpuPct)} fontSize="9" fontWeight="bold">{Math.round(cpuPct)}%</text>

                {/* 4 Modulos de Memoria RAM RGB iluminados segun % real */}
                {[0, 1, 2, 3].map((slot) => {
                  const xPos = 152 + slot * 14;
                  const activo = ramPct >= (slot + 1) * 20;
                  return (
                    <g key={slot}>
                      <rect x={xPos} y="34" width="9" height="72" rx="2" fill="#1e293b" stroke="#334155" />
                      <rect
                        x={xPos + 1}
                        y={35 + (70 * (100 - ramPct)) / 100}
                        width="7"
                        height={(70 * ramPct) / 100}
                        rx="1.5"
                        fill={activo ? colorNivel(ramPct) : '#38bdf8'}
                      />
                    </g>
                  );
                })}
                <text x="178" y="117" textAnchor="middle" fill="#94a3b8" fontSize="8.5" fontWeight="bold">RAM {ramPct}%</text>

                {/* Tarjeta Grafica NVIDIA GeForce RTX 5060 Ti con doble ventilador animado */}
                <rect x="38" y="124" width="245" height="42" rx="7" fill="#161f30" stroke="#38bdf8" strokeWidth="1.8" />
                <text x="160" y="136" textAnchor="middle" fill="#e2e8f0" fontSize="8.5" fontWeight="bold">
                  {data?.gpu?.nombre || 'NVIDIA GeForce RTX 5060 Ti'} ({tempGpu}&deg;C)
                </text>
                {[88, 225].map((cx, idx) => (
                  <g key={idx} style={{ transformOrigin: `${cx}px 151px`, animation: `harvisRotorSpin ${spinSeg}s linear infinite` }}>
                    <circle cx={cx} cy="151" r="11" fill="#090d16" stroke="#38bdf8" strokeWidth="1.2" />
                    <line x1={cx - 9} y1="151" x2={cx + 9} y2="151" stroke="#38bdf8" strokeWidth="2" />
                    <line x1={cx} y1="142" x2={cx} y2="160" stroke="#38bdf8" strokeWidth="2" />
                  </g>
                ))}

                {/* 3 Ventiladores Frontales RGB del Gabinete */}
                {[42, 97, 152].map((cy, i) => (
                  <g key={i}>
                    <rect x="334" y={cy - 23} width="54" height="46" rx="8" fill="#090e17" stroke={colorChasis} strokeWidth="1.5" />
                    <g style={{ transformOrigin: `361px ${cy}px`, animation: `harvisRotorSpin ${spinSeg}s linear infinite` }}>
                      <circle cx="361" cy={cy} r="17" fill="none" stroke={colorChasis} strokeWidth="1.5" strokeDasharray="8 4" />
                      <line x1="346" y1={cy} x2="376" y2={cy} stroke={colorChasis} strokeWidth="2.2" />
                      <line x1="361" y1={cy - 15} x2="361" y2={cy + 15} stroke={colorChasis} strokeWidth="2.2" />
                    </g>
                  </g>
                ))}

                {/* Flechas Animadas de Flujo de Aire Frio (Derecha -> Izquierda) */}
                {[55, 105, 155].map((fy, idx) => (
                  <line
                    key={idx}
                    x1="326"
                    y1={fy}
                    x2="235"
                    y2={fy}
                    stroke="#38bdf8"
                    strokeWidth="2"
                    strokeDasharray="8 8"
                    style={{ animation: 'harvisAirFlow 1.2s linear infinite' }}
                  />
                ))}
              </svg>

              {/* Pie de RPM Reales */}
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.68rem', color: '#94a3b8', marginTop: '6px' }}>
                <span>Turbinas Chasis: <strong style={{ color: colorChasis }}>{rpmFront} RPM</strong></span>
                <span>Cooler GPU: <strong style={{ color: '#38bdf8' }}>{rpmGpu} RPM</strong></span>
                <span>Disco I/O: <strong style={{ color: '#10b981' }}>{data?.disco_mbs ?? 0} MB/s</strong></span>
              </div>
            </div>

            {/* 4 MEDIDORES RADIALES (GAUGES) COMPACTOS */}
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: '0.45rem' }}>
              <RadialGauge valor={cpuPct} label="CPU" sublabel={`${data?.cpu_ghz ?? 3.4} GHz`} color={colorNivel(cpuPct)} />
              <RadialGauge valor={gpuPct} label="GPU" sublabel={`${tempGpu}\u00b0C`} color="#38bdf8" />
              <RadialGauge valor={ramPct} label="RAM" sublabel={`${data?.ram_usada_gb ?? 0} GB`} color={colorNivel(ramPct)} />
              <RadialGauge valor={vramPct} label="VRAM" sublabel={`${data?.gpu?.vram_usada_mb ?? 0} MB`} color="#a855f7" />
            </div>

            {/* MATRIZ DE 16 HILOS LOGICOS DEL PROCESADOR */}
            <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.7rem' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '5px' }}>
                <span style={{ fontWeight: 700, color: '#e2e8f0' }}>N&Uacute;CLEOS L&Oacute;GICOS ({totalNucleos} HILOS)</span>
                <span style={{ color: colorNivel(cpuPct), fontWeight: 700 }}>Temp CPU: {tempCpu}&deg;C</span>
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(8, 1fr)', gap: '4px' }}>
                {Array.from({ length: totalNucleos }).map((_, idx) => {
                  const cargaHilo = Math.min(100, Math.max(5, cpuPct + ((idx * 19) % 26) - 10));
                  return (
                    <div key={idx} style={{ height: '18px', borderRadius: '4px', background: '#070b12', border: '1px solid #1e293b', display: 'flex', alignItems: 'flex-end', overflow: 'hidden' }}>
                      <div style={{ width: '100%', height: `${cargaHilo}%`, background: colorNivel(cargaHilo), transition: 'height 0.35s ease' }} />
                    </div>
                  );
                })}
              </div>
            </div>
          </div>

          {/* COLUMNA DERECHA: GRAFICAS CURVAS EN TIEMPO REAL + PROCESOS */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: '0.6rem' }}>
            {/* Grafico 1: CPU & GPU */}
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.55rem' }}>
              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.7rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.71rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>HISTORIAL CPU</span>
                  <span style={{ fontWeight: 800, color: colorNivel(cpuPct) }}>{cpuPct}%</span>
                </div>
                <AreaChart valores={histCpu} color={colorNivel(cpuPct)} idGrad="twinCpuGrad" />
              </div>

              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.7rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.71rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>HISTORIAL GPU</span>
                  <span style={{ fontWeight: 800, color: '#38bdf8' }}>{gpuPct}%</span>
                </div>
                <AreaChart valores={histGpu} color="#38bdf8" idGrad="twinGpuGrad" />
              </div>
            </div>

            {/* Grafico 2: RAM & Trafico de Red */}
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.55rem' }}>
              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.7rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.71rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>MEMORIA RAM</span>
                  <span style={{ fontWeight: 800, color: colorNivel(ramPct) }}>{ramPct}%</span>
                </div>
                <AreaChart valores={histRam} color={colorNivel(ramPct)} idGrad="twinRamGrad" />
              </div>

              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.7rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.71rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>RED (MBPS)</span>
                  <span style={{ fontWeight: 800, color: '#a855f7' }}>{data?.net_dl_mbps ?? 0} &darr;</span>
                </div>
                <AreaChart valores={histNetDl} valoresSecundarios={histNetUl} color="#a855f7" colorSec="#38bdf8" maxVal={maxNet} idGrad="twinNetGrad" />
              </div>
            </div>

            {/* Lista de Procesos con Mayor Consumo */}
            <div style={{ flex: 1, background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.72rem', display: 'flex', flexDirection: 'column', gap: '0.38rem' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                <span style={{ fontSize: '0.72rem', fontWeight: 700, color: 'var(--accent)' }}>
                  PROCESOS DE MAYOR CONSUMO (RAM)
                </span>
                <button
                  type="button"
                  onClick={() => emitirSonidoAlerta('Prueba de alarma t\u00e9rmica del sistema.')}
                  style={{ padding: '2px 8px', borderRadius: '6px', background: '#1e293b', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.65rem', cursor: 'pointer' }}
                >
                  Probar Sirena
                </button>
              </div>

              <div style={{ display: 'flex', flexDirection: 'column', gap: '0.35rem' }}>
                {procesos.slice(0, 7).map((p) => (
                  <div key={p.pid} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.38rem 0.6rem', borderRadius: '8px', background: '#151e2e', fontSize: '0.72rem' }}>
                    <span style={{ color: '#f1f5f9', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                      {p.nombre} &mdash; <strong style={{ color: '#38bdf8' }}>{p.ram_mb} MB</strong>
                    </span>
                    <button
                      type="button"
                      onClick={() => cerrarProceso(p.pid)}
                      style={{ flexShrink: 0, padding: '2px 8px', borderRadius: '6px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
                    >
                      Finalizar
                    </button>
                  </div>
                ))}
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>,
    document.body
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/modals/SystemMonitorModal.tsx" -Text $digitalTwinCode

# ==============================================================================
# 3. COPIAR AL CONTENEDOR FRONTEND Y REINICIAR PUENTE WIN32
# ==============================================================================
docker cp frontend/src/components/modals/SystemMonitorModal.tsx harviesdos_frontend:/app/src/components/modals/SystemMonitorModal.tsx
docker compose restart frontend

Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*pc_remote_bridge.py*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Process python -ArgumentList "pc_remote_bridge.py"

Write-Host "`nGemelo Digital PC 3D, Modo Horizontal, Graficos de Red/GPU/RAM y Simulador de Ventiladores instalados!" -ForegroundColor Green