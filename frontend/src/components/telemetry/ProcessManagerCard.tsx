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
            Sirena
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