Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. COMPONENTE MODULAR: PcMoodAvatar.tsx (CARA ANIMADA SEGUN ESTADO DEL PC)
# ==============================================================================
$moodAvatarCode = @'
interface PcMoodAvatarProps {
  hostActivo: boolean;
  cpuPct: number;
  gpuPct: number;
  ramPct: number;
  tempMax: number;
  simularTurbo: boolean;
}

type EstadoAnimo = 'desconectado' | 'acalorado' | 'cansado' | 'concentrado' | 'feliz';

export function PcMoodAvatar({
  hostActivo,
  cpuPct,
  gpuPct,
  ramPct,
  tempMax,
  simularTurbo,
}: PcMoodAvatarProps) {
  let estado: EstadoAnimo = 'feliz';

  if (!hostActivo) {
    estado = 'desconectado';
  } else if (simularTurbo || tempMax >= 76) {
    estado = 'acalorado';
  } else if (ramPct >= 85) {
    estado = 'cansado';
  } else if (cpuPct >= 50 || gpuPct >= 50) {
    estado = 'concentrado';
  } else {
    estado = 'feliz';
  }

  const config: Record<
    EstadoAnimo,
    {
      color: string;
      bg: string;
      titulo: string;
      frase: string;
    }
  > = {
    feliz: {
      color: '#10b981',
      bg: 'rgba(16, 185, 129, 0.12)',
      titulo: 'ESTADO: FELIZ Y FRESCO',
      frase: 'Temperaturas bajas y rendimiento impecable',
    },
    concentrado: {
      color: '#38bdf8',
      bg: 'rgba(56, 189, 248, 0.12)',
      titulo: 'ESTADO: MODO POTENCIA',
      frase: 'Procesando carga gráfica y multitarea',
    },
    cansado: {
      color: '#f59e0b',
      bg: 'rgba(245, 158, 11, 0.13)',
      titulo: 'ESTADO: RAM EXIGIDA',
      frase: 'Poca memoria libre, considera liberar RAM',
    },
    acalorado: {
      color: '#ef4444',
      bg: 'rgba(239, 68, 68, 0.16)',
      titulo: 'ESTADO: ACALORADO',
      frase: 'Alta temperatura interna, turbinas al máximo',
    },
    desconectado: {
      color: '#94a3b8',
      bg: 'rgba(148, 163, 184, 0.10)',
      titulo: 'ESTADO: TRISTE / SIN SEÑAL',
      frase: 'Esperando conexión con el puente Windows',
    },
  };

  const actual = config[estado];

  return (
    <div
      style={{
        display: 'flex',
        alignItems: 'center',
        gap: '0.75rem',
        padding: '0.58rem 0.8rem',
        borderRadius: '13px',
        background: actual.bg,
        border: `1px solid ${actual.color}`,
        transition: 'all 0.45s ease',
      }}
    >
      <style>{`
        @keyframes harvisSweatDrop {
          0% { transform: translateY(0px); opacity: 0.95; }
          80% { opacity: 0.85; }
          100% { transform: translateY(14px); opacity: 0; }
        }
        @keyframes harvisAvatarFloat {
          0%, 100% { transform: translateY(0px); }
          50% { transform: translateY(-2.5px); }
        }
        @keyframes harvisHotShake {
          0%, 100% { transform: translateX(0px); }
          25% { transform: translateX(-1.5px); }
          75% { transform: translateX(1.5px); }
        }
      `}</style>

      {/* Rostro SVG Animado segun estado termico y carga */}
      <div
        style={{
          width: '54px',
          height: '54px',
          flexShrink: 0,
          animation:
            estado === 'acalorado'
              ? 'harvisHotShake 0.35s ease-in-out infinite'
              : 'harvisAvatarFloat 2.8s ease-in-out infinite',
        }}
      >
        <svg viewBox="0 0 80 80" style={{ width: '100%', height: '100%', display: 'block' }}>
          {/* Halo exterior */}
          <circle cx="40" cy="40" r="36" fill="#090e18" stroke={actual.color} strokeWidth="3" />
          <circle cx="40" cy="40" r="31" fill="none" stroke={actual.color} strokeWidth="1" opacity="0.35" strokeDasharray="4 3" />

          {/* Mejillas sonrojadas cuando esta acalorado o feliz */}
          {(estado === 'acalorado' || estado === 'feliz') && (
            <>
              <ellipse
                cx="22"
                cy="45"
                rx="6"
                ry="3.5"
                fill={estado === 'acalorado' ? '#ef4444' : '#10b981'}
                opacity={estado === 'acalorado' ? '0.55' : '0.28'}
              />
              <ellipse
                cx="58"
                cy="45"
                rx="6"
                ry="3.5"
                fill={estado === 'acalorado' ? '#ef4444' : '#10b981'}
                opacity={estado === 'acalorado' ? '0.55' : '0.28'}
              />
            </>
          )}

          {/* EXPRESION 1: FELIZ */}
          {estado === 'feliz' && (
            <>
              {/* Ojos arqueados alegres */}
              <path d="M 22 35 Q 28 27, 34 35" fill="none" stroke="#10b981" strokeWidth="3.2" strokeLinecap="round" />
              <path d="M 46 35 Q 52 27, 58 35" fill="none" stroke="#10b981" strokeWidth="3.2" strokeLinecap="round" />
              {/* Sonrisa amplia */}
              <path d="M 26 48 Q 40 61, 54 48" fill="none" stroke="#10b981" strokeWidth="3.4" strokeLinecap="round" />
            </>
          )}

          {/* EXPRESION 2: CONCENTRADO / POTENCIA */}
          {estado === 'concentrado' && (
            <>
              {/* Visor tactico / ojos enfocados */}
              <rect x="20" y="29" width="15" height="9" rx="4" fill="#38bdf8" />
              <rect x="45" y="29" width="15" height="9" rx="4" fill="#38bdf8" />
              <line x1="20" y1="26" x2="35" y2="28" stroke="#38bdf8" strokeWidth="2.4" strokeLinecap="round" />
              <line x1="60" y1="26" x2="45" y2="28" stroke="#38bdf8" strokeWidth="2.4" strokeLinecap="round" />
              {/* Sonrisa confiada */}
              <path d="M 29 50 Q 40 55, 51 49" fill="none" stroke="#38bdf8" strokeWidth="3" strokeLinecap="round" />
            </>
          )}

          {/* EXPRESION 3: CANSADO / RAM EXIGIDA */}
          {estado === 'cansado' && (
            <>
              {/* Ojos semi cerrados */}
              <line x1="21" y1="33" x2="34" y2="35" stroke="#f59e0b" strokeWidth="3" strokeLinecap="round" />
              <path d="M 22 35 A 5.5 5.5 0 0 0 33 35" fill="#f59e0b" />
              <line x1="59" y1="33" x2="46" y2="35" stroke="#f59e0b" strokeWidth="3" strokeLinecap="round" />
              <path d="M 47 35 A 5.5 5.5 0 0 0 58 35" fill="#f59e0b" />
              {/* Boca ondulada de cansancio */}
              <path d="M 28 52 Q 34 48, 40 52 Q 46 56, 52 52" fill="none" stroke="#f59e0b" strokeWidth="2.8" strokeLinecap="round" />
            </>
          )}

          {/* EXPRESION 4: ACALORADO (CON GOTAS DE SUDOR ANIMADAS) */}
          {estado === 'acalorado' && (
            <>
              {/* Ojos apretados (> <) */}
              <path d="M 22 29 L 33 34 L 22 39" fill="none" stroke="#ef4444" strokeWidth="3.2" strokeLinecap="round" strokeLinejoin="round" />
              <path d="M 58 29 L 47 34 L 58 39" fill="none" stroke="#ef4444" strokeWidth="3.2" strokeLinecap="round" strokeLinejoin="round" />
              {/* Boca abierta jadeando */}
              <ellipse cx="40" cy="52" rx="9" ry="6.5" fill="rgba(239, 68, 68, 0.25)" stroke="#ef4444" strokeWidth="2.8" />
              {/* Gotas de sudor cayendo */}
              <path
                d="M 63 20 C 66 25, 66 29, 63 29 C 60 29, 60 25, 63 20 Z"
                fill="#38bdf8"
                style={{ animation: 'harvisSweatDrop 1.1s ease-in infinite' }}
              />
              <path
                d="M 16 24 C 18.5 28, 18.5 31, 16 31 C 13.5 31, 13.5 28, 16 24 Z"
                fill="#38bdf8"
                style={{ animation: 'harvisSweatDrop 1.4s ease-in 0.4s infinite' }}
              />
            </>
          )}

          {/* EXPRESION 5: TRISTE / DESCONECTADO */}
          {estado === 'desconectado' && (
            <>
              {/* Cejas tristes y ojos apagados */}
              <line x1="21" y1="29" x2="33" y2="25" stroke="#94a3b8" strokeWidth="2.4" strokeLinecap="round" />
              <line x1="59" y1="29" x2="47" y2="25" stroke="#94a3b8" strokeWidth="2.4" strokeLinecap="round" />
              <circle cx="28" cy="35" r="3.5" fill="#94a3b8" />
              <circle cx="52" cy="35" r="3.5" fill="#94a3b8" />
              {/* Boca triste invertida */}
              <path d="M 27 56 Q 40 45, 53 56" fill="none" stroke="#94a3b8" strokeWidth="3.2" strokeLinecap="round" />
            </>
          )}
        </svg>
      </div>

      {/* Texto Descriptivo del Animo */}
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: '0.74rem', fontWeight: 800, color: actual.color, letterSpacing: '0.05em' }}>
          {actual.titulo}
        </div>
        <div style={{ fontSize: '0.68rem', color: '#e2e8f0', marginTop: '2px', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
          {actual.frase}
        </div>
      </div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/PcMoodAvatar.tsx" -Text $moodAvatarCode

# ==============================================================================
# 2. INTEGRAR PcMoodAvatar EN SystemMonitorModal.tsx (COMPLETO SIN MINIMIZAR)
# ==============================================================================
$modalFullCode = @'
import { useState, useEffect } from 'react';
import { createPortal } from 'react-dom';
import { useHardwareTelemetry } from '../telemetry/useHardwareTelemetry';
import { PcTowerTwin } from '../telemetry/PcTowerTwin';
import { PcMoodAvatar } from '../telemetry/PcMoodAvatar';
import { AreaChart, RadialGauge } from '../telemetry/TelemetryCharts';
import { ProcessManagerCard } from '../telemetry/ProcessManagerCard';
import { voice } from '../../utils/voiceEngine';

interface SystemMonitorModalProps {
  abierto: boolean;
  onClose: () => void;
}

export function SystemMonitorModal({ abierto, onClose }: SystemMonitorModalProps) {
  const {
    data,
    procesos,
    conectado,
    hostActivo,
    limpiandoRam,
    pausado,
    setPausado,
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
    reconectar,
  } = useHardwareTelemetry(abierto);

  const [rotarHorizontalManual, setRotarHorizontalManual] = useState(false);
  const [pantallaCompleta, setPantallaCompleta] = useState(false);
  const [esPaisajeNativo, setEsPaisajeNativo] = useState(false);

  useEffect(() => {
    if (!abierto) return;
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = prev;
    };
  }, [abierto]);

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

  const modoActividad =
    simularTurbo || (gpuPct >= 65 && cpuPct >= 50)
      ? 'GAMING / RENDER PESADO'
      : gpuPct >= 45
      ? 'ACELERACI\u00d3N GR\u00c1FICA'
      : cpuPct >= 45
      ? 'MULTITAREA INTENSIVA'
      : 'REPOSO OPTIMIZADO';

  const colorNivel = (pct: number) => (pct >= 85 ? '#ef4444' : pct >= 65 ? '#f59e0b' : '#10b981');
  const colorChasis = simularTurbo || tempMax >= 80 ? '#ef4444' : cpuPct >= 65 ? '#f59e0b' : '#38bdf8';
  const saludScore = Math.max(15, Math.round(100 - tempMax * 0.3 - cpuPct * 0.25 - ramPct * 0.15));
  const vramPct = data?.gpu?.vram_total_mb ? Math.round(((data.gpu.vram_usada_mb || 0) / data.gpu.vram_total_mb) * 100) : 20;
  const maxNet = Math.max(10, ...histNetDl, ...histNetUl);
  const pingMs = data?.ping_ms ?? 0;
  const colorPing = pingMs === 0 ? '#94a3b8' : pingMs < 65 ? '#10b981' : pingMs < 150 ? '#f59e0b' : '#ef4444';

  const leerResumenPorVoz = () => {
    const msg = `Estado del equipo: ${modoActividad}. Procesador al ${Math.round(cpuPct)} por ciento, gr\u00e1fica al ${Math.round(gpuPct)} por ciento con ${Math.round(tempGpu)} grados, y memoria RAM al ${Math.round(ramPct)} por ciento.`;
    voice.hablar(msg, true);
  };

  const descargarReporte = () => {
    const lineas = [
      '=== GEMELO DIGITAL & TELEMETRIA PC - H.A.R.V.I.S. ===',
      `Fecha: ${new Date().toLocaleString('es-CL')}`,
      `Estado: ${modoActividad} | Salud: ${saludScore}/100 | Encendido: ${data?.uptime || 'N/D'} | Ping: ${pingMs} ms`,
      `CPU: ${cpuPct}% (Pico max: ${picos.cpu}%) | Temp CPU: ${tempCpu} C`,
      `GPU: ${data?.gpu?.nombre || 'N/D'} (${gpuPct}% | Pico max: ${picos.gpu}% | Temp: ${tempGpu} C)`,
      `RAM: ${ramPct}% (${data?.ram_usada_gb ?? 0}/${data?.ram_total_gb ?? 0} GB | Pico max: ${picos.ram}%)`,
      `Almacenamiento Libre: ${data?.almacenamiento_libre_gb ?? 0} / ${data?.almacenamiento_total_gb ?? 0} GB`,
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
        background: 'rgba(3, 5, 9, 0.94)',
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
                background: 'linear-gradient(180deg, #0b101b 0%, #05070c 100%)',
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
                maxWidth: pantallaCompleta ? '100vw' : esPaisajeNativo ? '1140px' : '950px',
                height: pantallaCompleta ? '100dvh' : 'min(94dvh, 880px)',
                background: 'linear-gradient(180deg, #0b101b 0%, #05070c 100%)',
                border: `1px solid ${colorChasis}`,
                borderRadius: pantallaCompleta ? '0px' : '18px',
                boxShadow: '0 25px 90px rgba(0,0,0,0.95)',
                display: 'flex',
                flexDirection: 'column',
                padding: 'clamp(0.7rem, 2vw, 1.15rem)',
                gap: '0.6rem',
                overflow: 'hidden',
                boxSizing: 'border-box',
              }
        }
      >
        {/* Cabecera Ejecutiva */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.45rem', flexWrap: 'wrap', flexShrink: 0 }}>
          <div>
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
              <span style={{ fontSize: '0.86rem', fontWeight: 800, letterSpacing: '0.08em', color: colorChasis }}>
                GEMELO DIGITAL PC &middot; TIEMPO REAL (60 FPS)
              </span>
              <span style={{ fontSize: '0.62rem', padding: '2px 7px', borderRadius: '999px', background: 'rgba(56,189,248,0.14)', border: '1px solid rgba(56,189,248,0.35)', color: '#38bdf8', fontWeight: 700 }}>
                {modoActividad}
              </span>
            </div>
            <div style={{ fontSize: '0.67rem', color: hostActivo && conectado ? '#10b981' : '#f59e0b', marginTop: '2px' }}>
              {hostActivo && data ? (
                <>
                  Salud: <strong>{saludScore}/100</strong> &middot; Encendido: {data.uptime} &middot; Ping:{' '}
                  <strong style={{ color: colorPing }}>{pingMs} ms</strong>
                </>
              ) : (
                'Sincronizando puente Windows...'
              )}
            </div>
          </div>

          <div style={{ display: 'flex', gap: '0.32rem', flexWrap: 'wrap', alignItems: 'center' }}>
            {!hostActivo && (
              <button type="button" onClick={reconectar} style={{ padding: '0.35rem 0.6rem', borderRadius: '8px', background: '#f59e0b', border: 'none', color: '#090d16', fontSize: '0.67rem', fontWeight: 800, cursor: 'pointer' }}>
                Reconectar
              </button>
            )}
            <button type="button" onClick={leerResumenPorVoz} style={{ padding: '0.35rem 0.6rem', borderRadius: '8px', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}>
              Leer Estado
            </button>
            <button type="button" onClick={() => setPausado(!pausado)} style={{ padding: '0.35rem 0.6rem', borderRadius: '8px', background: pausado ? '#f59e0b' : '#161f2e', border: '1px solid #334155', color: pausado ? '#090d16' : '#e2e8f0', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}>
              {pausado ? 'Reanudar' : 'Pausar'}
            </button>
            <button type="button" onClick={() => setPantallaCompleta(!pantallaCompleta)} style={{ padding: '0.35rem 0.6rem', borderRadius: '8px', background: '#161f2e', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}>
              {pantallaCompleta ? 'Ventana' : 'Full'}
            </button>
            <button type="button" onClick={() => setRotarHorizontalManual(!rotarHorizontalManual)} style={{ padding: '0.35rem 0.6rem', borderRadius: '8px', background: rotarHorizontalManual ? 'var(--accent)' : '#161f2e', border: '1px solid var(--accent)', color: rotarHorizontalManual ? '#0b0e14' : 'var(--accent)', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}>
              {rotarHorizontalManual ? 'Vertical' : 'Girar'}
            </button>
            <button type="button" onClick={() => setSimularTurbo(!simularTurbo)} style={{ padding: '0.35rem 0.6rem', borderRadius: '8px', background: simularTurbo ? '#ef4444' : '#161f2e', border: '1px solid #ef4444', color: simularTurbo ? '#fff' : '#f87171', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}>
              {simularTurbo ? 'Stop' : 'Turbo'}
            </button>
            <button type="button" onClick={() => { const n = !alertaSonora; setAlertaSonora(n); if (n) emitirSonidoAlerta(); }} style={{ padding: '0.35rem 0.6rem', borderRadius: '8px', background: alertaSonora ? 'rgba(16,185,129,0.16)' : '#161f2e', border: `1px solid ${alertaSonora ? '#10b981' : '#334155'}`, color: alertaSonora ? '#10b981' : '#94a3b8', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}>
              Alarma: {alertaSonora ? 'ON' : 'OFF'}
            </button>
            <button type="button" onClick={descargarReporte} style={{ padding: '0.35rem 0.6rem', borderRadius: '8px', background: 'rgba(56,189,248,0.16)', border: '1px solid rgba(56,189,248,0.45)', color: '#38bdf8', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}>
              Reporte
            </button>
            <button type="button" onClick={onClose} style={{ padding: '0.35rem 0.68rem', borderRadius: '8px', background: '#1e293b', border: '1px solid #334155', color: '#f8fafc', fontSize: '0.69rem', fontWeight: 700, cursor: 'pointer' }}>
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
            gap: '0.65rem',
            alignContent: 'start',
            paddingRight: '2px',
          }}
        >
          {/* Columna Izquierda: Avatar Emocional + Torre 3D + Gauges + Picos */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
            <PcMoodAvatar
              hostActivo={hostActivo}
              cpuPct={cpuPct}
              gpuPct={gpuPct}
              ramPct={ramPct}
              tempMax={tempMax}
              simularTurbo={simularTurbo}
            />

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

            <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '11px', padding: '0.52rem 0.72rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: '0.67rem', color: '#94a3b8' }}>
              <span>
                Picos M&aacute;x: <strong style={{ color: '#e2e8f0' }}>CPU {Math.round(picos.cpu)}%</strong> &middot; <strong style={{ color: '#38bdf8' }}>GPU {Math.round(picos.gpu)}%</strong> &middot; <strong style={{ color: '#f59e0b' }}>Temp {Math.round(picos.tempMax)}&deg;C</strong>
              </span>
              <button type="button" onClick={resetearPicos} style={{ background: 'transparent', border: '1px solid #334155', borderRadius: '6px', color: '#cbd5e1', fontSize: '0.62rem', padding: '2px 6px', cursor: 'pointer' }}>
                Reset
              </button>
            </div>
          </div>

          {/* Columna Derecha: Graficos en Tiempo Real + Procesos */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: '0.58rem' }}>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.52rem' }}>
              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.65rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>HISTORIAL CPU</span>
                  <span style={{ fontWeight: 800, color: colorNivel(cpuPct) }}>{cpuPct}%</span>
                </div>
                <AreaChart valores={histCpu} color={colorNivel(cpuPct)} idGrad="liveCpuGrad" />
              </div>

              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.65rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>HISTORIAL GPU</span>
                  <span style={{ fontWeight: 800, color: '#38bdf8' }}>{gpuPct}%</span>
                </div>
                <AreaChart valores={histGpu} color="#38bdf8" idGrad="liveGpuGrad" />
              </div>
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.52rem' }}>
              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.65rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>MEMORIA RAM</span>
                  <span style={{ fontWeight: 800, color: colorNivel(ramPct) }}>{ramPct}%</span>
                </div>
                <AreaChart valores={histRam} color={colorNivel(ramPct)} idGrad="liveRamGrad" />
              </div>

              <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.65rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                  <span style={{ fontWeight: 700, color: '#e2e8f0' }}>RED (MBPS)</span>
                  <span style={{ fontWeight: 800, color: '#a855f7' }}>{data?.net_dl_mbps ?? 0} &darr;</span>
                </div>
                <AreaChart valores={histNetDl} valoresSecundarios={histNetUl} color="#a855f7" colorSec="#38bdf8" maxVal={maxNet} idGrad="liveNetGrad" />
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
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/modals/SystemMonitorModal.tsx" -Text $modalFullCode

# ==============================================================================
# 3. COPIAR AL CONTENEDOR FRONTEND Y REINICIAR
# ==============================================================================
docker cp frontend/src/components/telemetry/PcMoodAvatar.tsx harviesdos_frontend:/app/src/components/telemetry/PcMoodAvatar.tsx
docker cp frontend/src/components/modals/SystemMonitorModal.tsx harviesdos_frontend:/app/src/components/modals/SystemMonitorModal.tsx
docker compose restart frontend

Write-Host "`nAvatar de Estado Emocional (Feliz, Potencia, Cansado, Acalorado y Triste) instalado con exito!" -ForegroundColor Green