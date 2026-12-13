import { useState, useEffect } from 'react';
import type { PildoraCategoria } from '../../types/harvis';
import { PILDORAS_HARVIS } from '../../data/pildorasData';
import { CyberIcon } from '../icons/CyberIcon';

interface SpotlightProps {
  abierto: boolean;
  onClose: () => void;
  onSelectPildora: (p: PildoraCategoria) => void;
  onEjecutarComando: (cmd: string) => void;
}

export function SpotlightPalette({ abierto, onClose, onSelectPildora, onEjecutarComando }: SpotlightProps) {
  const [query, setQuery] = useState('');

  useEffect(() => {
    if (abierto) setQuery('');
  }, [abierto]);

  if (!abierto) return null;

  const modulos = PILDORAS_HARVIS.filter((p) =>
    p.titulo.toLowerCase().includes(query.toLowerCase()) ||
    p.subtitulo.toLowerCase().includes(query.toLowerCase())
  );

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div
        className="hud-panel"
        onClick={(e) => e.stopPropagation()}
        style={{ width: '100%', maxWidth: '540px', padding: '1rem', border: '1px solid var(--neon-primary)' }}
      >
        <input
          autoFocus
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Escape') onClose();
            if (e.key === 'Enter' && query.trim()) {
              onEjecutarComando(query);
              onClose();
            }
          }}
          placeholder="Buscar subsistema o escribir orden directa (Enter)..."
          style={{
            width: '100%',
            padding: '0.85rem',
            background: '#040812',
            border: '1px solid var(--neon-primary)',
            borderRadius: '8px',
            color: '#fff',
            fontFamily: 'var(--font-mono)',
            fontSize: '0.95rem',
            outline: 'none',
            marginBottom: '0.75rem'
          }}
        />

        <div style={{ maxHeight: '280px', overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.4rem' }}>
          {modulos.map((m) => (
            <button
              key={m.id}
              type="button"
              onClick={() => { onSelectPildora(m); onClose(); }}
              style={{
                display: 'flex',
                alignItems: 'center',
                gap: '0.75rem',
                padding: '0.65rem 0.8rem',
                background: 'rgba(255,255,255,0.03)',
                border: '1px solid transparent',
                borderRadius: '8px',
                color: '#f1f5f9',
                cursor: 'pointer',
                textAlign: 'left',
                fontFamily: 'var(--font-mono)'
              }}
            >
              <CyberIcon name={m.iconoId} size={18} color="var(--neon-primary)" />
              <div>
                <div style={{ fontSize: '0.84rem', fontWeight: 'bold' }}>{m.titulo}</div>
                <div style={{ fontSize: '0.7rem', color: '#64748b' }}>{m.subtitulo}</div>
              </div>
            </button>
          ))}
        </div>
      </div>
    </div>
  );
}
