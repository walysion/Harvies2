import { useState } from 'react';
import { voice } from '../../utils/voiceEngine';

interface MensajeConsola {
  hora?: string;
  tipo?: string;
  mensaje?: string;
  texto?: string;
}

interface RightTerminalPanelProps {
  mensajes?: MensajeConsola[];
  onLimpiar?: () => void;
  onEnviarOrden?: (orden: string) => void;
  onEnviarComando?: (orden: string) => void;
  previewComando?: string | null;
}

export function RightTerminalPanel({
  mensajes = [],
  onLimpiar,
  onEnviarOrden,
  onEnviarComando,
  previewComando,
}: RightTerminalPanelProps) {
  const [lectorAbierto, setLectorAbierto] = useState(false);
  const [textoParaLeer, setTextoParaLeer] = useState('');
  const [leyendoAhora, setLeyendoAhora] = useState(false);
  const [ordenTexto, setOrdenTexto] = useState('');

  const enviarAlSistema = (cmd: string) => {
    const limpia = cmd.trim();
    if (!limpia) return;
    if (onEnviarComando) onEnviarComando(limpia);
    if (onEnviarOrden) onEnviarOrden(limpia);
  };
  const dispararLecturaPegada = async () => {
    const limpio = textoParaLeer.trim();
    if (!limpio || leyendoAhora) return;
    setLeyendoAhora(true);
    try {
      const esMovil = typeof window !== 'undefined' && window.innerWidth < 768;
      const origenLocal = esMovil ? 'MOVIL' : 'PC-HOST';
      if (typeof window !== 'undefined') {
        (window as unknown as {
          __harvisLecturaLocal?: { texto: string; origen: string; ts: number };
        }).__harvisLecturaLocal = {
          texto: limpio,
          origen: origenLocal,
          ts: Date.now(),
        };
      }
      voice.detener();
      await voice.hablar(limpio, true);
    } finally {
      setLeyendoAhora(false);
    }
  };

  const handleEnviarChat = () => {
    const limpia = ordenTexto.trim();
    if (!limpia) return;
    enviarAlSistema(limpia);
    setOrdenTexto('');
  };

  return (
    <div
      style={{
        display: 'flex',
        flexDirection: 'column',
        gap: '0.6rem',
        height: '100%',
        minHeight: '360px',
      }}
    >
      <div
        style={{
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          gap: '0.5rem',
        }}
      >
        <span
          style={{
            fontSize: '0.72rem',
            fontWeight: 700,
            letterSpacing: '0.06em',
            color: '#9ca3af',
          }}
        >
          CONSOLA DE ACTIVIDAD
        </span>

        <div style={{ display: 'flex', alignItems: 'center', gap: '0.45rem' }}>
          <button
            type="button"
            onClick={() => setLectorAbierto(true)}
            style={{
              padding: '0.25rem 0.65rem',
              borderRadius: '7px',
              border: '1px solid #facc15',
              background: 'rgba(250, 204, 21, 0.22)',
              color: '#fef08a',
              fontSize: '0.7rem',
              fontWeight: 700,
              cursor: 'pointer',
            }}
          >
            Leer Texto
          </button>

          <button
            type="button"
            onClick={() => onLimpiar && onLimpiar()}
            style={{
              background: 'transparent',
              border: 'none',
              color: '#9ca3af',
              fontSize: '0.72rem',
              cursor: 'pointer',
            }}
          >
            Limpiar
          </button>
        </div>
      </div>

      <div
        style={{
          flex: 1,
          overflowY: 'auto',
          display: 'flex',
          flexDirection: 'column',
          gap: '0.45rem',
        }}
      >
        {mensajes.map((m, idx) => (
          <div
            key={idx}
            style={{
              padding: '0.45rem 0.65rem',
              borderRadius: '8px',
              background: '#121722',
              border: '1px solid #20293a',
              fontSize: '0.78rem',
            }}
          >
            {(m.hora || m.tipo) && (
              <div style={{ fontSize: '0.68rem', color: '#9ca3af', marginBottom: '0.15rem' }}>
                {m.hora ? `${m.hora} ` : ''}
                {m.tipo === 'usuario' ? 'Tú' : m.tipo ? 'HARVIS' : ''}
              </div>
            )}
            <div style={{ color: '#f3f4f6', whiteSpace: 'pre-wrap' }}>
              {m.mensaje ?? m.texto ?? ''}
            </div>
          </div>
        ))}
      </div>

      {previewComando && (
        <div style={{ fontSize: '0.7rem', color: '#9ca3af' }}>
          Vista previa: <span style={{ color: '#e5e7eb' }}>{previewComando}</span>
        </div>
      )}

      <div style={{ display: 'flex', flexDirection: 'column', gap: '0.35rem', marginTop: 'auto' }}>
        <span style={{ fontSize: '0.7rem', color: '#9ca3af' }}>En espera de instrucción</span>
        <div style={{ display: 'flex', gap: '0.45rem', alignItems: 'center' }}>
          <input
            type="text"
            value={ordenTexto}
            onChange={(e) => setOrdenTexto(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault();
                handleEnviarChat();
              }
            }}
            placeholder="Escribe una orden..."
            style={{
              flex: 1,
              padding: '0.58rem 0.75rem',
              borderRadius: '9px',
              border: '1px solid #2b3548',
              background: '#121722',
              color: '#f9fafb',
              fontSize: '0.8rem',
            }}
          />
          <button
            type="button"
            onClick={handleEnviarChat}
            style={{
              padding: '0.58rem 0.95rem',
              borderRadius: '9px',
              border: 'none',
              background: '#38bdf8',
              color: '#081018',
              fontWeight: 700,
              fontSize: '0.78rem',
              cursor: 'pointer',
            }}
          >
            Enviar
          </button>
        </div>
      </div>

      {lectorAbierto && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            background: 'rgba(0, 0, 0, 0.78)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            zIndex: 9999,
            padding: '1rem',
          }}
        >
          <div
            style={{
              width: '100%',
              maxWidth: '560px',
              background: '#0e131b',
              border: '1px solid #facc15',
              borderRadius: '14px',
              padding: '1.1rem',
              display: 'flex',
              flexDirection: 'column',
              gap: '0.75rem',
            }}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
              <strong style={{ color: '#facc15', fontSize: '0.9rem' }}>
                LECTOR DE TEXTO EN VOZ ALTA
              </strong>
              <button
                type="button"
                onClick={() => {
                  voice.detener();
                  setLectorAbierto(false);
                }}
                style={{
                  background: '#1b2230',
                  color: '#e5e7eb',
                  border: '1px solid #2e3748',
                  borderRadius: '8px',
                  padding: '0.3rem 0.65rem',
                  cursor: 'pointer',
                  fontSize: '0.75rem',
                }}
              >
                Cerrar
              </button>
            </div>

            <textarea
              rows={7}
              value={textoParaLeer}
              onChange={(e) => setTextoParaLeer(e.target.value)}
              placeholder="Pega aquí el texto o párrafo que quieres que Harvis lea en voz alta..."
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
                  background: '#facc15',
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