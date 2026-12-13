import { useState } from 'react';
import type { PildoraCategoria } from '../../types/harvis';
import { PILDORAS_HARVIS } from '../../data/pildorasData';

interface CommandPillsBarProps {
  onSelectPildora: (pildora: PildoraCategoria) => void;
}

export function CommandPillsBar({ onSelectPildora }: CommandPillsBarProps) {
  const [filtro, setFiltro] = useState('');
  const [expandido, setExpandido] = useState(true);

  const filtradas = PILDORAS_HARVIS.filter((p) =>
    p.titulo.toLowerCase().includes(filtro.toLowerCase()) ||
    p.subtitulo.toLowerCase().includes(filtro.toLowerCase())
  );

  return (
    <section className="neon-card" style={{ padding: '0.9rem 1rem', marginBottom: '1rem' }}>
      <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem', marginBottom: expandido ? '0.75rem' : 0 }}>
        <span className="neon-text" style={{ fontSize: '0.78rem', letterSpacing: '2px', fontWeight: 'bold' }}>
          // MÓDULOS DE ACCESO RÁPIDO ({filtradas.length}/20)
        </span>
        <div style={{ display: 'flex', gap: '0.5rem', alignItems: 'center' }}>
          {expandido && (
            <input
              value={filtro}
              onChange={(e) => setFiltro(e.target.value)}
              placeholder="Filtrar módulo..."
              style={{
                background: '#050914',
                border: '1px solid var(--neon-primary)',
                borderRadius: '6px',
                padding: '0.3rem 0.6rem',
                color: '#fff',
                fontFamily: 'monospace',
                fontSize: '0.75rem',
                outline: 'none'
              }}
            />
          )}
          <button
            type="button"
            onClick={() => setExpandido(!expandido)}
            style={{ background: 'none', border: 'none', color: '#94a3b8', cursor: 'pointer', fontFamily: 'monospace', fontSize: '0.75rem' }}
          >
            {expandido ? '[OCULTAR]' : '[MOSTRAR]'}
          </button>
        </div>
      </div>

      {expandido && (
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: '0.45rem' }}>
          {filtradas.map((p) => (
            <button
              key={p.id}
              type="button"
              className="pill-btn"
              onClick={() => onSelectPildora(p)}
            >
              <span>{p.icono}</span>
              <span>{p.titulo}</span>
            </button>
          ))}
        </div>
      )}
    </section>
  );
}
