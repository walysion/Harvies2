import { useState } from 'react';
import { CyberIcon } from '../icons/CyberIcon';
import { sfx } from '../../utils/soundEngine';

interface HeaderHudProps {
  estado: string;
  conectado: boolean;
  host: string;
  nodos: number;
  onOpenSpotlight: () => void;
}

export function HeaderHud({ estado, conectado, host, nodos, onOpenSpotlight }: HeaderHudProps) {
  const [sonido, setSonido] = useState(true);
  const color = conectado ? 'var(--neon-primary)' : '#ff2a5f';

  const toggleSonido = () => {
    const nuevo = !sonido;
    setSonido(nuevo);
    sfx.habilitado = nuevo;
    if (nuevo) sfx.playBlip(900, 0.06);
  };

  return (
    <header className="hud-panel" style={{
      display: 'flex',
      flexWrap: 'wrap',
      justifyContent: 'space-between',
      alignItems: 'center',
      gap: '0.75rem',
      padding: '0.9rem 1.25rem'
    }}>
      <div>
        <h1 className="hud-title" style={{ margin: 0, fontSize: '1.35rem', letterSpacing: '4px' }}>
          H.A.R.V.I.S.
        </h1>
        <small style={{ color: '#64748b', fontSize: '0.72rem' }}>
          NODO: {host} // DISPOSITIVOS EN RED: {nodos}
        </small>
      </div>

      <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem', flexWrap: 'wrap' }}>
        <button
          type="button"
          onClick={onOpenSpotlight}
          style={{
            background: 'rgba(255,255,255,0.04)',
            border: '1px solid rgba(255,255,255,0.14)',
            borderRadius: '8px',
            padding: '6px 12px',
            color: '#cbd5e1',
            cursor: 'pointer',
            fontFamily: 'var(--font-mono)',
            fontSize: '0.75rem',
            display: 'flex',
            alignItems: 'center',
            gap: '6px'
          }}
        >
          <CyberIcon name="search" size={14} />
          <span>COMANDOS [Ctrl+K]</span>
        </button>

        <button
          type="button"
          onClick={toggleSonido}
          title="Alternar efectos de sonido HUD"
          style={{
            background: 'rgba(255,255,255,0.04)',
            border: '1px solid rgba(255,255,255,0.14)',
            borderRadius: '8px',
            padding: '6px 10px',
            color: sonido ? 'var(--neon-primary)' : '#64748b',
            cursor: 'pointer',
            display: 'flex',
            alignItems: 'center'
          }}
        >
          <CyberIcon name="volume" size={16} />
        </button>

        <div style={{
          border: `1px solid ${color}`,
          padding: '6px 12px',
          color,
          letterSpacing: '1.5px',
          fontSize: '0.72rem',
          backgroundColor: 'rgba(0, 0, 0, 0.4)',
          borderRadius: '8px',
          fontWeight: 'bold'
        }}>
          ● {estado}
        </div>
      </div>
    </header>
  );
}
