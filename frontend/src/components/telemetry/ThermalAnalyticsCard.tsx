import type { UmbralesAlerta } from './types';

interface ThermalAnalyticsCardProps {
  cpuPct: number;
  gpuPct: number;
  ramPct: number;
  vramPct: number;
  tempCpu: number;
  tempGpu: number;
  wattsTotal: number;
  histTemp: number[];
  umbrales: UmbralesAlerta;
  onChangeUmbrales: (u: UmbralesAlerta) => void;
  conteoPerfiles: { reposo: number; trabajo: number; gaming: number };
}

export function ThermalAnalyticsCard({
  cpuPct,
  gpuPct,
  ramPct,
  vramPct,
  tempCpu,
  tempGpu,
  wattsTotal,
  histTemp,
  umbrales,
  onChangeUmbrales,
  conteoPerfiles,
}: ThermalAnalyticsCardProps) {
  const tempMax = Math.max(tempCpu, tempGpu);
  const margenSeguridad = Math.max(0, Math.round(85 - tempMax));

  // Tendencia termica ultimas muestras
  const reciente = histTemp.slice(-6);
  const antiguo = histTemp.slice(-14, -8);
  const avgRec = reciente.reduce((a, b) => a + b, 0) / Math.max(1, reciente.length);
  const avgAnt = antiguo.reduce((a, b) => a + b, 0) / Math.max(1, antiguo.length);
  const deltaTendencia = avgRec - avgAnt;
  const textoTendencia =
    deltaTendencia > 1.2 ? 'SUBIENDO' : deltaTendencia < -1.2 ? 'ENFRIANDO' : 'ESTABLE';
  const colorTendencia =
    deltaTendencia > 1.2 ? '#ef4444' : deltaTendencia < -1.2 ? '#10b981' : '#38bdf8';

  // Estabilidad / Jitter
  const varianza =
    reciente.reduce((acc, val) => acc + Math.abs(val - avgRec), 0) / Math.max(1, reciente.length);
  const estabilidadPct = Math.max(60, Math.min(100, Math.round(100 - varianza * 4)));

  // Detector de Deriva Termica (Â¿Se calienta demasiado para poca carga?)
  const derivaDetectada = cpuPct < 25 && gpuPct < 25 && tempMax >= 62;

  // Detector de Cuello de Botella en tiempo real
  const cuelloBotella =
    ramPct >= 85
      ? 'MEMORIA RAM (Considera liberar RAM o cerrar pestaÃ±as)'
      : cpuPct >= 85 && gpuPct < 55
      ? 'PROCESADOR (CPU al mÃ¡ximo limitando frames)'
      : gpuPct >= 92 && cpuPct < 60
      ? 'TARJETA GRÃFICA (RTX 5060 Ti al 100% de capacidad)'
      : vramPct >= 88
      ? 'VRAM DE VIDEO (Texturas altas saturando memoria GPU)'
      : 'EQUILIBRADO (Sin cuellos de botella activos)';

  // Presupuesto energetico estimado en Chile (~$165 CLP por kWh, estimando 6h diarias de uso similar)
  const kwhMes = ((wattsTotal * 6 * 30) / 1000).toFixed(1);
  const costoClpMes = Math.round(Number(kwhMes) * 165).toLocaleString('es-CL');

  const totalMuestras = Math.max(1, conteoPerfiles.reposo + conteoPerfiles.trabajo + conteoPerfiles.gaming);
  const pctReposo = Math.round((conteoPerfiles.reposo / totalMuestras) * 100);
  const pctTrabajo = Math.round((conteoPerfiles.trabajo / totalMuestras) * 100);
  const pctGaming = Math.max(0, 100 - pctReposo - pctTrabajo);

  return (
    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(270px, 1fr))', gap: '0.65rem' }}>
      {/* Salud Termica & Deriva */}
      <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.8rem', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <span style={{ fontSize: '0.73rem', fontWeight: 800, color: '#f1f5f9' }}>DIAGN&Oacute;STICO T&Eacute;RMICO &amp; DERIVA</span>
          <span style={{ fontSize: '0.65rem', fontWeight: 800, color: colorTendencia }}>{textoTendencia}</span>
        </div>

        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', color: '#cbd5e1' }}>
          <span>Margen hasta 85&deg;C: <strong style={{ color: '#10b981' }}>{margenSeguridad}&deg;C libres</strong></span>
          <span>Estabilidad: <strong style={{ color: '#38bdf8' }}>{estabilidadPct}%</strong></span>
        </div>

        <div style={{ padding: '0.5rem 0.65rem', borderRadius: '9px', background: derivaDetectada ? 'rgba(239,68,68,0.14)' : 'rgba(16,185,129,0.1)', border: `1px solid ${derivaDetectada ? '#ef4444' : 'rgba(16,185,129,0.3)'}`, fontSize: '0.68rem', color: '#e2e8f0' }}>
          {derivaDetectada
            ? 'Alerta de deriva tÃ©rmica: Temperatura elevada en reposo. Revisa flujo de polvo o filtros.'
            : 'DisipaciÃ³n saludable: La relaciÃ³n temperatura vs. carga corresponde a pasta tÃ©rmica y flujo Ã³ptimos.'}
        </div>

        <div style={{ fontSize: '0.68rem', color: '#94a3b8' }}>
          Cuello de botella: <strong style={{ color: '#f8fafc' }}>{cuelloBotella}</strong>
        </div>
      </div>

      {/* Consumo Electrico, Huella de Uso y Umbrales de Alarma */}
      <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.8rem', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <span style={{ fontSize: '0.73rem', fontWeight: 800, color: 'var(--accent)' }}>CONSUMO EL&Eacute;CTRICO &amp; HUELLA</span>
          <span style={{ fontSize: '0.74rem', fontWeight: 800, color: '#10b981' }}>{wattsTotal} W</span>
        </div>

        <div style={{ fontSize: '0.68rem', color: '#cbd5e1' }}>
          Proyecci&oacute;n (6h/d&iacute;a): <strong>{kwhMes} kWh/mes</strong> (~<strong>${costoClpMes} CLP</strong>/mes)
        </div>

        {/* Barra Huella de Uso */}
        <div style={{ fontSize: '0.65rem', color: '#94a3b8' }}>
          Perfil sesi&oacute;n: Reposo {pctReposo}% &middot; Trabajo {pctTrabajo}% &middot; Potencia {pctGaming}%
        </div>
        <div style={{ height: '7px', borderRadius: '999px', overflow: 'hidden', display: 'flex', background: '#070b12' }}>
          <div style={{ width: `${pctReposo}%`, background: '#10b981' }} />
          <div style={{ width: `${pctTrabajo}%`, background: '#38bdf8' }} />
          <div style={{ width: `${pctGaming}%`, background: '#a855f7' }} />
        </div>

        {/* Umbrales Personalizables */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.4rem', marginTop: '2px' }}>
          <label style={{ fontSize: '0.62rem', color: '#94a3b8' }}>
            Alerta Temp (&deg;C)
            <input
              type="number"
              min={55}
              max={95}
              value={umbrales.tempC}
              onChange={(e) => onChangeUmbrales({ ...umbrales, tempC: Number(e.target.value) })}
              style={{ width: '100%', boxSizing: 'border-box', marginTop: '2px', padding: '3px 5px', borderRadius: '6px', background: '#151e2e', border: '1px solid #334155', color: '#fff', fontSize: '0.7rem' }}
            />
          </label>
          <label style={{ fontSize: '0.62rem', color: '#94a3b8' }}>
            Alerta CPU (%)
            <input
              type="number"
              min={50}
              max={99}
              value={umbrales.cpuPct}
              onChange={(e) => onChangeUmbrales({ ...umbrales, cpuPct: Number(e.target.value) })}
              style={{ width: '100%', boxSizing: 'border-box', marginTop: '2px', padding: '3px 5px', borderRadius: '6px', background: '#151e2e', border: '1px solid #334155', color: '#fff', fontSize: '0.7rem' }}
            />
          </label>
          <label style={{ fontSize: '0.62rem', color: '#94a3b8' }}>
            Alerta RAM (%)
            <input
              type="number"
              min={60}
              max={99}
              value={umbrales.ramPct}
              onChange={(e) => onChangeUmbrales({ ...umbrales, ramPct: Number(e.target.value) })}
              style={{ width: '100%', boxSizing: 'border-box', marginTop: '2px', padding: '3px 5px', borderRadius: '6px', background: '#151e2e', border: '1px solid #334155', color: '#fff', fontSize: '0.7rem' }}
            />
          </label>
        </div>
      </div>
    </div>
  );
}