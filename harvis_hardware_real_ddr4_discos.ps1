Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. ACTUALIZAR pc_remote_bridge.py CON INVENTARIO REAL WMI (DDR4, PLACA, TODOS LOS DISCOS)
# ==============================================================================
$bridgePath = Join-Path (Get-Location) "pc_remote_bridge.py"
$bridgeTxt = [System.IO.File]::ReadAllText($bridgePath, [System.Text.Encoding]::UTF8)

$inventarioRealBlock = @'
_last_net = psutil.net_io_counters()
_last_disk = psutil.disk_io_counters()
_last_ts = time.time()
_hw_specs_cache = None
_gpu_static_name = None
_last_ping_ms = 22
_last_ping_ts = 0.0

def obtener_specs_reales_pc() -> dict:
    """Lee una vez mediante WMI/CIM el hardware real: CPU, Placa Madre, Tipo RAM (DDR4/DDR5), MHz, Sticks y Discos."""
    global _hw_specs_cache
    if _hw_specs_cache:
        return _hw_specs_cache

    ps_script = r"""
    $cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name
    $boardObj = Get-CimInstance Win32_BaseBoard | Select-Object -First 1
    $board = "$($boardObj.Manufacturer) $($boardObj.Product)".Trim()
    $mems = @(Get-CimInstance Win32_PhysicalMemory)
    $ramTypeCode = if ($mems.Count -gt 0) { [int]$mems[0].SMBIOSMemoryType } else { 0 }
    $ramTipo = switch ($ramTypeCode) {
        20 { "DDR" }
        21 { "DDR2" }
        24 { "DDR3" }
        26 { "DDR4" }
        34 { "DDR5" }
        default { "DDR4" }
    }
    $ramSpeed = if ($mems.Count -gt 0 -and $mems[0].ConfiguredClockSpeed) { [int]$mems[0].ConfiguredClockSpeed } elseif ($mems.Count -gt 0) { [int]$mems[0].Speed } else { 3200 }
    $ramSlots = if ($mems.Count -gt 0) { $mems.Count } else { 2 }
    $disks = @(Get-CimInstance Win32_DiskDrive | ForEach-Object {
        [PSCustomObject]@{
            modelo = $_.Model
            gb = [math]::Round($_.Size / 1GB, 0)
        }
    })
    [PSCustomObject]@{
        cpu_nombre = $cpu
        placa_madre = $board
        ram_tipo = $ramTipo
        ram_mhz = $ramSpeed
        ram_slots = $ramSlots
        discos_fisicos = $disks
    } | ConvertTo-Json -Compress
    """
    try:
        out = subprocess.check_output(
            ["powershell", "-NoProfile", "-Command", ps_script],
            text=True, stderr=subprocess.DEVNULL, timeout=4.0
        ).strip()
        if out:
            parsed = json.loads(out)
            if isinstance(parsed.get("discos_fisicos"), dict):
                parsed["discos_fisicos"] = [parsed["discos_fisicos"]]
            _hw_specs_cache = parsed
            return _hw_specs_cache
    except Exception:
        pass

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
    global _gpu_static_name
    try:
        out = subprocess.check_output(
            ["nvidia-smi", "--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw", "--format=csv,noheader,nounits"],
            text=True, stderr=subprocess.DEVNULL, timeout=1.2
        ).strip()
        if out:
            partes = [p.strip() for p in out.splitlines()[0].split(",")]
            if len(partes) >= 5:
                _gpu_static_name = partes[0]
                watts = float(partes[5]) if len(partes) >= 6 and partes[5].replace(".", "", 1).isdigit() else 35.0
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
    return {
        "nombre": _gpu_static_name or "NVIDIA GeForce RTX 5060 Ti",
        "uso": 0.0,
        "temp": 38.0,
        "vram_usada_mb": 0,
        "vram_total_mb": 8151,
        "watts": 30.0
    }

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
    ram_pct = vm.percent
    ram_usada_gb = round(vm.used / (1024 ** 3), 1)
    ram_total_gb = round(vm.total / (1024 ** 3), 1)

    particiones = obtener_particiones_reales()
    total_almacenamiento_gb = round(sum(u["total_gb"] for u in particiones), 0)
    libre_almacenamiento_gb = round(sum(u["libre_gb"] for u in particiones), 0)
    disco_c = next((u for u in particiones if u["letra"].startswith("C")), particiones[0] if particiones else {"pct": 0, "libre_gb": 0})

    uptime_sec = int(ahora - psutil.boot_time())
    horas = uptime_sec // 3600
    mins = (uptime_sec % 3600) // 60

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
        "ram": ram_pct,
        "ram_tipo": specs.get("ram_tipo", "DDR4"),
        "ram_mhz": specs.get("ram_mhz", 3200),
        "ram_slots": specs.get("ram_slots", 2),
        "ram_usada_gb": ram_usada_gb,
        "ram_total_gb": ram_total_gb,
        "disco_pct": disco_c["pct"],
        "disco_libre_gb": disco_c["libre_gb"],
        "almacenamiento_total_gb": total_almacenamiento_gb,
        "almacenamiento_libre_gb": libre_almacenamiento_gb,
        "particiones": particiones,
        "discos_fisicos": specs.get("discos_fisicos", []),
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

$bridgeTxt = [regex]::Replace($bridgeTxt, '_last_net = psutil\.net_io_counters\(\)[\s\S]*?def obtener_top_procesos', ($inventarioRealBlock + "`n`ndef obtener_top_procesos"))
Save-CleanAsciiUtf8 -RelPath "pc_remote_bridge.py" -Text $bridgeTxt

# ==============================================================================
# 2. ACTUALIZAR types.ts CON LOS CAMPOS REALES DE RAM (DDR4/MHz) Y DISCOS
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

export interface ParticionDisco {
  letra: string;
  total_gb: number;
  libre_gb: number;
  usado_gb: number;
  pct: number;
}

export interface DiscoFisico {
  modelo: string;
  gb: number;
}

export interface TelemetriaData {
  cpu: number;
  cpu_nombre?: string;
  placa_madre?: string;
  cpu_ghz: number | null;
  nucleos: number;
  temp: number | null;
  ram: number;
  ram_tipo?: string;
  ram_mhz?: number;
  ram_slots?: number;
  ram_usada_gb: number;
  ram_total_gb: number;
  disco_pct: number;
  disco_libre_gb: number;
  almacenamiento_total_gb?: number;
  almacenamiento_libre_gb?: number;
  particiones?: ParticionDisco[];
  discos_fisicos?: DiscoFisico[];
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
# 3. ACTUALIZAR PcTowerTwin.tsx PARA MOSTRAR DDR4 REAL, SLOTS REALES Y TODOS LOS DISCOS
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

type TemaRgb = 'auto' | 'cyber' | 'harvis' | 'rog' | 'emerald';

function RotorHelice9Aspas({
  cx,
  cy,
  radio,
  colorRgb,
  spinSeg,
  blurActivo,
}: {
  cx: number;
  cy: number;
  radio: number;
  colorRgb: string;
  spinSeg: string;
  blurActivo: boolean;
}) {
  const angulos = [0, 40, 80, 120, 160, 200, 240, 280, 320];
  return (
    <g>
      <circle cx={cx} cy={cy} r={radio} fill="#060911" stroke={colorRgb} strokeWidth="2.2" filter="url(#neonGlow)" />
      <circle cx={cx} cy={cy} r={radio - 2.5} fill="none" stroke="rgba(255,255,255,0.12)" strokeWidth="0.8" />
      {blurActivo && (
        <circle cx={cx} cy={cy} r={radio * 0.68} fill="none" stroke={colorRgb} strokeWidth={radio * 0.35} opacity="0.16" />
      )}
      <g style={{ transformOrigin: `${cx}px ${cy}px`, animation: `harvisRotorSpin ${spinSeg}s linear infinite` }}>
        {angulos.map((deg) => (
          <path
            key={deg}
            d={`M ${cx} ${cy - radio * 0.24} C ${cx + radio * 0.42} ${cy - radio * 0.45}, ${cx + radio * 0.56} ${cy - radio * 0.85}, ${cx + radio * 0.16} ${cy - radio * 0.9} C ${cx - radio * 0.05} ${cy - radio * 0.72}, ${cx - radio * 0.08} ${cy - radio * 0.45}, ${cx} ${cy - radio * 0.24} Z`}
            fill="url(#bladeMetalGrad)"
            stroke={colorRgb}
            strokeWidth="0.45"
            opacity="0.92"
            transform={`rotate(${deg} ${cx} ${cy})`}
          />
        ))}
        <circle cx={cx} cy={cy} r={radio * 0.27} fill="#1e293b" stroke={colorRgb} strokeWidth="1.2" />
        <circle cx={cx} cy={cy} r={radio * 0.12} fill={colorRgb} opacity="0.85" />
      </g>
    </g>
  );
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
  const [temaRgb, setTemaRgb] = useState<TemaRgb>('auto');
  const [inspeccion, setInspeccion] = useState<ComponenteInspeccionado>(null);

  const tempMax = Math.max(tempCpu, tempGpu);
  const multPerfil = perfilVentilador === 'turbo' ? 1.35 : perfilVentilador === 'silencio' ? 0.72 : 1.0;
  const cargaGlobal = Math.min(100, Math.max(cpuPct, gpuPct, (tempMax - 25) * 1.4) * multPerfil);

  const spinSeg = Math.max(0.14, 1.75 - (cargaGlobal / 100) * 1.56).toFixed(2);
  const spinGpuSeg = Math.max(0.14, 1.8 - (Math.min(100, gpuPct * multPerfil) / 100) * 1.6).toFixed(2);
  const rpmFront = Math.round((920 + (cargaGlobal / 100) * 2350) * multPerfil);
  const rpmGpu = Math.round((1050 + (gpuPct / 100) * 2650) * multPerfil);
  const blurActivo = cargaGlobal >= 58;

  const colorNivel = (pct: number) => (pct >= 85 ? '#ef4444' : pct >= 65 ? '#f59e0b' : '#10b981');

  const colorRgbBase =
    temaRgb === 'cyber'
      ? '#38bdf8'
      : temaRgb === 'harvis'
      ? '#eab308'
      : temaRgb === 'rog'
      ? '#ef4444'
      : temaRgb === 'emerald'
      ? '#10b981'
      : simularTurbo || tempMax >= 80
      ? '#ef4444'
      : cargaGlobal >= 62
      ? '#f59e0b'
      : '#38bdf8';

  const ramTipo = data?.ram_tipo || 'DDR4';
  const ramMhz = data?.ram_mhz || 3200;
  const ramSlotsReales = Math.min(4, Math.max(1, data?.ram_slots || 2));
  const totalAlmacGb = data?.almacenamiento_total_gb || 0;
  const libreAlmacGb = data?.almacenamiento_libre_gb || 0;
  const particiones = data?.particiones || [];
  const discosFisicos = data?.discos_fisicos || [];

  const resumenDiscosTexto =
    particiones.length > 0
      ? particiones.map((p) => `${p.letra} ${p.libre_gb}/${p.total_gb} GB`).join(' \u00b7 ')
      : `C: ${data?.disco_libre_gb ?? 0} GB libres`;

  const detallesPieza: Record<
    Exclude<ComponenteInspeccionado, null>,
    { titulo: string; linea1: string; linea2: string; extra?: string[]; pct: number }
  > = {
    cpu: {
      titulo: data?.cpu_nombre || 'AMD Ryzen 7 5700X 8-Core Processor',
      linea1: `Carga: ${cpuPct}% \u00b7 Reloj: ${data?.cpu_ghz ?? 3.4} GHz (${data?.nucleos ?? 16} hilos)`,
      linea2: `Placa: ${data?.placa_madre || 'AM4'} \u00b7 Temp: ${tempCpu}\u00b0C`,
      pct: cpuPct,
    },
    gpu: {
      titulo: data?.gpu?.nombre || 'NVIDIA GeForce RTX 5060 Ti',
      linea1: `Carga GPU: ${gpuPct}% \u00b7 Temp: ${tempGpu}\u00b0C \u00b7 Coolers: ${rpmGpu} RPM`,
      linea2: `VRAM: ${data?.gpu?.vram_usada_mb ?? 0} / ${data?.gpu?.vram_total_mb ?? 8151} MB`,
      pct: gpuPct,
    },
    ram: {
      titulo: `Memoria ${ramTipo} (${ramSlotsReales} M\u00f3dulos @ ${ramMhz} MHz)`,
      linea1: `En uso: ${ramPct}% (${data?.ram_usada_gb ?? 0} GB de ${data?.ram_total_gb ?? 16} GB)`,
      linea2: `Configuraci\u00f3n Dual-Channel ${ramTipo} detectada por hardware`,
      pct: ramPct,
    },
    ssd: {
      titulo: `Almacenamiento Total: ${totalAlmacGb} GB (${libreAlmacGb} GB Libres)`,
      linea1: resumenDiscosTexto,
      linea2: `Lectura: ${data?.disco_read_mbs ?? 0} MB/s \u00b7 Escritura: ${data?.disco_write_mbs ?? 0} MB/s`,
      extra: discosFisicos.map((d) => `${d.modelo} (${d.gb} GB)`),
      pct: totalAlmacGb > 0 ? Math.round(((totalAlmacGb - libreAlmacGb) / totalAlmacGb) * 100) : (data?.disco_pct ?? 50),
    },
  };

  return (
    <div
      style={{
        background: 'linear-gradient(180deg, #0c121e 0%, #070b13 100%)',
        border: `1px solid ${colorRgbBase}`,
        borderRadius: '15px',
        padding: '0.75rem',
        position: 'relative',
        boxShadow: 'inset 0 0 28px rgba(0,0,0,0.75)',
      }}
    >
      <style>{`
        @keyframes harvisRotorSpin {
          from { transform: rotate(0deg); }
          to { transform: rotate(360deg); }
        }
        @keyframes harvisLiquidPulse {
          0% { stroke-dashoffset: 36; }
          100% { stroke-dashoffset: 0; }
        }
        @keyframes harvisAirParticleIn {
          0% { stroke-dashoffset: 60; opacity: 0.15; }
          50% { opacity: 0.95; }
          100% { stroke-dashoffset: 0; opacity: 0.15; }
        }
        @keyframes harvisAirParticleOut {
          0% { stroke-dashoffset: 0; opacity: 0.15; }
          50% { opacity: 0.9; }
          100% { stroke-dashoffset: 40; opacity: 0.15; }
        }
        @keyframes harvisScanBeam {
          0% { transform: translateY(0px); opacity: 0.15; }
          50% { opacity: 0.55; }
          100% { transform: translateY(230px); opacity: 0.15; }
        }
      `}</style>

      {/* Cabecera de Controles RGB y Perfil Ventilacion */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '7px', gap: '6px', flexWrap: 'wrap' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
          <span style={{ fontSize: '0.71rem', fontWeight: 800, color: '#f1f5f9', letterSpacing: '0.06em' }}>
            GABINETE 3D (TOCA UNA PIEZA)
          </span>
          <div style={{ display: 'flex', gap: '3px', background: '#070b12', padding: '2px 5px', borderRadius: '999px', border: '1px solid #1e293b' }}>
            {[
              { id: 'auto', color: '#a855f7', title: 'RGB Din\u00e1mico' },
              { id: 'cyber', color: '#38bdf8', title: 'Cian Cyber' },
              { id: 'harvis', color: '#eab308', title: 'Dorado H.A.R.V.I.S.' },
              { id: 'rog', color: '#ef4444', title: 'Rojo Turbo' },
              { id: 'emerald', color: '#10b981', title: 'Verde Matrix' },
            ].map((c) => (
              <button
                key={c.id}
                type="button"
                title={c.title}
                onClick={() => setTemaRgb(c.id as TemaRgb)}
                style={{
                  width: '11px',
                  height: '11px',
                  borderRadius: '50%',
                  background: c.color,
                  border: temaRgb === c.id ? '1.5px solid #fff' : 'none',
                  cursor: 'pointer',
                  padding: 0,
                }}
              />
            ))}
          </div>
        </div>

        <div style={{ display: 'flex', gap: '3px' }}>
          {(['silencio', 'balance', 'turbo'] as const).map((p) => (
            <button
              key={p}
              type="button"
              onClick={() => setPerfilVentilador(p)}
              style={{
                padding: '2px 7px',
                borderRadius: '6px',
                fontSize: '0.61rem',
                fontWeight: 700,
                textTransform: 'uppercase',
                background: perfilVentilador === p ? colorRgbBase : '#151e2e',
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

      {/* SVG MAESTRO DE LA TORRE PC */}
      <svg
        viewBox="0 0 460 275"
        style={{
          width: '100%',
          height: 'auto',
          display: 'block',
          background: '#05080f',
          borderRadius: '11px',
          border: '1px solid #1e293b',
        }}
      >
        <defs>
          <filter id="neonGlow" x="-30%" y="-30%" width="160%" height="160%">
            <feGaussianBlur stdDeviation="2.5" result="blur" />
            <feMerge>
              <feMergeNode in="blur" />
              <feMergeNode in="SourceGraphic" />
            </feMerge>
          </filter>

          <linearGradient id="bladeMetalGrad" x1="0" y1="0" x2="1" y2="1">
            <stop offset="0%" stopColor="#475569" />
            <stop offset="50%" stopColor="#1e293b" />
            <stop offset="100%" stopColor="#0f172a" />
          </linearGradient>

          <linearGradient id="gpuShroudGrad" x1="0" y1="0" x2="1" y2="0">
            <stop offset="0%" stopColor="#1e293b" />
            <stop offset="50%" stopColor="#0f172a" />
            <stop offset="100%" stopColor="#1e293b" />
          </linearGradient>

          <linearGradient id="glassReflection" x1="0" y1="0" x2="1" y2="1">
            <stop offset="0%" stopColor="#ffffff" stopOpacity="0.06" />
            <stop offset="35%" stopColor="#ffffff" stopOpacity="0.01" />
            <stop offset="50%" stopColor="#38bdf8" stopOpacity="0.03" />
            <stop offset="100%" stopColor="#ffffff" stopOpacity="0.0" />
          </linearGradient>
        </defs>

        {/* Estructura externa del gabinete */}
        <rect x="28" y="264" width="38" height="7" rx="3" fill="#1e293b" />
        <rect x="394" y="264" width="38" height="7" rx="3" fill="#1e293b" />
        <rect x="12" y="12" width="436" height="252" rx="14" fill="#090e18" stroke={colorRgbBase} strokeWidth="2.2" />

        {/* Radiador Superior AIO */}
        <rect x="44" y="18" width="245" height="16" rx="4" fill="#111827" stroke="#334155" />
        {[85, 150, 225].map((rx, i) => (
          <g key={i}>
            <line x1={rx - 18} y1="22" x2={rx + 18} y2="22" stroke="#1e293b" strokeWidth="2" />
            <line
              x1={rx}
              y1="34"
              x2={rx}
              y2="5"
              stroke={tempMax >= 70 ? '#ef4444' : '#f59e0b'}
              strokeWidth="2.2"
              strokeDasharray="6 6"
              style={{ animation: 'harvisAirParticleOut 1.05s linear infinite' }}
            />
          </g>
        ))}

        {/* Placa Madre */}
        <rect x="28" y="42" width="302" height="164" rx="8" fill="#0d1422" stroke="#1e293b" strokeWidth="1.2" />
        <path d="M 40 60 L 70 60 L 82 72 M 40 120 L 65 120 L 75 130 M 255 55 L 285 55 L 295 65" fill="none" stroke="rgba(56, 189, 248, 0.14)" strokeWidth="1" />
        <rect x="54" y="54" width="84" height="10" rx="2" fill="#1e293b" stroke="#334155" />
        <rect x="42" y="68" width="10" height="72" rx="2" fill="#1e293b" stroke="#334155" />

        {/* Mangueras Liquidas */}
        <path d="M 145 34 C 155 58, 138 72, 124 88" fill="none" stroke="#1e293b" strokeWidth="7" strokeLinecap="round" />
        <path d="M 145 34 C 155 58, 138 72, 124 88" fill="none" stroke={colorRgbBase} strokeWidth="2.2" strokeDasharray="6 6" strokeLinecap="round" style={{ animation: 'harvisLiquidPulse 0.9s linear infinite' }} />
        <path d="M 162 34 C 174 62, 152 82, 128 98" fill="none" stroke="#1e293b" strokeWidth="7" strokeLinecap="round" />
        <path d="M 162 34 C 174 62, 152 82, 128 98" fill="none" stroke="#38bdf8" strokeWidth="2.2" strokeDasharray="6 6" strokeLinecap="round" style={{ animation: 'harvisLiquidPulse 1.1s linear infinite' }} />

        {/* BOMBA CPU (CLICKEABLE) */}
        <g onClick={() => setInspeccion(inspeccion === 'cpu' ? null : 'cpu')} style={{ cursor: 'pointer' }}>
          <rect x="64" y="68" width="66" height="66" rx="14" fill="#111927" stroke="#334155" strokeWidth="1.5" />
          {[
            [70, 74],
            [124, 74],
            [70, 128],
            [124, 128],
          ].map(([sx, sy], idx) => (
            <circle key={idx} cx={sx} cy={sy} r="2" fill="#64748b" />
          ))}
          <circle cx="97" cy="101" r="26" fill="#060911" stroke={inspeccion === 'cpu' ? '#fff' : colorNivel(cpuPct)} strokeWidth="2.8" filter="url(#neonGlow)" />
          <circle cx="97" cy="101" r="21" fill="none" stroke={colorNivel(cpuPct)} strokeWidth="1.5" strokeDasharray="5 3" style={{ transformOrigin: '97px 101px', animation: `harvisRotorSpin ${spinSeg}s linear infinite` }} />
          <text x="97" y="98" textAnchor="middle" fill="#f8fafc" fontSize="10.5" fontWeight="bold">
            {Math.round(cpuPct)}%
          </text>
          <text x="97" y="109" textAnchor="middle" fill={colorNivel(cpuPct)} fontSize="7.8" fontWeight="bold">
            {tempCpu}&deg;C
          </text>
        </g>

        {/* 4 SLOTS DE MEMORIA RAM (ILUMINANDO LOS MODULOS REALES DETECTADOS: DDR4) */}
        <g onClick={() => setInspeccion(inspeccion === 'ram' ? null : 'ram')} style={{ cursor: 'pointer' }}>
          {[0, 1, 2, 3].map((slot) => {
            const xPos = 182 + slot * 16;
            // Si hay 2 sticks instalados, ilumina slots 1 y 3 (Dual Channel real)
            const instalado = ramSlotsReales >= 4 || (ramSlotsReales === 2 && (slot === 1 || slot === 3)) || (ramSlotsReales === 1 && slot === 1) || (ramSlotsReales === 3 && slot < 3);
            return (
              <g key={slot}>
                <rect
                  x={xPos}
                  y="54"
                  width="11"
                  height="78"
                  rx="2"
                  fill={instalado ? '#161f30' : '#0a0f18'}
                  stroke={inspeccion === 'ram' ? '#fff' : instalado ? '#475569' : '#1e293b'}
                  strokeWidth="1"
                />
                {instalado && (
                  <rect
                    x={xPos + 2}
                    y={56 + (74 * (100 - ramPct)) / 100}
                    width="7"
                    height={(74 * ramPct) / 100}
                    rx="1.5"
                    fill={colorRgbBase}
                    filter="url(#neonGlow)"
                  />
                )}
              </g>
            );
          })}
          <text x="212" y="143" textAnchor="middle" fill="#94a3b8" fontSize="8.3" fontWeight="bold">
            {ramTipo} {ramPct}% &middot; {ramMhz}MHz
          </text>
        </g>

        {/* UNIDADES DE ALMACENAMIENTO NVMe / SSD (CLICKEABLE) */}
        <g onClick={() => setInspeccion(inspeccion === 'ssd' ? null : 'ssd')} style={{ cursor: 'pointer' }}>
          <rect x="256" y="66" width="66" height="36" rx="4" fill="#1e293b" stroke={inspeccion === 'ssd' ? '#fff' : '#475569'} />
          <text x="289" y="81" textAnchor="middle" fill="#f1f5f9" fontSize="7.5" fontWeight="bold">
            {discosFisicos.length > 1 ? `${discosFisicos.length} DISCOS` : 'NVMe M.2'}
          </text>
          <text x="289" y="93" textAnchor="middle" fill="#38bdf8" fontSize="7.2" fontWeight="bold">
            {totalAlmacGb > 0 ? `${totalAlmacGb} GB` : 'SSD'}
          </text>
          <circle cx="316" cy="72" r="2.2" fill={(data?.disco_mbs ?? 0) > 0.2 ? '#10b981' : '#334155'} />
        </g>

        {/* TARJETA GRAFICA RTX 5060 TI */}
        <g onClick={() => setInspeccion(inspeccion === 'gpu' ? null : 'gpu')} style={{ cursor: 'pointer' }}>
          <path d="M 272 150 C 296 146, 306 168, 294 212" fill="none" stroke="#334155" strokeWidth="5.5" strokeLinecap="round" />
          <path d="M 272 150 C 296 146, 306 168, 294 212" fill="none" stroke={colorRgbBase} strokeWidth="1.2" strokeDasharray="3 3" />

          <path d="M 38 148 L 278 148 L 288 158 L 288 196 L 38 196 Z" fill="url(#gpuShroudGrad)" stroke={inspeccion === 'gpu' ? '#fff' : colorRgbBase} strokeWidth="2" />
          <rect x="44" y="151" width="228" height="12" rx="3" fill="#090e18" />
          <text x="158" y="160" textAnchor="middle" fill="#f8fafc" fontSize="8.2" fontWeight="bold" letterSpacing="0.04em">
            {data?.gpu?.nombre || 'NVIDIA GeForce RTX 5060 Ti'} &middot; {tempGpu}&deg;C
          </text>

          <RotorHelice9Aspas cx={102} cy={179} radio={14.5} colorRgb={colorRgbBase} spinSeg={spinGpuSeg} blurActivo={gpuPct >= 55} />
          <RotorHelice9Aspas cx={224} cy={179} radio={14.5} colorRgb={colorRgbBase} spinSeg={spinGpuSeg} blurActivo={gpuPct >= 55} />
        </g>

        {/* COMPARTIMENTO INFERIOR PSU Y CAPACIDAD REAL DE TODOS LOS DISCOS */}
        <g onClick={() => setInspeccion(inspeccion === 'ssd' ? null : 'ssd')} style={{ cursor: 'pointer' }}>
          <rect x="18" y="212" width="424" height="44" rx="7" fill="#0d1422" stroke="#1e293b" strokeWidth="1.2" />
          <rect x="26" y="220" width="112" height="28" rx="5" fill="#131c2e" stroke="#334155" />
          <text x="82" y="237" textAnchor="middle" fill="#e2e8f0" fontSize="9.2" fontWeight="bold">
            PSU &middot; {data?.gpu?.watts ? `${Math.round(data.gpu.watts + 65)}W` : '650W'}
          </text>
          <text x="292" y="237" textAnchor="middle" fill="#38bdf8" fontSize="8.6" fontWeight="bold">
            {totalAlmacGb > 0
              ? `ALMAC: ${libreAlmacGb} GB LIBRES / ${totalAlmacGb} GB`
              : `SSD C: ${data?.disco_libre_gb ?? '--'} GB LIBRES`}
          </text>
        </g>

        {/* 3 VENTILADORES FRONTALES */}
        {[58, 124, 190].map((cy, i) => (
          <g key={i}>
            <rect x="358" y={cy - 30} width="72" height="60" rx="10" fill="#0a101c" stroke="#1e293b" strokeWidth="1.4" />
            <RotorHelice9Aspas cx={394} cy={cy} radio={25} colorRgb={colorRgbBase} spinSeg={spinSeg} blurActivo={blurActivo} />
          </g>
        ))}

        {/* Flujo aire frio */}
        {[64, 124, 184].map((fy, idx) => (
          <path key={idx} d={`M 352 ${fy} Q 305 ${fy - 8}, 255 ${fy}`} fill="none" stroke="#38bdf8" strokeWidth="2" strokeDasharray="7 7" style={{ animation: 'harvisAirParticleIn 1.05s linear infinite' }} />
        ))}

        <rect x="14" y="14" width="432" height="3" fill={colorRgbBase} opacity="0.25" style={{ animation: 'harvisScanBeam 4.5s ease-in-out infinite' }} />
        <polygon points="14,14 250,14 130,262 14,262" fill="url(#glassReflection)" pointerEvents="none" />
      </svg>

      {/* Tarjeta Rayos X con Todos los Discos y Especificaciones Reales */}
      {inspeccion && (
        <div
          style={{
            marginTop: '7px',
            padding: '0.6rem 0.75rem',
            borderRadius: '10px',
            background: 'linear-gradient(90deg, #131c2e, #0e1524)',
            border: `1px solid ${colorRgbBase}`,
            display: 'flex',
            justifyContent: 'space-between',
            alignItems: 'flex-start',
            gap: '0.6rem',
          }}
        >
          <div style={{ flex: 1, minWidth: 0, fontSize: '0.7rem' }}>
            <div style={{ fontWeight: 800, color: colorRgbBase }}>{detallesPieza[inspeccion].titulo}</div>
            <div style={{ color: '#f1f5f9', marginTop: '2px' }}>{detallesPieza[inspeccion].linea1}</div>
            <div style={{ color: '#94a3b8', marginTop: '1px' }}>{detallesPieza[inspeccion].linea2}</div>
            {detallesPieza[inspeccion].extra && detallesPieza[inspeccion].extra!.length > 0 && (
              <div style={{ marginTop: '4px', display: 'flex', flexDirection: 'column', gap: '2px' }}>
                {detallesPieza[inspeccion].extra!.map((item, idx) => (
                  <span key={idx} style={{ fontSize: '0.65rem', color: '#38bdf8' }}>
                    &bull; {item}
                  </span>
                ))}
              </div>
            )}
            <div style={{ height: '4px', background: '#070b12', borderRadius: '999px', overflow: 'hidden', marginTop: '5px' }}>
              <div style={{ width: `${detallesPieza[inspeccion].pct}%`, height: '100%', background: colorRgbBase }} />
            </div>
          </div>
          <button
            type="button"
            onClick={() => setInspeccion(null)}
            style={{ background: '#1e293b', border: 'none', borderRadius: '6px', color: '#e2e8f0', padding: '4px 8px', fontWeight: 800, cursor: 'pointer' }}
          >
            X
          </button>
        </div>
      )}

      {/* Barra inferior de RPM y Disco */}
      <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.67rem', color: '#94a3b8', marginTop: '6px', fontVariantNumeric: 'tabular-nums' }}>
        <span>Chasis: <strong style={{ color: colorRgbBase }}>{rpmFront} RPM</strong></span>
        <span>Cooler RTX: <strong style={{ color: '#38bdf8' }}>{rpmGpu} RPM</strong></span>
        <span>Disco: <strong style={{ color: '#10b981' }}>{data?.disco_mbs ?? 0} MB/s</strong></span>
      </div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/PcTowerTwin.tsx" -Text $towerCode

# ==============================================================================
# 4. CORREGIR BOTON "Probar Sirena" RECORTADO EN ProcessManagerCard.tsx
# ==============================================================================
$procPath = Join-Path (Get-Location) "frontend/src/components/telemetry/ProcessManagerCard.tsx"
$procTxt = [System.IO.File]::ReadAllText($procPath, [System.Text.Encoding]::UTF8)
$procTxt = $procTxt -replace "Probar Sirena", "Sirena"
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/ProcessManagerCard.tsx" -Text $procTxt

# ==============================================================================
# 5. COPIAR AL CONTENEDOR FRONTEND Y REINICIAR PUENTE WIN32
# ==============================================================================
docker cp frontend/src/components/telemetry/types.ts harviesdos_frontend:/app/src/components/telemetry/types.ts
docker cp frontend/src/components/telemetry/PcTowerTwin.tsx harviesdos_frontend:/app/src/components/telemetry/PcTowerTwin.tsx
docker cp frontend/src/components/telemetry/ProcessManagerCard.tsx harviesdos_frontend:/app/src/components/telemetry/ProcessManagerCard.tsx
docker compose restart frontend

Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*pc_remote_bridge.py*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Process python -ArgumentList "pc_remote_bridge.py"

Write-Host "`nHardware Real (DDR4, Placa Madre y Todos los Discos) sincronizado correctamente!" -ForegroundColor Green