import type { EventoBitacora } from './types';

export function SessionEventLog({
  eventos,
  onLimpiar,
}: {
  eventos: EventoBitacora[];
  onLimpiar: () => void;
}) {
  return (
    <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem', display: 'flex', flexDirection: 'column', gap: '0.4rem' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <span style={{ fontSize: '0.72rem', fontWeight: 800, color: 'var(--accent)' }}>
          BIT&Aacute;CORA DE EVENTOS DE LA SESI&Oacute;N ({eventos.length})
        </span>
        <button
          type="button"
          onClick={onLimpiar}
          style={{ padding: '2px 8px', borderRadius: '6px', background: '#1e293b', border: '1px solid #334155', color: '#cbd5e1', fontSize: '0.64rem', cursor: 'pointer' }}
        >
          Limpiar
        </button>
      </div>

      <div style={{ maxHeight: '150px', overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.3rem' }}>
        {eventos.length === 0 ? (
          <div style={{ fontSize: '0.68rem', color: '#64748b' }}>Sin alertas ni eventos recientes.</div>
        ) : (
          eventos.map((ev) => {
            const color =
              ev.tipo === 'alerta' ? '#f87171' : ev.tipo === 'optimizacion' ? '#10b981' : '#38bdf8';
            return (
              <div
                key={ev.id}
                style={{
                  display: 'flex',
                  gap: '0.5rem',
                  fontSize: '0.68rem',
                  padding: '0.32rem 0.5rem',
                  borderRadius: '7px',
                  background: '#090e17',
                  borderLeft: `3px solid ${color}`,
                }}
              >
                <span style={{ color: '#64748b', fontVariantNumeric: 'tabular-nums' }}>{ev.hora}</span>
                <span style={{ color: '#e2e8f0' }}>{ev.mensaje}</span>
              </div>
            );
          })
        )}
      </div>
    </div>
  );
}