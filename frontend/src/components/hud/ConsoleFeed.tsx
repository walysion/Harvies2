import { useState } from 'react';
import { getBackendUrls } from '../../services/config';
import { voice } from '../../utils/voiceEngine';

export interface MensajeConsola {
  tipo: string;
  mensaje: string;
  hora: string;
}

interface ConsoleFeedProps {
  mensajes: MensajeConsola[];
  onLimpiar: () => void;
}

export function ConsoleFeed({ mensajes, onLimpiar }: ConsoleFeedProps) {
  const [lectorAbierto, setLectorAbierto] = useState(false);
  const [textoParaLeer, setTextoParaLeer] = useState('');
  const [leyendoAhora, setLeyendoAhora] = useState(false);

  const dispararLecturaPegada = async () => {
    const limpio = textoParaLeer.trim();
    if (!limpio || leyendoAhora) return;
    setLeyendoAhora(true);
    try {
      voice.detener();
      await voice.hablar(limpio, true);
    } finally {
      setLeyendoAhora(false);
    }
  };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '0.55rem', height: '100%' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.4rem' }}>
        <span style={{ fontSize: '0.72rem', fontWeight: 700, letterSpacing: '0.06em', color: '#9ca3af' }}>
          CONSOLA DE ACTIVIDAD
        </span>
        <div style={{ display: 'flex', gap: '0.4rem', alignItems: 'center' }}>
          <button
            type="button"
            onClick={() => setLectorAbierto(true)}
            style={{
              padding: '0.28rem 0.65rem',
              borderRadius: '7px',
              border: '1px solid var(--accent)',
              background: 'rgba(234, 179, 8, 0.14)',
              color: '#f9fafb',
              fontSize: '0.72rem',
              fontWeight: 700,
              cursor: 'pointer',
            }}
          >
            Leer Texto
          </button>
          <button
            type="button"
            onClick={onLimpiar}
            style={{
              padding: '0.28rem 0.65rem',
              borderRadius: '7px',
              border: '1px solid var(--border-strong)',
              background: '#161c26',
              color: '#e5e7eb',
              fontSize: '0.72rem',
              fontWeight: 600,
              cursor: 'pointer',
            }}
          >
            Limpiar
          </button>
        </div>
      </div>

      <div style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.45rem', paddingRight: '0.2rem' }}>
        {mensajes.map((m, idx) => (
          <div
            key={idx}
            style={{
              padding: '0.45rem 0.6rem',
              borderRadius: '8px',
              background: m.tipo === 'usuario' ? 'rgba(56, 189, 248, 0.1)' : '#121722',
              border: '1px solid #20293a',
              fontSize: '0.78rem',
              lineHeight: 1.4,
            }}
          >
            <div style={{ fontSize: '0.68rem', color: '#9ca3af', marginBottom: '0.15rem' }}>
              {m.hora} · {m.tipo === 'usuario' ? 'Tú' : 'HARVIS'}
            </div>
            <div style={{ color: '#f3f4f6', whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>
              {m.mensaje}
            </div>
          </div>
        ))}
      </div>
placeholder="Pega aquí el texto que quieres que Harvis lea en voz alta..."
              style={{
                width: '100%',
                boxSizing: 'border-box',
                padding: '0.7rem',
                borderRadius: '10px',
                border: '1px solid #2b3548',
                background: '#151c28',
                color: '#f9fafb',
                fontSize: '0.84rem',
                resize: 'vertical',
              }}
            />

            <div style={{ display: 'flex', gap: '0.5rem', justifyContent: 'flex-end' }}>
              <button
                type="button"
                onClick={() => {
                  voice.detener();
                  setLeyendoAhora(false);
                }}
                style={{
                  padding: '0.5rem 0.85rem',
                  borderRadius: '8px',
                  border: '1px solid #374151',
                  background: '#181f2c',
                  color: '#e5e7eb',
                  fontSize: '0.78rem',
                  fontWeight: 600,
                  cursor: 'pointer',
                }}
              >
                Detener
              </button>
              <button
                type="button"
                disabled={leyendoAhora}
                onClick={dispararLecturaPegada}
                style={{
                  padding: '0.5rem 0.95rem',
                  borderRadius: '8px',
                  border: 'none',
                  background: 'var(--accent)',
                  color: '#0b0e14',
                  fontSize: '0.78rem',
                  fontWeight: 700,
                  cursor: 'pointer',
                }}
              >
                {leyendoAhora ? 'Leyendo...' : 'Leer ahora'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}