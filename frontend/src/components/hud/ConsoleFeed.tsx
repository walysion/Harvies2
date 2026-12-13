import { useEffect, useRef } from 'react';
import type { MensajeHarvis } from '../../types/harvis';

interface ConsoleFeedProps {
  mensajes: MensajeHarvis[];
  onLimpiar: () => void;
}

export function ConsoleFeed({ mensajes, onLimpiar }: ConsoleFeedProps) {
  const bottomRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' });
  }, [mensajes]);

  return (
    <div className="hud-panel" style={{ overflow: 'hidden' }}>
      <div style={{
        display: 'flex',
        justifyContent: 'space-between',
        alignItems: 'center',
        padding: '0.6rem 1rem',
        backgroundColor: 'rgba(255, 255, 255, 0.02)',
        borderBottom: '1px solid rgba(255, 255, 255, 0.08)',
        fontSize: '0.72rem',
        color: '#94a3b8',
        letterSpacing: '1.5px'
      }}>
        <span>// FLUJO COGNITIVO Y TELEMETRÍA</span>
        <button
          type="button"
          onClick={onLimpiar}
          style={{ background: 'none', border: 'none', color: '#64748b', cursor: 'pointer', fontFamily: 'var(--font-mono)' }}
        >
          [LIMPIAR]
        </button>
      </div>

      <div style={{
        padding: '1rem',
        height: '260px',
        overflowY: 'auto',
        display: 'flex',
        flexDirection: 'column',
        gap: '0.75rem'
      }}>
        {mensajes.length === 0 && (
          <span style={{ color: '#475569', fontSize: '0.85rem' }}>
            Núcleo v3.0 listo. Toca el reactor para hablar, presiona Ctrl+K o selecciona un subsistema...
          </span>
        )}
        {mensajes.map((m, i) => {
          if (m.tipo === 'tarjeta') {
            return (
              <div
                key={i}
                style={{
                  background: 'linear-gradient(90deg, var(--neon-soft), rgba(10, 16, 28, 0.9))',
                  borderLeft: '3px solid var(--neon-primary)',
                  borderRadius: '8px',
                  padding: '0.75rem 0.95rem'
                }}
              >
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '4px' }}>
                  <strong style={{ color: 'var(--neon-primary)', fontSize: '0.8rem', letterSpacing: '1px' }}>
                    {m.titulo}
                  </strong>
                  {m.badge && <span className="live-badge">{m.badge}</span>}
                </div>
                <div style={{ color: '#e2e8f0', fontSize: '0.86rem', lineHeight: '1.4' }}>
                  {m.mensaje}
                </div>
              </div>
            );
          }

          const esUsuario = m.tipo === 'usuario';
          const esError = m.tipo === 'error';
          return (
            <div key={i} style={{
              color: esError ? '#ff2a5f' : esUsuario ? '#cbd5e1' : 'var(--neon-primary)',
              fontSize: '0.88rem',
              lineHeight: '1.45'
            }}>
              <span style={{ color: '#475569', fontSize: '0.72rem', marginRight: '0.5rem' }}>
                [{m.hora ?? '--:--'}]
              </span>
              <strong>{esUsuario ? 'OPERADOR > ' : 'HARVIS > '}</strong>
              <span>{m.mensaje}</span>
            </div>
          );
        })}
        <div ref={bottomRef} />
      </div>
    </div>
  );
}
