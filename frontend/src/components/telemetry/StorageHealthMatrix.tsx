import type { ParticionDisco, DiscoFisico } from './types';

interface StorageHealthMatrixProps {
  particiones: ParticionDisco[];
  discosFisicos: DiscoFisico[];
  readMbs: number;
  writeMbs: number;
}

export function StorageHealthMatrix({
  particiones,
  discosFisicos,
  readMbs,
  writeMbs,
}: StorageHealthMatrixProps) {
  return (
    <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.8rem', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.4rem' }}>
        <span style={{ fontSize: '0.73rem', fontWeight: 800, color: '#38bdf8' }}>
          MATRIZ DE ALMACENAMIENTO ({discosFisicos.length || particiones.length} UNIDADES)
        </span>
        <span style={{ fontSize: '0.67rem', color: '#94a3b8' }}>
          Lectura: <strong style={{ color: '#10b981' }}>{readMbs} MB/s</strong> &middot; Escritura:{' '}
          <strong style={{ color: '#f59e0b' }}>{writeMbs} MB/s</strong>
        </span>
      </div>

      {/* Unidades Fisicas Detectadas */}
      {discosFisicos.length > 0 && (
        <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap' }}>
          {discosFisicos.map((d, i) => (
            <span
              key={i}
              style={{
                fontSize: '0.65rem',
                padding: '3px 8px',
                borderRadius: '6px',
                background: '#141d2e',
                border: '1px solid #26344d',
                color: '#cbd5e1',
              }}
            >
              Disco {i + 1}: <strong style={{ color: '#f8fafc' }}>{d.modelo}</strong> ({d.gb} GB)
            </span>
          ))}
        </div>
      )}

      {/* Barras de Particiones */}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(210px, 1fr))', gap: '0.5rem' }}>
        {particiones.map((p) => {
          const color = p.pct >= 88 ? '#ef4444' : p.pct >= 72 ? '#f59e0b' : '#10b981';
          return (
            <div key={p.letra} style={{ background: '#090e17', padding: '0.6rem', borderRadius: '10px', border: '1px solid #1e293b' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.71rem', marginBottom: '4px' }}>
                <span style={{ fontWeight: 800, color: '#f1f5f9' }}>Unidad {p.letra}</span>
                <span style={{ fontWeight: 800, color }}>{p.pct}% usado</span>
              </div>
              <div style={{ height: '7px', background: '#161f2e', borderRadius: '999px', overflow: 'hidden', marginBottom: '4px' }}>
                <div style={{ width: `${p.pct}%`, height: '100%', background: color }} />
              </div>
              <div style={{ fontSize: '0.65rem', color: '#94a3b8', display: 'flex', justifyContent: 'space-between' }}>
                <span>Libre: <strong style={{ color: '#e2e8f0' }}>{p.libre_gb} GB</strong></span>
                <span>Total: {p.total_gb} GB</span>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
}