import { useState, useEffect } from 'react';
import { createPortal } from 'react-dom';
import { useHardwareTelemetry } from '../telemetry/useHardwareTelemetry';
import { PcTowerTwin } from '../telemetry/PcTowerTwin';
import { PcMoodAvatar } from '../telemetry/PcMoodAvatar';
import { AreaChart, RadialGauge } from '../telemetry/TelemetryCharts';
import { ProcessManagerCard } from '../telemetry/ProcessManagerCard';
import { HistoricalTrendsPanel } from '../telemetry/HistoricalTrendsPanel';
import { ThermalAnalyticsCard } from '../telemetry/ThermalAnalyticsCard';
import { StorageHealthMatrix } from '../telemetry/StorageHealthMatrix';
import { SessionEventLog } from '../telemetry/SessionEventLog';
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
    histTemp,
    histNetDl,
    histNetUl,
    picos,
    alertaSonora,
    setAlertaSonora,
    simularTurbo,
    setSimularTurbo,
    umbrales,
    setUmbrales,
    snapshot,
    tomarSnapshot,
    eventos,
    registrarEvento,
    conteoPerfiles,
    emitirSonidoAlerta,
    cerrarProceso,
    liberarRam,
    resetearPicos,
    reconectar,
  } = useHardwareTelemetry(abierto);

  const [vistaActiva, setVistaActiva] = useState<'vivo' | 'historial' | 'salud'>('vivo');
  const [rotarHorizontalManual, setRotarHorizontalManual] = useState(false);
  const [pantallaCompleta, setPantallaCompleta] = useState(false);
  const [ocultarProcesos, setOcultarProcesos] = useState(false);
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
  const wattsTotal = Math.round((data?.gpu?.watts ?? 35) + 65);

  const modoActividad =
    simularTurbo || (gpuPct >= 65 && cpuPct >= 50)
      ? 'GAMING / RENDER PESADO'
      : gpuPct >= 45
      ? 'ACELERACI\u00d3N GR\u00c1FICA'
      : cpuPct >= 45
      ? 'MULTITAREA INTENSIVA'
      : 'REPOSO OPTIMIZADO';

  const colorNivel = (pct: number) => (pct >= 85 ? '#ef4444' : pct >= 65 ? '#f59e0b' : '#10b981');
  const colorChasis = simularTurbo || tempMax >= umbrales.tempC ? '#ef4444' : cpuPct >= 65 ? '#f59e0b' : '#38bdf8';
  const saludScore = Math.max(15, Math.round(100 - tempMax * 0.3 - cpuPct * 0.25 - ramPct * 0.15));
  const vramPct = data?.gpu?.vram_total_mb ? Math.round(((data.gpu.vram_usada_mb || 0) / data.gpu.vram_total_mb) * 100) : 20;
  const maxNet = Math.max(10, ...histNetDl, ...histNetUl);
  const pingMs = data?.ping_ms ?? 0;
  const colorPing = pingMs === 0 ? '#94a3b8' : pingMs < 65 ? '#10b981' : pingMs < 150 ? '#f59e0b' : '#ef4444';

  const leerResumenPorVoz = () => {
    const msg = `Estado del equipo: ${modoActividad}. Procesador al ${Math.round(cpuPct)} por ciento, gr\u00e1fica al ${Math.round(gpuPct)} por ciento con ${Math.round(tempGpu)} grados, memoria RAM al ${Math.round(ramPct)} por ciento y consumo estimado de ${wattsTotal} watts.`;
    voice.hablar(msg, true);
  };

  const descargarReporte = () => {
    const lineas = [
      '=== GEMELO DIGITAL & ANALITICA PC - H.A.R.V.I.S. ===',
      `Fecha: ${new Date().toLocaleString('es-CL')}`,
      `Estado: ${modoActividad} | Salud: ${saludScore}/100 | Encendido: ${data?.uptime || 'N/D'} | Ping: ${pingMs} ms | Consumo: ${wattsTotal}W`,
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
        padding: rotarHorizontalManual || pantallaCompleta ? '0px' : 'clamp(6px, 1.6vw, 16px)',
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
                padding: '0.7rem',
                gap: '0.55rem',
                overflow: 'hidden',
                boxSizing: 'border-box',
              }
            : {
                width: '100%',
                maxWidth: pantallaCompleta ? '100vw' : esPaisajeNativo ? '1160px' : '980px',
                height: pantallaCompleta ? '100dvh' : 'min(94dvh, 890px)',
                background: 'linear-gradient(180deg, #0b101b 0%, #05070c 100%)',
                border: `1px solid ${colorChasis}`,
                borderRadius: pantallaCompleta ? '0px' : '18px',
                boxShadow: '0 25px 90px rgba(0,0,0,0.95)',
                display: 'flex',
                flexDirection: 'column',
                padding: 'clamp(0.7rem, 1.8vw, 1.1rem)',
                gap: '0.55rem',
                overflow: 'hidden',
                boxSizing: 'border-box',
              }
        }
      >
        {/* Cabecera Ejecutiva */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.4rem', flexWrap: 'wrap', flexShrink: 0 }}>
          <div>
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.45rem', flexWrap: 'wrap' }}>
              <span style={{ fontSize: '0.85rem', fontWeight: 800, letterSpacing: '0.08em', color: colorChasis }}>
                GEMELO DIGITAL PC &middot; TIEMPO REAL (60 FPS)
              </span>
              <span style={{ fontSize: '0.61rem', padding: '2px 7px', borderRadius: '999px', background: 'rgba(56,189,248,0.14)', border: '1px solid rgba(56,189,248,0.35)', color: '#38bdf8', fontWeight: 700 }}>
                {modoActividad}
              </span>
            </div>
            <div style={{ fontSize: '0.66rem', color: hostActivo && conectado ? '#10b981' : '#f59e0b', marginTop: '2px' }}>
              {hostActivo && data ? (
                <>
                  Salud: <strong>{saludScore}/100</strong> &middot; Encendido: {data.uptime} &middot; Consumo: <strong>{wattsTotal}W</strong> &middot; Ping:{' '}
                  <strong style={{ color: colorPing }}>{pingMs} ms</strong>
                </>
              ) : (
                'Sincronizando puente Windows...'
              )}
            </div>
          </div>

          <div style={{ display: 'flex', gap: '0.3rem', flexWrap: 'wrap', alignItems: 'center' }}>
            {!hostActivo && (
              <button type="button" onClick={reconectar} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: '#f59e0b', border: 'none', color: '#090d16', fontSize: '0.66rem', fontWeight: 800, cursor: 'pointer' }}>
                Reconectar
              </button>
            )}
            <button type="button" onClick={leerResumenPorVoz} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              Leer Estado
            </button>
            <button type="button" onClick={() => setPausado(!pausado)} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: pausado ? '#f59e0b' : '#161f2e', border: '1px solid #334155', color: pausado ? '#090d16' : '#e2e8f0', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              {pausado ? 'Reanudar' : 'Pausar'}
            </button>
            <button type="button" onClick={() => setPantallaCompleta(!pantallaCompleta)} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: '#161f2e', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              {pantallaCompleta ? 'Ventana' : 'Full'}
            </button>
            <button type="button" onClick={() => setRotarHorizontalManual(!rotarHorizontalManual)} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: rotarHorizontalManual ? 'var(--accent)' : '#161f2e', border: '1px solid var(--accent)', color: rotarHorizontalManual ? '#0b0e14' : 'var(--accent)', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              {rotarHorizontalManual ? 'Vertical' : 'Girar'}
            </button>
            <button type="button" onClick={() => setSimularTurbo(!simularTurbo)} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: simularTurbo ? '#ef4444' : '#161f2e', border: '1px solid #ef4444', color: simularTurbo ? '#fff' : '#f87171', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              {simularTurbo ? 'Stop' : 'Turbo'}
            </button>
            <button type="button" onClick={() => { const n = !alertaSonora; setAlertaSonora(n); if (n) emitirSonidoAlerta(); }} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: alertaSonora ? 'rgba(16,185,129,0.16)' : '#161f2e', border: `1px solid ${alertaSonora ? '#10b981' : '#334155'}`, color: alertaSonora ? '#10b981' : '#94a3b8', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              Alarma: {alertaSonora ? 'ON' : 'OFF'}
            </button>
            <button type="button" onClick={descargarReporte} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: 'rgba(56,189,248,0.16)', border: '1px solid rgba(56,189,248,0.45)', color: '#38bdf8', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              Reporte
            </button>
            <button type="button" onClick={onClose} style={{ padding: '0.34rem 0.65rem', borderRadius: '8px', background: '#1e293b', border: '1px solid #334155', color: '#f8fafc', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
              Cerrar
            </button>
          </div>
        </div>

        {/* Selector de Sub-Vistas Modulares */}
        <div className="harvis-pills-scroll" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.4rem', overflowX: 'auto', flexShrink: 0, paddingBottom: '2px' }}>
          <div style={{ display: 'flex', gap: '0.38rem' }}>
            {[
              { id: 'vivo', label: 'Cabina 3D en Vivo' },
              { id: 'historial', label: 'Historial (Diario / Mensual / Anual)' },
              { id: 'salud', label: 'Salud T\u00e9rmica, 3 Discos & Bit\u00e1cora' },
            ].map((tab) => (
              <button
                key={tab.id}
                type="button"
                onClick={() => setVistaActiva(tab.id as typeof vistaActiva)}
                style={{
                  padding: '0.38rem 0.82rem',
                  borderRadius: '999px',
                  fontSize: '0.71rem',
                  fontWeight: 800,
                  background: vistaActiva === tab.id ? colorChasis : '#131c2b',
                  color: vistaActiva === tab.id ? '#060a12' : '#94a3b8',
                  border: `1px solid ${vistaActiva === tab.id ? colorChasis : '#223049'}`,
                  cursor: 'pointer',
                  whiteSpace: 'nowrap',
                }}
              >
                {tab.label}
              </button>
            ))}
          </div>

          {vistaActiva === 'vivo' && (
            <button
              type="button"
              onClick={() => setOcultarProcesos(!ocultarProcesos)}
              style={{ padding: '0.3rem 0.62rem', borderRadius: '7px', background: '#131c2b', border: '1px solid #223049', color: '#cbd5e1', fontSize: '0.64rem', cursor: 'pointer', whiteSpace: 'nowrap' }}
            >
              {ocultarProcesos ? 'Mostrar Procesos' : 'Cabina Limpia'}
            </button>
          )}
        </div>

        {/* Cuerpo Dinamico segun PestaÃ±a */}
        <div className="harvis-dark-scroll" style={{ flex: 1, overflowY: 'auto', paddingRight: '2px' }}>
          {vistaActiva === 'vivo' && (
            <div
              style={{
                display: 'grid',
                gridTemplateColumns: esPaisajeNativo || rotarHorizontalManual ? '1.05fr 1fr' : '1fr',
                gap: '0.65rem',
                alignContent: 'start',
              }}
            >
              {/* Columna Izquierda */}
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

                <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '11px', padding: '0.5rem 0.72rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: '0.67rem', color: '#94a3b8' }}>
                  <span>
                    Picos M&aacute;x: <strong style={{ color: '#e2e8f0' }}>CPU {Math.round(picos.cpu)}%</strong> &middot; <strong style={{ color: '#38bdf8' }}>GPU {Math.round(picos.gpu)}%</strong> &middot; <strong style={{ color: '#f59e0b' }}>Temp {Math.round(picos.tempMax)}&deg;C</strong>
                  </span>
                  <button type="button" onClick={resetearPicos} style={{ background: 'transparent', border: '1px solid #334155', borderRadius: '6px', color: '#cbd5e1', fontSize: '0.62rem', padding: '2px 6px', cursor: 'pointer' }}>
                    Reset
                  </button>
                </div>
              </div>

              {/* Columna Derecha */}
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

                {!ocultarProcesos && (
                  <ProcessManagerCard
                    procesos={procesos}
                    limpiandoRam={limpiandoRam}
                    onCerrarProceso={cerrarProceso}
                    onLiberarRam={liberarRam}
                    onProbarSirena={() => emitirSonidoAlerta('Prueba de alarma t\u00e9rmica del sistema.')}
                  />
                )}
              </div>
            </div>
          )}

          {vistaActiva === 'historial' && (
            <HistoricalTrendsPanel
              cpuActual={cpuPct}
              gpuActual={gpuPct}
              ramActual={ramPct}
              tempGpuActual={tempGpu}
              wattsActual={wattsTotal}
              histCpuLive={histCpu}
              histTempLive={histTemp}
              snapshot={snapshot}
              onTomarSnapshot={tomarSnapshot}
              onEvento={registrarEvento}
            />
          )}

          {vistaActiva === 'salud' && (
            <div style={{ display: 'flex', flexDirection: 'column', gap: '0.65rem' }}>
              <ThermalAnalyticsCard
                cpuPct={cpuPct}
                gpuPct={gpuPct}
                ramPct={ramPct}
                vramPct={vramPct}
                tempCpu={tempCpu}
                tempGpu={tempGpu}
                wattsTotal={wattsTotal}
                histTemp={histTemp}
                umbrales={umbrales}
                onChangeUmbrales={setUmbrales}
                conteoPerfiles={conteoPerfiles}
              />

              <StorageHealthMatrix
                particiones={data?.particiones || []}
                discosFisicos={data?.discos_fisicos || []}
                readMbs={data?.disco_read_mbs ?? 0}
                writeMbs={data?.disco_write_mbs ?? 0}
              />

              <SessionEventLog
                eventos={eventos}
                onLimpiar={() => registrarEvento('info', 'BitÃ¡cora reiniciada')}
              />
            </div>
          )}
        </div>
      </div>
    </div>,
    document.body
  );
}