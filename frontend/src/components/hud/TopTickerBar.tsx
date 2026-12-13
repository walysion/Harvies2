import { useState, useEffect } from 'react';
import type { TemaNeon } from '../../types/harvis';
import { CyberIcon } from '../icons/CyberIcon';
import { voice } from '../../utils/voiceEngine';

interface TopTickerBarProps {
  conectado: boolean;
  host: string;
  nodos: number;
  tema: TemaNeon;
  onCambiarTema: (t: TemaNeon) => void;
  salaOscura: boolean;
  onToggleSalaOscura: () => void;
  onOpenSpotlight: () => void;
}

const TEMAS_CICLO: { id: TemaNeon; label: string; dot: string }[] = [
  { id: 'obsidian', label: 'Obsidian', dot: '#38bdf8' },
  { id: 'apple', label: 'Apple Pro', dot: '#0a84ff' },
  { id: 'champagne', label: 'Champagne', dot: '#d4af37' },
  { id: 'daylight', label: 'Daylight', dot: '#0284c7' },
];

export function TopTickerBar({
  conectado,
  host,
  nodos,
  tema,
  onCambiarTema,
  salaOscura,
  onToggleSalaOscura,
  onOpenSpotlight
}: TopTickerBarProps) {
  const [reloj, setReloj] = useState(() => new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' }));
  const [pings, setPings] = useState<number[]>([12, 14, 11, 13, 10, 12, 11, 12]);
  const [vozActiva, setVozActiva] = useState(true);

  useEffect(() => {
    const id = window.setInterval(() => {
      setReloj(new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' }));
      setPings((prev) => [...prev.slice(1), conectado ? Math.floor(8 + Math.random() * 8) : 0]);
    }, 1000);
    return () => clearInterval(id);
  }, [conectado]);

  const rotarTema = () => {
    const idx = TEMAS_CICLO.findIndex((t) => t.id === tema);
    const siguiente = TEMAS_CICLO[(idx + 1) % TEMAS_CICLO.length];
    onCambiarTema(siguiente.id);
  };

  const toggleVozIA = () => {
    const nuevo = !vozActiva;
    setVozActiva(nuevo);
    voice.habilitada = nuevo;
    if (!nuevo) {
      voice.detener();
    } else {
      voice.hablar('Síntesis vocal activada.', true);
    }
  };

  const temaInfo = TEMAS_CICLO.find((t) => t.id === tema) || TEMAS_CICLO[0];

  return (
    <div style={{
      minHeight: '46px',
      background: 'var(--bg-elevated)',
      backdropFilter: 'blur(16px)',
      borderBottom: '1px solid var(--border-subtle)',
      padding: '0.35rem 1.1rem',
      display: 'flex',
      flexWrap: 'wrap',
      alignItems: 'center',
      justifyContent: 'space-between',
      fontSize: '0.74rem',
      gap: '0.6rem',
      position: 'relative',
      zIndex: 5
    }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: '0.85rem' }}>
        <span className="hud-title" style={{ letterSpacing: '0.16em', fontSize: '0.9rem' }}>
          H.A.R.V.I.S.
        </span>
        <span style={{ color: 'var(--text-muted)' }}>|</span>
        <span style={{ color: 'var(--text-secondary)' }}>Nodo: <strong style={{ color: 'var(--text-primary)' }}>{host}</strong></span>
        <span style={{ color: 'var(--text-secondary)' }}>Red: <strong style={{ color: 'var(--accent)' }}>{nodos}</strong></span>
      </div>

      <div style={{ display: 'flex', alignItems: 'center', gap: '0.55rem', flexWrap: 'wrap' }}>
        {/* Sparkline Ping */}
        <div style={{ display: 'flex', alignItems: 'flex-end', gap: '2px', height: '14px' }}>
          {pings.map((p, idx) => (
            <span
              key={idx}
              style={{
                width: '2.5px',
                height: `${Math.max(3, p)}px`,
                backgroundColor: conectado ? 'var(--accent)' : '#ef4444',
                borderRadius: '1px'
              }}
            />
          ))}
        </div>

        {/* BOTÓN DIRECTO PARA CAMBIAR TEMA */}
        <button
          type="button"
          onClick={rotarTema}
          title="Cambiar tema visual"
          style={{
            background: 'var(--bg-card)',
            border: '1px solid var(--border-strong)',
            borderRadius: '8px',
            padding: '4px 10px',
            color: 'var(--text-primary)',
            cursor: 'pointer',
            fontFamily: 'var(--font-sans)',
            fontSize: '0.72rem',
            fontWeight: 500,
            display: 'flex',
            alignItems: 'center',
            gap: '6px'
          }}
        >
          <span style={{ width: '8px', height: '8px', borderRadius: '50%', backgroundColor: temaInfo.dot }} />
          <span>Tema: {temaInfo.label}</span>
        </button>

        {/* BOTÓN VOZ DE LA IA */}
        <button
          type="button"
          onClick={toggleVozIA}
          title="Activar / Silenciar voz de HARVIS"
          style={{
            background: vozActiva ? 'var(--accent-soft)' : 'var(--bg-card)',
            border: `1px solid ${vozActiva ? 'var(--accent)' : 'var(--border-subtle)'}`,
            borderRadius: '8px',
            padding: '4px 10px',
            color: vozActiva ? 'var(--accent)' : 'var(--text-muted)',
            cursor: 'pointer',
            fontFamily: 'var(--font-sans)',
            fontSize: '0.72rem',
            fontWeight: 500,
            display: 'flex',
            alignItems: 'center',
            gap: '5px'
          }}
        >
          <CyberIcon name="volume" size={13} color={vozActiva ? 'var(--accent)' : 'var(--text-muted)'} />
          <span>Voz IA: {vozActiva ? 'On' : 'Off'}</span>
        </button>

        {/* BUSCAR CTRL+K */}
        <button
          type="button"
          onClick={onOpenSpotlight}
          style={{
            background: 'var(--bg-card)',
            border: '1px solid var(--border-subtle)',
            borderRadius: '8px',
            padding: '4px 9px',
            color: 'var(--text-primary)',
            cursor: 'pointer',
            fontFamily: 'var(--font-sans)',
            fontSize: '0.72rem',
            display: 'flex',
            alignItems: 'center',
            gap: '5px'
          }}
        >
          <CyberIcon name="search" size={13} color="var(--text-secondary)" />
          <span>⌘K</span>
        </button>

        {/* ATENUAR */}
        <button
          type="button"
          onClick={onToggleSalaOscura}
          style={{
            background: salaOscura ? 'var(--accent-soft)' : 'var(--bg-card)',
            border: `1px solid ${salaOscura ? 'var(--accent)' : 'var(--border-subtle)'}`,
            borderRadius: '8px',
            padding: '4px 9px',
            color: salaOscura ? 'var(--accent)' : 'var(--text-secondary)',
            cursor: 'pointer',
            fontFamily: 'var(--font-sans)',
            fontSize: '0.72rem'
          }}
        >
          {salaOscura ? '60%' : 'Atenuar'}
        </button>

        <span style={{ fontFamily: 'var(--font-mono)', color: 'var(--text-primary)', fontWeight: 500 }}>{reloj}</span>
      </div>
    </div>
  );
}
