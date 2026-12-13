Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. MODULO VISUAL 1: PcTowerTwin.tsx (HELICES 9 ASPAS, AIO LIQUIDO, RTX 5060 TI, VIDRIO TEMPLADO, RGB)
# ==============================================================================
$towerVisualCode = @'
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
      {/* Aro LED ARGB exterior con halo */}
      <circle
        cx={cx}
        cy={cy}
        r={radio}
        fill="#060911"
        stroke={colorRgb}
        strokeWidth="2.2"
        filter="url(#neonGlow)"
      />
      <circle
        cx={cx}
        cy={cy}
        r={radio - 2.5}
        fill="none"
        stroke="rgba(255,255,255,0.12)"
        strokeWidth="0.8"
      />

      {/* Efecto Motion Blur cuando gira a altas RPM */}
      {blurActivo && (
        <circle
          cx={cx}
          cy={cy}
          r={radio * 0.68}
          fill="none"
          stroke={colorRgb}
          strokeWidth={radio * 0.35}
          opacity="0.16"
        />
      )}

      {/* Grupo rotatorio de 9 aspas curvas aerodinamicas */}
      <g
        style={{
          transformOrigin: `${cx}px ${cy}px`,
          animation: `harvisRotorSpin ${spinSeg}s linear infinite`,
        }}
      >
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
        {/* Cubo central metalico con reflejo */}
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

  const detallesPieza: Record<
    Exclude<ComponenteInspeccionado, null>,
    { titulo: string; linea1: string; linea2: string; pct: number }
  > = {
    cpu: {
      titulo: data?.cpu_nombre || 'Procesador Principal (CPU)',
      linea1: `Carga: ${cpuPct}% \u00b7 Reloj: ${data?.cpu_ghz ?? 3.4} GHz (${data?.nucleos ?? 16} hilos)`,
      linea2: `Temperatura: ${tempCpu}\u00b0C \u00b7 Bomba AIO: ${Math.round(2100 + cpuPct * 14)} RPM`,
      pct: cpuPct,
    },
    gpu: {
      titulo: data?.gpu?.nombre || 'NVIDIA GeForce RTX 5060 Ti',
      linea1: `Carga GPU: ${gpuPct}% \u00b7 Temp: ${tempGpu}\u00b0C \u00b7 Coolers: ${rpmGpu} RPM`,
      linea2: `VRAM: ${data?.gpu?.vram_usada_mb ?? 0} / ${data?.gpu?.vram_total_mb ?? 8151} MB`,
      pct: gpuPct,
    },
    ram: {
      titulo: 'Memoria RAM DDR5 RGB (4 M\u00f3dulos)',
      linea1: `Ocupaci\u00f3n: ${ramPct}% (${data?.ram_usada_gb ?? 0} GB de ${data?.ram_total_gb ?? 16} GB)`,
      linea2: 'Perfil XMP / EXPO Dual-Channel Activo',
      pct: ramPct,
    },
    ssd: {
      titulo: 'Unidad NVMe M.2 PCIe & Fuente ATX',
      linea1: `Disponible C: ${data?.disco_libre_gb ?? 0} GB (${100 - (data?.disco_pct ?? 0)}% libre)`,
      linea2: `Lectura: ${data?.disco_read_mbs ?? 0} MB/s \u00b7 Escritura: ${data?.disco_write_mbs ?? 0} MB/s`,
      pct: data?.disco_pct ?? 50,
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
            GABINETE GAMER 3D
          </span>
          {/* Selector rapido de iluminacion RGB */}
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

      {/* SVG MAESTRO DE LA TORRE PC CON REALISMO MECANICO Y VIDRIO TEMPLADO */}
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
          {/* Filtro brillo neon ARGB */}
          <filter id="neonGlow" x="-30%" y="-30%" width="160%" height="160%">
            <feGaussianBlur stdDeviation="2.5" result="blur" />
            <feMerge>
              <feMergeNode in="blur" />
              <feMergeNode in="SourceGraphic" />
            </feMerge>
          </filter>

          {/* Degradado metalico para aspas y chasis */}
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

          {/* Reflejo diagonal de vidrio templado */}
          <linearGradient id="glassReflection" x1="0" y1="0" x2="1" y2="1">
            <stop offset="0%" stopColor="#ffffff" stopOpacity="0.06" />
            <stop offset="35%" stopColor="#ffffff" stopOpacity="0.01" />
            <stop offset="50%" stopColor="#38bdf8" stopOpacity="0.03" />
            <stop offset="100%" stopColor="#ffffff" stopOpacity="0.0" />
          </linearGradient>
        </defs>

        {/* Estructura externa del gabinete + Patas de goma */}
        <rect x="28" y="264" width="38" height="7" rx="3" fill="#1e293b" />
        <rect x="394" y="264" width="38" height="7" rx="3" fill="#1e293b" />
        <rect x="12" y="12" width="436" height="252" rx="14" fill="#090e18" stroke={colorRgbBase} strokeWidth="2.2" />

        {/* Radiador Superior AIO 240mm + Extractores de aire caliente */}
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

        {/* Placa Madre ATX con pistas de circuito impresas (PCB) */}
        <rect x="28" y="42" width="302" height="164" rx="8" fill="#0d1422" stroke="#1e293b" strokeWidth="1.2" />
        {/* Pistas PCB decorativas */}
        <path d="M 40 60 L 70 60 L 82 72 M 40 120 L 65 120 L 75 130 M 255 55 L 285 55 L 295 65" fill="none" stroke="rgba(56, 189, 248, 0.14)" strokeWidth="1" />
        {/* Disipadores VRM metalicos alrededor del socket */}
        <rect x="54" y="54" width="84" height="10" rx="2" fill="#1e293b" stroke="#334155" />
        <rect x="42" y="68" width="10" height="72" rx="2" fill="#1e293b" stroke="#334155" />

        {/* Mangueras de Refrigeracion Liquida AIO (conectando radiador superior con bomba CPU) */}
        <path
          d="M 145 34 C 155 58, 138 72, 124 88"
          fill="none"
          stroke="#1e293b"
          strokeWidth="7"
          strokeLinecap="round"
        />
        <path
          d="M 145 34 C 155 58, 138 72, 124 88"
          fill="none"
          stroke={colorRgbBase}
          strokeWidth="2.2"
          strokeDasharray="6 6"
          strokeLinecap="round"
          style={{ animation: 'harvisLiquidPulse 0.9s linear infinite' }}
        />
        <path
          d="M 162 34 C 174 62, 152 82, 128 98"
          fill="none"
          stroke="#1e293b"
          strokeWidth="7"
          strokeLinecap="round"
        />
        <path
          d="M 162 34 C 174 62, 152 82, 128 98"
          fill="none"
          stroke="#38bdf8"
          strokeWidth="2.2"
          strokeDasharray="6 6"
          strokeLinecap="round"
          style={{ animation: 'harvisLiquidPulse 1.1s linear infinite' }}
        />

        {/* BOMBA CPU CIRCULAR CON PANTALLA LCD (CLICKEABLE) */}
        <g onClick={() => setInspeccion(inspeccion === 'cpu' ? null : 'cpu')} style={{ cursor: 'pointer' }}>
          <rect x="64" y="68" width="66" height="66" rx="14" fill="#111927" stroke="#334155" strokeWidth="1.5" />
          {/* 4 Tornillos de anclaje */}
          {[
            [70, 74],
            [124, 74],
            [70, 128],
            [124, 128],
          ].map(([sx, sy], idx) => (
            <circle key={idx} cx={sx} cy={sy} r="2" fill="#64748b" />
          ))}
          <circle
            cx="97"
            cy="101"
            r="26"
            fill="#060911"
            stroke={inspeccion === 'cpu' ? '#fff' : colorNivel(cpuPct)}
            strokeWidth="2.8"
            filter="url(#neonGlow)"
          />
          <circle
            cx="97"
            cy="101"
            r="21"
            fill="none"
            stroke={colorNivel(cpuPct)}
            strokeWidth="1.5"
            strokeDasharray="5 3"
            style={{ transformOrigin: '97px 101px', animation: `harvisRotorSpin ${spinSeg}s linear infinite` }}
          />
          <text x="97" y="98" textAnchor="middle" fill="#f8fafc" fontSize="10.5" fontWeight="bold">
            {Math.round(cpuPct)}%
          </text>
          <text x="97" y="109" textAnchor="middle" fill={colorNivel(cpuPct)} fontSize="7.8" fontWeight="bold">
            {tempCpu}&deg;C
          </text>
        </g>

        {/* 4 MODULOS DE MEMORIA RAM DENTADOS CON DIFUSOR ARGB (CLICKEABLES) */}
        <g onClick={() => setInspeccion(inspeccion === 'ram' ? null : 'ram')} style={{ cursor: 'pointer' }}>
          {[0, 1, 2, 3].map((slot) => {
            const xPos = 182 + slot * 16;
            const activo = ramPct >= (slot + 1) * 20;
            return (
              <g key={slot}>
                {/* Cuerpo disipador negro */}
                <rect
                  x={xPos}
                  y="54"
                  width="11"
                  height="78"
                  rx="2"
                  fill="#161f30"
                  stroke={inspeccion === 'ram' ? '#fff' : '#334155'}
                  strokeWidth="1"
                />
                {/* Barra RGB lateral iluminada segun % real */}
                <rect
                  x={xPos + 2}
                  y={56 + (74 * (100 - ramPct)) / 100}
                  width="7"
                  height={(74 * ramPct) / 100}
                  rx="1.5"
                  fill={activo ? colorRgbBase : '#38bdf8'}
                  filter={activo ? 'url(#neonGlow)' : undefined}
                />
              </g>
            );
          })}
          <text x="212" y="143" textAnchor="middle" fill="#94a3b8" fontSize="8.5" fontWeight="bold">
            DDR5 {ramPct}%
          </text>
        </g>

        {/* SSD NVMe M.2 con LED de actividad */}
        <g onClick={() => setInspeccion(inspeccion === 'ssd' ? null : 'ssd')} style={{ cursor: 'pointer' }}>
          <rect x="260" y="75" width="58" height="22" rx="3" fill="#1e293b" stroke="#475569" />
          <text x="289" y="89" textAnchor="middle" fill="#cbd5e1" fontSize="7.5" fontWeight="bold">
            NVMe M.2
          </text>
          <circle
            cx="312"
            cy="80"
            r="2.2"
            fill={(data?.disco_mbs ?? 0) > 0.2 ? '#10b981' : '#334155'}
          />
        </g>

        {/* TARJETA GRAFICA RTX 5060 TI CON BACKPLATE, CABLE 12VHPWR Y DOBLE HELICE 9 ASPAS */}
        <g onClick={() => setInspeccion(inspeccion === 'gpu' ? null : 'gpu')} style={{ cursor: 'pointer' }}>
          {/* Cable trenzado de alimentacion PCIe 12VHPWR */}
          <path
            d="M 272 150 C 296 146, 306 168, 294 212"
            fill="none"
            stroke="#334155"
            strokeWidth="5.5"
            strokeLinecap="round"
          />
          <path
            d="M 272 150 C 296 146, 306 168, 294 212"
            fill="none"
            stroke={colorRgbBase}
            strokeWidth="1.2"
            strokeDasharray="3 3"
          />

          {/* Carcasa angular RTX */}
          <path
            d="M 38 148 L 278 148 L 288 158 L 288 196 L 38 196 Z"
            fill="url(#gpuShroudGrad)"
            stroke={inspeccion === 'gpu' ? '#fff' : colorRgbBase}
            strokeWidth="2"
          />
          {/* Placa superior iluminada */}
          <rect x="44" y="151" width="228" height="12" rx="3" fill="#090e18" />
          <text x="158" y="160" textAnchor="middle" fill="#f8fafc" fontSize="8.2" fontWeight="bold" letterSpacing="0.04em">
            {data?.gpu?.nombre || 'NVIDIA GeForce RTX 5060 Ti'} &middot; {tempGpu}&deg;C
          </text>

          {/* Doble Helice Aerodinamica de 9 Aspas en la RTX */}
          <RotorHelice9Aspas cx={102} cy={179} radio={14.5} colorRgb={colorRgbBase} spinSeg={spinGpuSeg} blurActivo={gpuPct >= 55} />
          <RotorHelice9Aspas cx={224} cy={179} radio={14.5} colorRgb={colorRgbBase} spinSeg={spinGpuSeg} blurActivo={gpuPct >= 55} />
        </g>

        {/* COMPARTIMENTO INFERIOR PSU CON REJILLA Y VATIOS */}
        <g onClick={() => setInspeccion(inspeccion === 'ssd' ? null : 'ssd')} style={{ cursor: 'pointer' }}>
          <rect x="18" y="212" width="424" height="44" rx="7" fill="#0d1422" stroke="#1e293b" strokeWidth="1.2" />
          <rect x="28" y="220" width="128" height="28" rx="5" fill="#131c2e" stroke="#334155" />
          <text x="92" y="237" textAnchor="middle" fill="#e2e8f0" fontSize="9.5" fontWeight="bold">
            PSU &middot; {data?.gpu?.watts ? `${Math.round(data.gpu.watts + 65)}W` : '650W GOLD'}
          </text>
          <text x="310" y="237" textAnchor="middle" fill="#38bdf8" fontSize="9.5" fontWeight="bold">
            SSD C: {data?.disco_libre_gb ?? '--'} GB LIBRES
          </text>
        </g>

        {/* 3 VENTILADORES FRONTALES ARGB DE 120MM CON HELICES DE 9 ASPAS */}
        {[58, 124, 190].map((cy, i) => (
          <g key={i}>
            <rect x="358" y={cy - 30} width="72" height="60" rx="10" fill="#0a101c" stroke="#1e293b" strokeWidth="1.4" />
            <RotorHelice9Aspas cx={394} cy={cy} radio={25} colorRgb={colorRgbBase} spinSeg={spinSeg} blurActivo={blurActivo} />
          </g>
        ))}

        {/* FLUJO AERODINAMICO DE AIRE FRIO ENTRANDO AL GABINETE */}
        {[64, 124, 184].map((fy, idx) => (
          <path
            key={idx}
            d={`M 352 ${fy} Q 305 ${fy - 8}, 255 ${fy}`}
            fill="none"
            stroke="#38bdf8"
            strokeWidth="2"
            strokeDasharray="7 7"
            style={{ animation: 'harvisAirParticleIn 1.05s linear infinite' }}
          />
        ))}

        {/* Haz de escaneo diagnostico sutil */}
        <rect
          x="14"
          y="14"
          width="432"
          height="3"
          fill={colorRgbBase}
          opacity="0.25"
          style={{ animation: 'harvisScanBeam 4.5s ease-in-out infinite' }}
        />

        {/* Capa de reflejo cristalino de vidrio templado */}
        <polygon points="14,14 250,14 130,262 14,262" fill="url(#glassReflection)" pointerEvents="none" />
      </svg>

      {/* Tarjeta Rayos X al tocar una pieza */}
      {inspeccion && (
        <div
          style={{
            marginTop: '7px',
            padding: '0.58rem 0.75rem',
            borderRadius: '10px',
            background: 'linear-gradient(90deg, #131c2e, #0e1524)',
            border: `1px solid ${colorRgbBase}`,
            display: 'flex',
            justifyContent: 'space-between',
            alignItems: 'center',
            gap: '0.6rem',
          }}
        >
          <div style={{ flex: 1, minWidth: 0, fontSize: '0.7rem' }}>
            <div style={{ fontWeight: 800, color: colorRgbBase }}>{detallesPieza[inspeccion].titulo}</div>
            <div style={{ color: '#f1f5f9', marginTop: '1px' }}>{detallesPieza[inspeccion].linea1}</div>
            <div style={{ color: '#94a3b8' }}>{detallesPieza[inspeccion].linea2}</div>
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

      {/* Barra inferior de RPM y Disco con tipografia tabular */}
      <div
        style={{
          display: 'flex',
          justifyContent: 'space-between',
          fontSize: '0.67rem',
          color: '#94a3b8',
          marginTop: '6px',
          fontVariantNumeric: 'tabular-nums',
        }}
      >
        <span>
          Chasis: <strong style={{ color: colorRgbBase }}>{rpmFront} RPM</strong>
        </span>
        <span>
          Cooler RTX: <strong style={{ color: '#38bdf8' }}>{rpmGpu} RPM</strong>
        </span>
        <span>
          Disco: <strong style={{ color: '#10b981' }}>{data?.disco_mbs ?? 0} MB/s</strong>
        </span>
      </div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/PcTowerTwin.tsx" -Text $towerVisualCode

# ==============================================================================
# 2. MODULO VISUAL 2: TelemetryCharts.tsx (GAUGES CON TICKS + GRAFICAS CON PUNTO VIVO)
# ==============================================================================
$chartsVisualCode = @'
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
  const alto = 62;
  const pts = valores.length > 1 ? valores : [0, 0];
  const stepX = ancho / Math.max(1, pts.length - 1);

  const coords = pts.map((v, i) => {
    const ratio = Math.max(0, Math.min(1, v / Math.max(1, maxVal)));
    return {
      x: Number((i * stepX).toFixed(1)),
      y: Number((alto - ratio * (alto - 12) - 6).toFixed(1)),
    };
  });

  const linea1 = coords.map((c) => `${c.x},${c.y}`).join(' ');
  const area1 = `0,${alto} ${linea1} ${ancho},${alto}`;
  const ultimo = coords[coords.length - 1] || { x: ancho, y: alto / 2 };

  const linea2 =
    valoresSecundarios && valoresSecundarios.length > 1
      ? valoresSecundarios
          .map((v, i) => {
            const ratio = Math.max(0, Math.min(1, v / Math.max(1, maxVal)));
            const x = (i * stepX).toFixed(1);
            const y = (alto - ratio * (alto - 12) - 6).toFixed(1);
            return `${x},${y}`;
          })
          .join(' ')
      : null;

  return (
    <svg viewBox={`0 0 ${ancho} ${alto}`} preserveAspectRatio="none" style={{ width: '100%', height: '62px', display: 'block', overflow: 'visible' }}>
      <defs>
        <linearGradient id={idGrad} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor={color} stopOpacity="0.45" />
          <stop offset="100%" stopColor={color} stopOpacity="0.02" />
        </linearGradient>
      </defs>
      {/* Grilla estilo osciloscopio */}
      <line x1="0" y1={alto * 0.25} x2={ancho} y2={alto * 0.25} stroke="rgba(255,255,255,0.06)" strokeWidth="1" />
      <line x1="0" y1={alto * 0.5} x2={ancho} y2={alto * 0.5} stroke="rgba(255,255,255,0.06)" strokeWidth="1" />
      <line x1="0" y1={alto * 0.75} x2={ancho} y2={alto * 0.75} stroke="rgba(255,255,255,0.06)" strokeWidth="1" />
      <line x1={ancho * 0.33} y1="0" x2={ancho * 0.33} y2={alto} stroke="rgba(255,255,255,0.04)" strokeWidth="1" />
      <line x1={ancho * 0.66} y1="0" x2={ancho * 0.66} y2={alto} stroke="rgba(255,255,255,0.04)" strokeWidth="1" />

      <polygon points={area1} fill={`url(#${idGrad})`} />
      <polyline fill="none" stroke={color} strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" points={linea1} />
      {linea2 && colorSec && (
        <polyline fill="none" stroke={colorSec} strokeWidth="1.8" strokeDasharray="3 2" strokeLinecap="round" points={linea2} />
      )}

      {/* Punto luminoso en tiempo real al final de la curva */}
      <circle cx={ultimo.x} cy={ultimo.y} r="4.5" fill={color} opacity="0.3" />
      <circle cx={ultimo.x} cy={ultimo.y} r="2.6" fill="#ffffff" stroke={color} strokeWidth="1.5" />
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
  const ticks = [0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330];

  return (
    <div
      style={{
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        justifyContent: 'center',
        background: 'linear-gradient(180deg, #101725 0%, #0b101b 100%)',
        border: '1px solid #1e293b',
        borderRadius: '12px',
        padding: '0.52rem',
        fontVariantNumeric: 'tabular-nums',
      }}
    >
      <div style={{ position: 'relative', width: '78px', height: '78px', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        <svg width="78" height="78" viewBox="0 0 78 78">
          {/* Marcas de escala tipo tacometro */}
          {ticks.map((deg) => (
            <line
              key={deg}
              x1="39"
              y1="3"
              x2="39"
              y2="6.5"
              stroke="#334155"
              strokeWidth="1.2"
              transform={`rotate(${deg} 39 39)`}
            />
          ))}
          <g style={{ transform: 'rotate(-90deg)', transformOrigin: '39px 39px' }}>
            <circle cx="39" cy="39" r={r} fill="none" stroke="#1e293b" strokeWidth="6" />
            <circle
              cx="39"
              cy="39"
              r={r}
              fill="none"
              stroke={color}
              strokeWidth="6"
              strokeDasharray={circ}
              strokeDashoffset={offset}
              strokeLinecap="round"
              style={{ transition: 'stroke-dashoffset 0.45s ease, stroke 0.3s ease' }}
            />
          </g>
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
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/TelemetryCharts.tsx" -Text $chartsVisualCode

# ==============================================================================
# 3. COPIAR AL CONTENEDOR FRONTEND Y REINICIAR
# ==============================================================================
docker cp frontend/src/components/telemetry/PcTowerTwin.tsx harviesdos_frontend:/app/src/components/telemetry/PcTowerTwin.tsx
docker cp frontend/src/components/telemetry/TelemetryCharts.tsx harviesdos_frontend:/app/src/components/telemetry/TelemetryCharts.tsx
docker compose restart frontend

Write-Host "`nRediseño visual 3D con Helices de 9 Aspas, Refrigeracion Liquida AIO, RTX 5060 Ti y Vidrio Templado instalado!" -ForegroundColor Green