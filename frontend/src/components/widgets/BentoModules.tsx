import { useState } from 'react';
import type { PildoraCategoria } from '../../types/harvis';
import { PILDORAS_HARVIS } from '../../data/pildorasData';
import { CyberIcon } from '../icons/CyberIcon';
import { sfx } from '../../utils/soundEngine';

interface BentoModulesProps {
  onSelectPildora: (pildora: PildoraCategoria) => void;
}

export function BentoModules({ onSelectPildora }: BentoModulesProps) {
  const [filtro, setFiltro] = useState('');
  const [verTodos, setVerTodos] = useState(true);

  const filtradas = PILDORAS_HARVIS.filter((p) =>
    p.titulo.toLowerCase().includes(filtro.toLowerCase()) ||
    p.subtitulo.toLowerCase().includes(filtro.toLowerCase())
  );

  const visibles = verTodos ? filtradas : filtradas.slice(0, 8);

  return (
    <section className="hud-panel" style={{ padding: '1rem', marginBottom: '1rem' }}>
      <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: '0.6rem', marginBottom: '0.85rem' }}>
        <span className="hud-title" style={{ fontSize: '0.8rem', letterSpacing: '2px' }}>
          // SUBSISTEMAS HOLOGRÁFICOS ({filtradas.length})
        </span>

        <div style={{ display: 'flex', gap: '0.5rem', alignItems: 'center' }}>
          <input
            value={filtro}
            onChange={(e) => setFiltro(e.target.value)}
            placeholder="Filtrar módulo..."
            style={{
              background: '#040812',
              border: '1px solid rgba(255,255,255,0.16)',
              borderRadius: '8px',
              padding: '0.35rem 0.65rem',
              color: '#fff',
              fontFamily: 'var(--font-mono)',
              fontSize: '0.75rem',
              outline: 'none'
            }}
          />
          <button
            type="button"
            onClick={() => setVerTodos(!verTodos)}
            style={{
              background: 'none',
              border: '1px solid rgba(255,255,255,0.14)',
              borderRadius: '8px',
              padding: '0.35rem 0.65rem',
              color: '#94a3b8',
              cursor: 'pointer',
              fontFamily: 'var(--font-mono)',
              fontSize: '0.72rem'
            }}
          >
            {verTodos ? 'COMPACTAR' : 'VER LOS 20'}
          </button>
        </div>
      </div>

      <div className="bento-grid">
        {visibles.map((p) => (
          <button
            key={p.id}
            type="button"
            className={`bento-card ${p.destacado ? 'destacado' : ''}`}
            onClick={() => {
              sfx.playBlip(820, 0.05);
              onSelectPildora(p);
            }}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
              <div className="card-icon-box">
                <CyberIcon name={p.iconoId} size={18} />
              </div>
              {p.badgeVivo && <span className="live-badge">{p.badgeVivo}</span>}
            </div>

            <div>
              <div style={{ fontWeight: 700, fontSize: '0.8rem', letterSpacing: '0.8px', color: '#f8fafc' }}>
                {p.titulo}
              </div>
              <div style={{ fontSize: '0.68rem', color: '#64748b', marginTop: '3px', lineHeight: '1.3' }}>
                {p.subtitulo}
              </div>
            </div>
          </button>
        ))}
      </div>
    </section>
  );
}
