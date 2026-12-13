import { useState, useEffect, useCallback } from 'react';
import { getBackendUrls } from '../../services/config';
import { AreaChart } from './TelemetryCharts';
import type {
  PuntoHistorico,
  PromedioMensual,
  BloqueHoraHeatmap,
  SnapshotComparativo,
} from './types';

interface HistoricalTrendsPanelProps {
  cpuActual: number;
  gpuActual: number;
  ramActual: number;
  tempGpuActual: number;
  wattsActual: number;
  histCpuLive: number[];
  histTempLive: number[];
  snapshot: SnapshotComparativo | null;
  onTomarSnapshot: () => void;
  onEvento: (tipo: 'info' | 'alerta' | 'optimizacion', msg: string) => void;
}

export function HistoricalTrendsPanel({
  cpuActual,
  gpuActual,
  ramActual,
  tempGpuActual,
  wattsActual,
  histCpuLive,
  histTempLive,
  snapshot,
  onTomarSnapshot,
  onEvento,
}: HistoricalTrendsPanelProps) {
  const [rango, setRango] = useState<'24h' | '30d' | '12m'>('24h');
  const [metrica, setMetrica] = useState<'cpu' | 'gpu' | 'temp_gpu' | 'ram'>('temp_gpu');
  const [serie, setSerie] = useState<PuntoHistorico[]>([]);
  const [promedioMensual, setPromedioMensual] = useState<PromedioMensual>({
    cpu: 22,
    gpu: 18,
    ram: 70,
    temp_cpu: 41,
    temp_gpu: 43,
    watts: 105,
  });
  const [heatmap, setHeatmap] = useState<BloqueHoraHeatmap[]>([]);
  const [cargando, setCargando] = useState(false);

  const cargarHistorial = useCallback(async (r: '24h' | '30d' | '12m') => {
    setCargando(true);
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/remoto/historial?rango=${r}`);
      const json = await res.json();
      if (json.ok) {
        setSerie(json.serie || []);
        if (json.promedio_mensual) setPromedioMensual(json.promedio_mensual);
        if (json.heatmap_24h) setHeatmap(json.heatmap_24h);
      }
    } catch {
    } finally {
      setCargando(false);
    }
  }, []);

  useEffect(() => {
    cargarHistorial(rango);
  }, [rango, cargarHistorial]);

  const limpiarHistorialDb = async () => {
    try {
      const { apiUrl } = getBackendUrls();
      await fetch(`${apiUrl}/remoto/historial`, { method: 'DELETE' });
      onEvento('optimizacion', 'Base de datos histÃ³rica reiniciada');
      cargarHistorial(rango);
    } catch {}
  };

  const exportarCsv = () => {
    const cab = 'Periodo,CPU_Pct,GPU_Pct,RAM_Pct,Temp_CPU_C,Temp_GPU_C,Pico_Temp_C,Watts';
    const filas = serie.map(
      (s) => `${s.etiqueta},${s.cpu},${s.gpu},${s.ram},${s.temp_cpu},${s.temp_gpu},${s.pico_temp},${s.watts}`
    );
    const blob = new Blob([[cab, ...filas].join('\n')], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `historial_pc_${rango}_${Date.now()}.csv`;
    a.click();
    URL.revokeObjectURL(url);
    onEvento('info', `Historial (${rango}) exportado a CSV para Excel`);
  };

  const exportarJson = () => {
    const payload = { rango, exportado_en: new Date().toISOString(), promedio_mensual: promedioMensual, datos: serie };
    const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `historial_pc_${rango}_${Date.now()}.json`;
    a.click();
    URL.revokeObjectURL(url);
    onEvento('info', `Historial (${rango}) exportado en formato JSON`);
  };

  const valoresPrincipal = serie.map((s) => Number(s[metrica] || 0));
  const valorBase = Number(promedioMensual[metrica] || 40);
  const lineaBaseMensual = Array(Math.max(2, valoresPrincipal.length)).fill(valorBase);

  const minSerie = valoresPrincipal.length ? Math.min(...valoresPrincipal) : 0;
  const maxSerie = valoresPrincipal.length ? Math.max(...valoresPrincipal) : 0;
  const avgSerie = valoresPrincipal.length
    ? (valoresPrincipal.reduce((a, b) => a + b, 0) / valoresPrincipal.length).toFixed(1)
    : '0';

  const valorActualMetrica =
    metrica === 'cpu' ? cpuActual : metrica === 'gpu' ? gpuActual : metrica === 'ram' ? ramActual : tempGpuActual;
  const diferenciaVsMes = (valorActualMetrica - valorBase).toFixed(1);

  const colorMetrica =
    metrica === 'cpu' ? '#10b981' : metrica === 'gpu' ? '#38bdf8' : metrica === 'ram' ? '#f59e0b' : '#ef4444';

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '0.65rem' }}>
      {/* Barra de Rango Temporal + Exportacion */}
      <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.5rem' }}>
        <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap' }}>
          {[
            { id: '24h', label: 'Diario (24h)' },
            { id: '30d', label: 'Mensual (30d)' },
            { id: '12m', label: 'Anual (12 Meses)' },
          ].map((r) => (
            <button
              key={r.id}
              type="button"
              onClick={() => setRango(r.id as typeof rango)}
              style={{
                padding: '0.38rem 0.75rem',
                borderRadius: '8px',
                background: rango === r.id ? 'var(--accent)' : '#161f2e',
                color: rango === r.id ? '#090d16' : '#cbd5e1',
                border: 'none',
                fontSize: '0.71rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              {r.label}
            </button>
          ))}
        </div>

        <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap' }}>
          <button type="button" onClick={exportarCsv} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: 'rgba(16,185,129,0.16)', border: '1px solid rgba(16,185,129,0.45)', color: '#10b981', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
            Exportar CSV
          </button>
          <button type="button" onClick={exportarJson} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: 'rgba(56,189,248,0.16)', border: '1px solid rgba(56,189,248,0.45)', color: '#38bdf8', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
            Exportar JSON
          </button>
          <button type="button" onClick={limpiarHistorialDb} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: '#1e293b', border: '1px solid #334155', color: '#94a3b8', fontSize: '0.68rem', cursor: 'pointer' }}>
            Reiniciar BD
          </button>
        </div>
      </div>

      {/* Grafico Principal Comparativo: Hoy vs Promedio Mensual */}
      <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.8rem', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.4rem' }}>
          <div>
            <div style={{ fontSize: '0.75rem', fontWeight: 800, color: '#f1f5f9' }}>
              COMPORTAMIENTO HIST&Oacute;RICO VS. PROMEDIO MENSUAL {cargando ? '(Cargando...)' : ''}
            </div>
            <div style={{ fontSize: '0.67rem', color: '#94a3b8' }}>
              L&iacute;nea continua: {rango.toUpperCase()} &middot; L&iacute;nea punteada: Promedio 30 d&iacute;as ({valorBase}
              {metrica === 'temp_gpu' ? '\u00b0C' : '%'}) &middot; Diferencia actual:{' '}
              <strong style={{ color: Number(diferenciaVsMes) > 8 ? '#ef4444' : '#10b981' }}>
                {Number(diferenciaVsMes) > 0 ? `+${diferenciaVsMes}` : diferenciaVsMes}
                {metrica === 'temp_gpu' ? '\u00b0C' : '%'}
              </strong>
            </div>
          </div>

          <div style={{ display: 'flex', gap: '4px' }}>
            {[
              { id: 'temp_gpu', label: 'Temp GPU (\u00b0C)' },
              { id: 'cpu', label: 'CPU (%)' },
              { id: 'gpu', label: 'GPU (%)' },
              { id: 'ram', label: 'RAM (%)' },
            ].map((m) => (
              <button
                key={m.id}
                type="button"
                onClick={() => setMetrica(m.id as typeof metrica)}
                style={{
                  padding: '3px 8px',
                  borderRadius: '6px',
                  fontSize: '0.65rem',
                  fontWeight: 700,
                  background: metrica === m.id ? colorMetrica : '#161f2e',
                  color: metrica === m.id ? '#090d16' : '#cbd5e1',
                  border: 'none',
                  cursor: 'pointer',
                }}
              >
                {m.label}
              </button>
            ))}
          </div>
        </div>

        <AreaChart
          valores={valoresPrincipal.length > 1 ? valoresPrincipal : [valorBase, valorActualMetrica]}
          valoresSecundarios={lineaBaseMensual}
          color={colorMetrica}
          colorSec="#94a3b8"
          maxVal={100}
          idGrad="histCompGrad"
        />

        {/* Etiquetas del eje X */}
        {serie.length > 1 && (
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.62rem', color: '#64748b' }}>
            <span>{serie[0].etiqueta}</span>
            <span>{serie[Math.floor(serie.length / 2)].etiqueta}</span>
            <span>{serie[serie.length - 1].etiqueta}</span>
          </div>
        )}

        {/* Tarjetas Resumen Min / Promedio / Max */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.45rem', marginTop: '2px' }}>
          <div style={{ background: '#090e17', padding: '0.5rem', borderRadius: '9px', border: '1px solid #1e293b', textAlign: 'center' }}>
            <div style={{ fontSize: '0.62rem', color: '#94a3b8' }}>M&Iacute;NIMO ({rango.toUpperCase()})</div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, color: '#10b981' }}>
              {minSerie}{metrica === 'temp_gpu' ? '\u00b0C' : '%'}
            </div>
          </div>
          <div style={{ background: '#090e17', padding: '0.5rem', borderRadius: '9px', border: '1px solid #1e293b', textAlign: 'center' }}>
            <div style={{ fontSize: '0.62rem', color: '#94a3b8' }}>PROMEDIO ({rango.toUpperCase()})</div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, color: '#38bdf8' }}>
              {avgSerie}{metrica === 'temp_gpu' ? '\u00b0C' : '%'}
            </div>
          </div>
          <div style={{ background: '#090e17', padding: '0.5rem', borderRadius: '9px', border: '1px solid #1e293b', textAlign: 'center' }}>
            <div style={{ fontSize: '0.62rem', color: '#94a3b8' }}>PICO M&Aacute;XIMO</div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, color: '#f59e0b' }}>
              {maxSerie}{metrica === 'temp_gpu' ? '\u00b0C' : '%'}
            </div>
          </div>
        </div>
      </div>

      {/* Grid Inferior: Mapa de Calor 24h + Correlacion Carga vs Temp + Snapshot Antes/Ahora */}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(280px, 1fr))', gap: '0.65rem' }}>
        {/* Mapa de Calor Horario (24 Bloques) */}
        <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem' }}>
          <div style={{ fontSize: '0.72rem', fontWeight: 800, color: '#e2e8f0', marginBottom: '6px' }}>
            MAPA DE CALOR DIARIO POR HORA (00H - 23H)
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(8, 1fr)', gap: '4px' }}>
            {heatmap.map((b) => {
              const bg =
                b.temp >= 65
                  ? 'rgba(239, 68, 68, 0.75)'
                  : b.temp >= 48
                  ? 'rgba(245, 158, 11, 0.65)'
                  : 'rgba(16, 185, 129, 0.35)';
              return (
                <div
                  key={b.hora}
                  title={`${b.hora}: Promedio ${b.temp}\u00b0C | CPU ${b.cpu}%`}
                  style={{
                    padding: '5px 2px',
                    borderRadius: '6px',
                    background: bg,
                    border: '1px solid rgba(255,255,255,0.08)',
                    textAlign: 'center',
                    fontSize: '0.6rem',
                    fontWeight: 700,
                    color: '#f8fafc',
                  }}
                >
                  <div>{b.hora}</div>
                  <div style={{ fontSize: '0.56rem', opacity: 0.9 }}>{Math.round(b.temp)}&deg;</div>
                </div>
              );
            })}
          </div>
        </div>

        {/* Comparador Dual Carga CPU vs Temperatura + Snapshot Antes vs Ahora */}
        <div style={{ display: 'flex', flexDirection: 'column', gap: '0.6rem' }}>
          <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
              <span style={{ fontWeight: 800, color: '#e2e8f0' }}>CORRELACI&Oacute;N CARGA CPU VS. TEMP (&deg;C)</span>
              <span style={{ color: '#38bdf8', fontSize: '0.65rem' }}>Verde: CPU &middot; Punteada: &deg;C</span>
            </div>
            <AreaChart
              valores={histCpuLive}
              valoresSecundarios={histTempLive}
              color="#10b981"
              colorSec="#ef4444"
              maxVal={100}
              idGrad="corrDualGrad"
            />
          </div>

          {/* Snapshot Antes vs Ahora */}
          <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem' }}>
            <div style={{ fontSize: '0.68rem', color: '#cbd5e1' }}>
              <div style={{ fontWeight: 800, color: 'var(--accent)' }}>COMPARADOR ANTES VS. AHORA</div>
              {snapshot ? (
                <div style={{ marginTop: '2px' }}>
                  Base ({snapshot.hora}): CPU {snapshot.cpu}% &rarr; <strong>{cpuActual}%</strong> &middot; Temp {snapshot.tempGpu}&deg;C &rarr; <strong>{tempGpuActual}&deg;C</strong> &middot; {snapshot.watts}W &rarr; <strong>{wattsActual}W</strong>
                </div>
              ) : (
                <div style={{ color: '#94a3b8' }}>Guarda una foto del estado actual antes de jugar o abrir apps.</div>
              )}
            </div>
            <button
              type="button"
              onClick={onTomarSnapshot}
              style={{ flexShrink: 0, padding: '0.42rem 0.72rem', borderRadius: '8px', background: 'var(--accent)', border: 'none', color: '#090d16', fontSize: '0.68rem', fontWeight: 800, cursor: 'pointer' }}
            >
              {snapshot ? 'Actualizar Foto' : 'Tomar Snapshot'}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}