import { useState, useEffect, useRef } from 'react';
import type { MensajeHarvis } from '../../types/harvis';

interface RightTerminalPanelProps {
  mensajes: MensajeHarvis[];
  onEnviarComando: (cmd: string) => void;
  onLimpiar: () => void;
  previewComando: string | null;
}

export function RightTerminalPanel({
  mensajes,
  onEnviarComando,
  onLimpiar,
  previewComando
}: RightTerminalPanelProps) {
  const [input, setInput] = useState('');
  const [historialCmds, setHistorialCmds] = useState<string[]>([]);
  const [indiceHist, setIndiceHist] = useState(-1);
  const bottomRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' });
  }, [mensajes]);

  const horaActual = new Date().getHours();
  const sugerencias =
    horaActual < 12
      ? ['revisar agenda de hoy', 'diagnóstico completo del sistema', 'resumen de memoria']
      : horaActual < 20
      ? ['diagnóstico completo del sistema', 'macro:modo_trabajo', 'resumen de memoria']
      : ['macro:modo_cine', 'energia:apagar_60', 'domotica:luces_off'];

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!input.trim()) return;
    setHistorialCmds((prev) => [input, ...prev]);
    setIndiceHist(-1);
    onEnviarComando(input);
    setInput('');
  };

  const handleKeyDown = (e: React.KeyboardEvent<HTMLInputElement>) => {
    if (e.key === 'ArrowUp' && historialCmds.length > 0) {
      e.preventDefault();
      const nextIdx = Math.min(indiceHist + 1, historialCmds.length - 1);
      setIndiceHist(nextIdx);
      setInput(historialCmds[nextIdx]);
    } else if (e.key === 'ArrowDown') {
      e.preventDefault();
      if (indiceHist <= 0) {
        setIndiceHist(-1);
        setInput('');
      } else {
        const nextIdx = indiceHist - 1;
        setIndiceHist(nextIdx);
        setInput(historialCmds[nextIdx]);
      }
    }
  };

  return (
    <section className="hud-panel" style={{ padding: '1.1rem', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <div style={{
        display: 'flex',
        justifyContent: 'space-between',
        alignItems: 'center',
        borderBottom: '1px solid var(--border-subtle)',
        paddingBottom: '0.7rem',
        marginBottom: '0.8rem',
        fontSize: '0.74rem',
        color: 'var(--text-secondary)',
        fontWeight: 600
      }}>
        <span>CONSOLA DE ACTIVIDAD</span>
        <button
          type="button"
          onClick={onLimpiar}
          style={{ background: 'none', border: 'none', color: 'var(--text-muted)', cursor: 'pointer', fontFamily: 'var(--font-sans)', fontSize: '0.72rem' }}
        >
          Limpiar
        </button>
      </div>

      <div style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.65rem', paddingRight: '4px' }}>
        {mensajes.length === 0 && (
          <div style={{ color: 'var(--text-muted)', fontSize: '0.8rem', lineHeight: '1.5' }}>
            Sistema listo. Escribe una instrucción o utiliza los módulos del panel central.
          </div>
        )}

        {mensajes.map((m, i) => {
          if (m.tipo === 'tarjeta') {
            return (
              <div
                key={i}
                style={{
                  background: 'var(--bg-card)',
                  borderLeft: '3px solid var(--accent)',
                  border: '1px solid var(--border-subtle)',
                  borderRadius: '10px',
                  padding: '0.75rem 0.9rem'
                }}
              >
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '4px' }}>
                  <strong style={{ color: 'var(--text-primary)', fontSize: '0.76rem' }}>{m.titulo}</strong>
                  {m.badge && <span className="live-badge">{m.badge}</span>}
                </div>
                <div style={{ color: 'var(--text-secondary)', fontSize: '0.8rem', lineHeight: '1.42' }}>{m.mensaje}</div>
              </div>
            );
          }

          const esUsuario = m.tipo === 'usuario';
          const esError = m.tipo === 'error';
          return (
            <div key={i} style={{
              color: esError ? '#ef4444' : esUsuario ? 'var(--text-primary)' : 'var(--accent)',
              fontSize: '0.82rem',
              lineHeight: '1.42'
            }}>
              <span style={{ color: 'var(--text-muted)', fontSize: '0.68rem', marginRight: '0.45rem', fontFamily: 'var(--font-mono)' }}>
                {m.hora ?? '--:--'}
              </span>
              <strong>{esUsuario ? 'Tú: ' : 'HARVIS: '}</strong>
              <span>{m.mensaje}</span>
            </div>
          );
        })}
        <div ref={bottomRef} />
      </div>

      <div style={{ display: 'flex', flexWrap: 'wrap', gap: '0.35rem', margin: '0.7rem 0' }}>
        {sugerencias.map((sug) => (
          <button
            key={sug}
            type="button"
            onClick={() => onEnviarComando(sug)}
            style={{
              background: 'var(--bg-card)',
              border: '1px solid var(--border-subtle)',
              borderRadius: '999px',
              padding: '4px 10px',
              color: 'var(--text-secondary)',
              fontSize: '0.68rem',
              fontFamily: 'var(--font-sans)',
              cursor: 'pointer'
            }}
          >
            {sug}
          </button>
        ))}
      </div>

      <div style={{ fontSize: '0.68rem', color: 'var(--text-muted)', marginBottom: '0.45rem', minHeight: '14px' }}>
        {previewComando ? previewComando : 'En espera de instrucción'}
      </div>

      <form onSubmit={handleSubmit} style={{ display: 'flex', gap: '0.5rem' }}>
        <input
          value={input}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={handleKeyDown}
          placeholder="Escribe una orden..."
          style={{
            flex: 1,
            padding: '0.75rem 0.9rem',
            backgroundColor: 'var(--bg-input)',
            border: '1px solid var(--border-strong)',
            borderRadius: '10px',
            color: 'var(--text-primary)',
            fontFamily: 'var(--font-sans)',
            fontSize: '0.85rem',
            outline: 'none'
          }}
        />
        <button
          type="submit"
          style={{
            padding: '0.75rem 1.15rem',
            backgroundColor: 'var(--accent)',
            color: '#ffffff',
            fontWeight: 600,
            border: 'none',
            borderRadius: '10px',
            cursor: 'pointer',
            fontFamily: 'var(--font-sans)',
            fontSize: '0.8rem'
          }}
        >
          Enviar
        </button>
      </form>
    </section>
  );
}
