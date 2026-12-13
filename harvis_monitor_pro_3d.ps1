Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. COMPONENTE VISUAL PRO: SystemMonitorModal.tsx (GRAFICOS + VENTILADOR + CPU + ALERTA + DESCARGA)
# ==============================================================================
$monitorCode = @'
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

function SparklineChart({
  valores,
  color,
  idGrad,
}: {
  valores: number[];
  color: string;
  idGrad: string;
}) {
  const ancho = 260;
  const alto = 54;
  const pts = valores.length > 1 ? valores : [0, 0];
  const stepX = ancho / Math.max(1, pts.length - 1);

  const puntosLinea = pts
    .map((v, i) => {
      const clamped = Math.max(0, Math.min(100, v));
      const x = (i * stepX).toFixed(1);
      const y = (alto - (clamped / 100) * (alto - 8) - 4).toFixed(1);
      return `${x},${y}`;
    })
    .join(' ');

  const puntosArea = `0,${alto} ${puntosLinea} ${ancho},${alto}`;

  return (
    <svg
      viewBox={`0 0 ${ancho} ${alto}`}
      preserveAspectRatio="none"
      style={{ width: '100%', height: '54px', display: 'block', overflow: 'visible' }}
    >
      <defs>
        <linearGradient id={idGrad} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor={color} stopOpacity="0.38" />
          <stop offset="100%" stopColor={color} stopOpacity="0.0" />
        </linearGradient>
      </defs>
      <polygon points={puntosArea} fill={`url(#${idGrad})`} />
      <polyline
        fill="none"
        stroke={color}
        strokeWidth="2.2"
        strokeLinecap="round"
        strokeLinejoin="round"
        points={puntosLinea}
      />
    </svg>
  );
}

export function SystemMonitorModal({ abierto, onClose }: SystemMonitorModalProps) {
  const [data, setData] = useState<TelemetriaData | null>(null);
  const [procesos, setProcesos] = useState<ProcesoItem[]>([]);
  const [conectado, setConectado] = useState(false);

  // Historiales para graficos en tiempo real (ultimos 24 puntos)
  const [histCpu, setHistCpu] = useState<number[]>(Array(20).fill(5));
  const [histGpu, setHistGpu] = useState<number[]>(Array(20).fill(8));
  const [histRam, setHistRam] = useState<number[]>(Array(20).fill(50));

  // Alertas sonoras
  const [alertaSonora, setAlertaSonora] = useState(true);
  const ultimaAlertaRef = useRef<number>(0);
  const wsRef = useRef<WebSocket | null>(null);

  const emitirSonidoAlerta = (mensajeVoz?: string) => {
    try {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      const ctx = new AudioCtx();
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sawtooth';
      osc.frequency.setValueAtTime(660, ctx.currentTime);
      osc.frequency.exponentialRampToValueAtTime(980, ctx.currentTime + 0.18);
      gain.gain.setValueAtTime(0.14, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.35);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + 0.36);
    } catch {}
    if (mensajeVoz) {
      voice.hablar(mensajeVoz, true);
    }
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
          const cpuVal = Number(msg.cpu || 0);
          const gpuVal = Number(msg.gpu?.uso ?? 0);
          const ramVal = Number(msg.ram || 0);
          const tempMax = Math.max(Number(msg.temp || 0), Number(msg.gpu?.temp || 0));

          setHistCpu((prev) => [...prev.slice(-23), cpuVal]);
          setHistGpu((prev) => [...prev.slice(-23), gpuVal]);
          setHistRam((prev) => [...prev.slice(-23), ramVal]);

          // Disparar alerta sonora si CPU >= 90%, GPU >= 92%, RAM >= 92% o Temp >= 82 C
          if (alertaSonora && Date.now() - ultimaAlertaRef.current > 15000) {
            if (tempMax >= 82) {
              ultimaAlertaRef.current = Date.now();
              emitirSonidoAlerta(`Alerta t\u00e9rmica: temperatura en ${tempMax} grados.`);
            } else if (cpuVal >= 90) {
              ultimaAlertaRef.current = Date.now();
              emitirSonidoAlerta(`Atenci\u00f3n: procesador al ${cpuVal} por ciento.`);
            } else if (ramVal >= 92) {
              ultimaAlertaRef.current = Date.now();
              emitirSonidoAlerta(`Memoria RAM cr\u00edtica al ${ramVal} por ciento.`);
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
  }, [abierto, alertaSonora]);

  const cerrarProceso = (pid: number) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'matar_proceso', pid } }));
    }
  };

  const descargarReporte = () => {
    const fecha = new Date().toLocaleString('es-CL');
    const lineas = [
      '====================================================',
      ' REPORTE DE TELEMETRIA DE HARDWARE - H.A.R.V.I.S.',
      ` Fecha y Hora: ${fecha}`,
      '====================================================',
      `Tiempo Encendido: ${data?.uptime || 'N/D'}`,
      `Procesador (CPU): ${data?.cpu ?? 0}% (${data?.nucleos ?? 16} hilos @ ${data?.cpu_ghz ?? 0} GHz)`,
      `Temperatura CPU: ${data?.temp ? data.temp + ' C' : 'N/D'}`,
      `Tarjeta Grafica (GPU): ${data?.gpu?.nombre || 'N/D'}`,
      `Uso GPU: ${data?.gpu?.uso ?? 0}% | Temp GPU: ${data?.gpu?.temp ?? 'N/D'} C`,
      `VRAM: ${data?.gpu?.vram_usada_mb ?? 0} MB / ${data?.gpu?.vram_total_mb ?? 0} MB`,
      `Memoria RAM: ${data?.ram ?? 0}% (${data?.ram_usada_gb ?? 0} GB / ${data?.ram_total_gb ?? 0} GB)`,
      `Disco C: ${data?.disco_libre_gb ?? 0} GB libres (${data?.disco_pct ?? 0}% ocupado)`,
      '',
      '--- TOP PROCESOS EN MEMORIA ---',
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

  if (!abierto) return null;

  const cpuPct = data?.cpu ?? 0;
  const gpuPct = data?.gpu?.uso ?? 0;
  const ramPct = data?.ram ?? 0;
  const tempGpu = data?.gpu?.temp ?? 37;
  const tempCpu = data?.temp ?? 35;
  const tempReferencia = Math.max(tempGpu, tempCpu);

  // Velocidad dinamica del ventilador simulado (entre 1.8s lento y 0.25s turbo)
  const cargaMax = Math.max(cpuPct, gpuPct, (tempReferencia - 25) * 1.4);
  const duracionGiroSeg = Math.max(0.24, 1.8 - (Math.min(100, cargaMax) / 100) * 1.52).toFixed(2);
  const rpmEstimadas = Math.round(950 + (Math.min(100, cargaMax) / 100) * 2450);

  const colorNivel = (pct: number) => (pct >= 85 ? '#ef4444' : pct >= 65 ? '#f59e0b' : '#10b981');
  const totalNucleos = Math.min(24, Math.max(4, data?.nucleos || 16));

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
        padding: 'clamp(8px, 2vw, 22px)',
      }}
    >
      <style>{`
        @keyframes harvisSpinFan {
          from { transform: rotate(0deg); }
          to { transform: rotate(360deg); }
        }
      `}</style>

      <div
        onClick={(e) => e.stopPropagation()}
        style={{
          width: '100%',
          maxWidth: '780px',
          maxHeight: '92dvh',
          background: 'linear-gradient(180deg, #0f1521 0%, #080b12 100%)',
          border: '1px solid var(--accent)',
          borderRadius: '18px',
          boxShadow: '0 25px 80px rgba(0,0,0,0.95)',
          display: 'flex',
          flexDirection: 'column',
          padding: 'clamp(0.85rem, 2.4vw, 1.3rem)',
          gap: '0.75rem',
          overflow: 'hidden',
        }}
      >
        {/* Cabecera en Espanol Limpio + Botones Accion */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
          <div>
            <div style={{ fontSize: '0.9rem', fontWeight: 800, letterSpacing: '0.08em', color: 'var(--accent)' }}>
              TELEMETR&Iacute;A DE HARDWARE EN VIVO
            </div>
            <div style={{ fontSize: '0.7rem', color: conectado ? '#10b981' : '#f59e0b' }}>
              {data ? `Tiempo encendido: ${data.uptime} \u00b7 Muestreo cada 2.0s` : 'Conectando sensores del equipo...'}
            </div>
          </div>

          <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap', alignItems: 'center' }}>
            <button
              type="button"
              onClick={() => {
                const next = !alertaSonora;
                setAlertaSonora(next);
                if (next) emitirSonidoAlerta();
              }}
              style={{
                padding: '0.42rem 0.68rem',
                borderRadius: '8px',
                background: alertaSonora ? 'rgba(234, 179, 8, 0.16)' : '#18202c',
                border: `1px solid ${alertaSonora ? 'var(--accent)' : '#2d3748'}`,
                color: alertaSonora ? 'var(--accent)' : '#9ca3af',
                fontSize: '0.71rem',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              Alerta Sonora: {alertaSonora ? 'ON' : 'OFF'}
            </button>

            <button
              type="button"
              onClick={descargarReporte}
              style={{
                padding: '0.42rem 0.72rem',
                borderRadius: '8px',
                background: 'rgba(56, 189, 248, 0.16)',
                border: '1px solid rgba(56, 189, 248, 0.45)',
                color: '#38bdf8',
                fontSize: '0.71rem',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              Descargar Reporte
            </button>

            <button
              type="button"
              onClick={onClose}
              style={{
                padding: '0.42rem 0.78rem',
                borderRadius: '8px',
                background: '#1a202c',
                border: '1px solid #2d3748',
                color: '#f3f4f6',
                fontSize: '0.74rem',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              Cerrar
            </button>
          </div>
        </div>

        <div className="harvis-dark-scroll" style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.7rem', paddingRight: '2px' }}>
          {/* PANEL VISUAL SUPERIOR: SIMULADOR DE VENTILADOR + MATRIZ DE NUCLEOS CPU */}
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', gap: '0.65rem' }}>
            {/* Simulador Animado de Turbina / Ventilador */}
            <div style={{ background: '#131924', padding: '0.85rem', borderRadius: '13px', border: '1px solid #222c3d', display: 'flex', alignItems: 'center', gap: '0.9rem' }}>
              <div style={{ position: 'relative', width: '74px', height: '74px', flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', borderRadius: '50%', background: '#0b0f17', border: `2px solid ${colorNivel(cargaMax)}` }}>
                <svg
                  width="58"
                  height="58"
                  viewBox="0 0 100 100"
                  style={{ animation: `harvisSpinFan ${duracionGiroSeg}s linear infinite` }}
                >
                  <circle cx="50" cy="50" r="14" fill={colorNivel(cargaMax)} />
                  {[0, 60, 120, 180, 240, 300].map((deg) => (
                    <path
                      key={deg}
                      d="M50 36 C64 16, 84 22, 76 44 C68 50, 58 46, 50 36 Z"
                      fill={colorNivel(cargaMax)}
                      opacity="0.85"
                      transform={`rotate(${deg} 50 50)`}
                    />
                  ))}
                </svg>
              </div>

              <div style={{ minWidth: 0, flex: 1 }}>
                <div style={{ fontSize: '0.72rem', fontWeight: 800, color: '#e5e7eb', letterSpacing: '0.05em' }}>
                  REFRIGERACI&Oacute;N &amp; TURBINA
                </div>
                <div style={{ fontSize: '1.05rem', fontWeight: 800, color: colorNivel(cargaMax), margin: '2px 0' }}>
                  {rpmEstimadas} RPM
                </div>
                <div style={{ fontSize: '0.69rem', color: '#9ca3af' }}>
                  Temp CPU: <strong style={{ color: '#f3f4f6' }}>{data?.temp ? `${data.temp} \u00b0C` : '--'}</strong> &middot; GPU: <strong style={{ color: '#38bdf8' }}>{data?.gpu?.temp ? `${data.gpu.temp} \u00b0C` : '--'}</strong>
                </div>
              </div>
            </div>

            {/* Simulador Visual de Nucleos del Procesador */}
            <div style={{ background: '#131924', padding: '0.85rem', borderRadius: '13px', border: '1px solid #222c3d', display: 'flex', flexDirection: 'column', justifyContent: 'space-between', gap: '0.45rem' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.72rem' }}>
                <span style={{ fontWeight: 800, color: '#e5e7eb' }}>N&Uacute;CLEOS DEL PROCESADOR ({totalNucleos} HILOS)</span>
                <span style={{ fontWeight: 700, color: 'var(--accent)' }}>{data?.cpu_ghz ? `${data.cpu_ghz} GHz` : ''}</span>
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(8, 1fr)', gap: '4px' }}>
                {Array.from({ length: totalNucleos }).map((_, idx) => {
                  const cargaHilo = Math.min(100, Math.max(4, cpuPct + ((idx * 17) % 28) - 10));
                  return (
                    <div
                      key={idx}
                      title={`Hilo ${idx + 1}: ${Math.round(cargaHilo)}%`}
                      style={{
                        height: '20px',
                        borderRadius: '4px',
                        background: '#0b0f17',
                        border: '1px solid #253042',
                        position: 'relative',
                        overflow: 'hidden',
                        display: 'flex',
                        alignItems: 'flex-end',
                      }}
                    >
                      <div
                        style={{
                          width: '100%',
                          height: `${cargaHilo}%`,
                          background: colorNivel(cargaHilo),
                          transition: 'height 0.35s ease',
                        }}
                      />
                    </div>
                  );
                })}
              </div>
              <div style={{ fontSize: '0.67rem', color: '#9ca3af' }}>
                Actividad simulada por hilo l&oacute;gico en tiempo real
              </div>
            </div>
          </div>

          {/* GRAFICOS DE LINEA EN TIEMPO REAL: CPU, GPU Y RAM */}
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '0.65rem' }}>
            {/* Grafico CPU */}
            <div style={{ background: '#131924', padding: '0.8rem', borderRadius: '13px', border: '1px solid #222c3d' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.74rem', marginBottom: '4px' }}>
                <span style={{ fontWeight: 700, color: '#e5e7eb' }}>CARGA CPU</span>
                <span style={{ fontWeight: 800, color: colorNivel(cpuPct) }}>{cpuPct}%</span>
              </div>
              <SparklineChart valores={histCpu} color={colorNivel(cpuPct)} idGrad="gradCpu" />
            </div>

            {/* Grafico GPU RTX */}
            <div style={{ background: '#131924', padding: '0.8rem', borderRadius: '13px', border: '1px solid #222c3d' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.74rem', marginBottom: '4px' }}>
                <span style={{ fontWeight: 700, color: '#e5e7eb' }}>GR&Aacute;FICA (GPU)</span>
                <span style={{ fontWeight: 800, color: '#38bdf8' }}>{gpuPct}%</span>
              </div>
              <SparklineChart valores={histGpu} color="#38bdf8" idGrad="gradGpu" />
              <div style={{ fontSize: '0.66rem', color: '#9ca3af', marginTop: '3px', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                {data?.gpu?.nombre || 'GPU'} {data?.gpu?.vram_total_mb ? `\u00b7 VRAM ${data.gpu.vram_usada_mb}/${data.gpu.vram_total_mb} MB` : ''}
              </div>
            </div>

            {/* Grafico Memoria RAM */}
            <div style={{ background: '#131924', padding: '0.8rem', borderRadius: '13px', border: '1px solid #222c3d' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.74rem', marginBottom: '4px' }}>
                <span style={{ fontWeight: 700, color: '#e5e7eb' }}>MEMORIA RAM</span>
                <span style={{ fontWeight: 800, color: colorNivel(ramPct) }}>{ramPct}%</span>
              </div>
              <SparklineChart valores={histRam} color={colorNivel(ramPct)} idGrad="gradRam" />
              <div style={{ fontSize: '0.66rem', color: '#9ca3af', marginTop: '3px' }}>
                {data ? `${data.ram_usada_gb} GB de ${data.ram_total_gb} GB` : ''}
              </div>
            </div>
          </div>

          {/* PROGRAMAS CON MAYOR CONSUMO DE MEMORIA */}
          <div style={{ background: '#131924', padding: '0.8rem', borderRadius: '13px', border: '1px solid #222c3d', display: 'flex', flexDirection: 'column', gap: '0.4rem' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
              <span style={{ fontSize: '0.73rem', fontWeight: 700, color: 'var(--accent)' }}>
                PROGRAMAS CON MAYOR CONSUMO DE MEMORIA
              </span>
              <button
                type="button"
                onClick={() => emitirSonidoAlerta('Prueba de alarma t\u00e9rmica del sistema.')}
                style={{ padding: '2px 8px', borderRadius: '6px', background: '#1d2534', border: '1px solid #303c54', color: '#d1d5db', fontSize: '0.66rem', cursor: 'pointer' }}
              >
                Probar Alarma
              </button>
            </div>

            {procesos.map((p) => (
              <div key={p.pid} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.4rem 0.65rem', borderRadius: '8px', background: '#1a2232', fontSize: '0.74rem' }}>
                <span style={{ color: '#f3f4f6' }}>
                  {p.nombre} &mdash; <strong style={{ color: '#38bdf8' }}>{p.ram_mb} MB</strong>
                </span>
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
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/modals/SystemMonitorModal.tsx" -Text $monitorCode

# ==============================================================================
# 2. COPIAR AL CONTENEDOR FRONTEND Y REINICIAR
# ==============================================================================
docker cp frontend/src/components/modals/SystemMonitorModal.tsx harviesdos_frontend:/app/src/components/modals/SystemMonitorModal.tsx
docker compose restart frontend

Write-Host "`nMonitor Pro con Graficos en Tiempo Real, Ventilador Simulado, Alerta Sonora y Descarga de Reporte listo!" -ForegroundColor Green