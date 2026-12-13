import { useState, useEffect, useCallback } from 'react';
import type { EstadoCore } from '../../types/harvis';
import { CyberIcon } from '../icons/CyberIcon';
import { sfx } from '../../utils/soundEngine';
import { voice } from '../../utils/voiceEngine';
import { getBackendUrls } from '../../services/config';
import { VoiceSelectorHUD, type VozItemHUD } from './VoiceSelectorHUD';
import { MobileRemoteDeck } from '../modals/MobileRemoteDeck';

interface LeftCorePanelProps {
  conectado: boolean;
  estadoSistema: string;
  estadoCore: EstadoCore;
  escuchandoVoz: boolean;
  onToggleVoz: () => void;
  onEjecutarComando: (cmd: string) => void;
  onOpenVoiceStudio: () => void;
  refreshTrigger: number;
}

export function LeftCorePanel({
  conectado,
  estadoSistema,
  estadoCore,
  escuchandoVoz,
  onToggleVoz,
  onEjecutarComando,
  onOpenVoiceStudio,
  refreshTrigger
}: LeftCorePanelProps) {
  const [volumen, setVolumen] = useState(75);
  const [sonidoHud, setSonidoHud] = useState(true);
  const [mandoMovilAbierto, setMandoMovilAbierto] = useState(false);
  const [vozSeleccionada, setVozSeleccionada] = useState(voice.vozId);
  const [velocidad, setVelocidad] = useState(voice.velocidad);
  const [catalogoVoces, setCatalogoVoces] = useState<Record<string, VozItemHUD>>({
    'edge:es-CL-LorenzoNeural': {
      id: 'edge:es-CL-LorenzoNeural',
      nombre: 'Lorenzo - Voz Chilena Natural',
      motor: 'edge',
      categoria: 'chilenas',
      tag: 'Chile',
    },
  });

  const cargarVoces = useCallback(() => {
    const { apiUrl } = getBackendUrls();
    fetch(`${apiUrl}/voces`)
      .then((r) => r.json())
      .then((data) => {
        if (data.voces) {
          const mapa: Record<string, VozItemHUD> = {};
          Object.entries(data.voces).forEach(([id, info]: [string, any]) => {
            mapa[id] = {
              id,
              nombre: info.nombre,
              motor: info.motor,
              categoria: info.categoria || 'chilenas',
              tag: info.tag || 'Chile',
              favorita: Boolean(info.favorita),
            };
          });
          setCatalogoVoces(mapa);
          if (mapa[voice.vozId]) {
            setVozSeleccionada(voice.vozId);
          } else {
            const primera = Object.keys(mapa)[0];
            if (primera) {
              setVozSeleccionada(primera);
              voice.setVoz(primera);
            }
          }
        }
      })
      .catch(() => {});
  }, []);

  useEffect(() => {
    cargarVoces();
  }, [cargarVoces, refreshTrigger, conectado]);

  const hablando = estadoCore === 'hablando';

  const colorEstado =
    !conectado ? '#ef4444' :
    escuchandoVoz ? '#10b981' :
    hablando ? '#38bdf8' :
    estadoCore === 'pensando' ? '#a855f7' :
    'var(--accent)';

  const handleCambiarVoz = (nuevaVoz: string) => {
    setVozSeleccionada(nuevaVoz);
    voice.setVoz(nuevaVoz);
    voice.hablar('SincronizaciÃ³n vocal completada. Todos los sistemas listos.', true);
  };

  const handleEliminarVoz = async (idAEliminar: string) => {
    if (!idAEliminar) return;
    try {
      const { apiUrl } = getBackendUrls();
      await fetch(`${apiUrl}/voces/eliminar`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ voz_id: idAEliminar }),
      });
      const copia = { ...catalogoVoces };
      delete copia[idAEliminar];
      setCatalogoVoces(copia);

      if (idAEliminar === vozSeleccionada) {
        const siguiente = Object.keys(copia)[0] || '';
        if (siguiente) {
          setVozSeleccionada(siguiente);
          voice.setVoz(siguiente);
        }
      }
    } catch {
      // Silencioso
    }
  };

  const handleCambiarVelocidad = (nuevaVel: string) => {
    setVelocidad(nuevaVel);
    voice.setVelocidad(nuevaVel);
    voice.hablar('Cadencia vocal calibrada.', true);
  };

  return (
    <aside className="hud-panel" style={{ padding: '1rem', display: 'flex', flexDirection: 'column', justifyContent: 'space-between', gap: '0.75rem', overflowY: 'auto' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <span style={{ fontSize: '0.7rem', color: 'var(--text-muted)', fontWeight: 600, letterSpacing: '0.08em' }}>NÃšCLEO</span>
        <span style={{
          fontSize: '0.66rem',
          padding: '3px 9px',
          borderRadius: '999px',
          background: 'var(--accent-soft)',
          border: '1px solid var(--border-subtle)',
          color: colorEstado,
          fontWeight: 600
        }}>
          &bull; {hablando ? 'HABLANDO...' : estadoSistema}
        </span>
      </div>

      {/* Reactor Central */}
      <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', margin: '0.1rem 0' }}>
        <div
          onClick={onToggleVoz}
          title="Tocar para hablar con H.A.R.V.I.S."
          style={{ position: 'relative', width: '134px', height: '134px', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}
        >
          <div className="ring-outer" style={{ position: 'absolute', width: '130px', height: '130px', borderRadius: '50%', border: '1px dashed var(--border-strong)' }} />
          <div className="ring-inner" style={{ position: 'absolute', width: '106px', height: '106px', borderRadius: '50%', borderTop: `2px solid ${colorEstado}`, borderBottom: `2px solid ${colorEstado}`, borderLeft: '2px solid transparent', borderRight: '2px solid transparent' }} />
          <div
            className={conectado ? 'core-pulse' : ''}
            style={{
              width: '78px',
              height: '78px',
              borderRadius: '50%',
              border: '1px solid var(--border-strong)',
              display: 'flex',
              flexDirection: 'column',
              alignItems: 'center',
              justifyContent: 'center',
              backgroundColor: 'var(--bg-card)',
              gap: '4px'
            }}
          >
            {(escuchandoVoz || hablando) ? (
              <div style={{ display: 'flex', alignItems: 'center', gap: '3px', height: '20px' }}>
                {[0.1, 0.3, 0.15, 0.4, 0.2].map((d, i) => (
                  <span key={i} style={{ width: '3px', backgroundColor: colorEstado, borderRadius: '2px', animation: `eqBar 0.55s ease-in-out ${d}s infinite` }} />
                ))}
              </div>
            ) : (
              <CyberIcon name="mic" size={20} color={colorEstado} />
            )}
            <span style={{ color: 'var(--text-secondary)', fontSize: '0.58rem', fontWeight: 600, letterSpacing: '0.1em' }}>
              {escuchandoVoz ? 'OYENDO' : hablando ? 'VOZ PRO' : 'HABLAR'}
            </span>
          </div>
        </div>
      </div>

      {/* Selector de Voz HUD Responsivo */}
      <div style={{ background: 'var(--bg-card)', padding: '0.75rem', borderRadius: '12px', border: '1px solid var(--border-subtle)', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <span style={{ fontSize: '0.7rem', color: 'var(--text-secondary)', fontWeight: 600 }}>Identidad Vocal</span>
          <div style={{ display: 'flex', gap: '4px' }}>
            <button
              type="button"
              onClick={onOpenVoiceStudio}
              style={{
                background: 'var(--bg-elevated)',
                border: '1px solid var(--border-strong)',
                color: 'var(--text-primary)',
                borderRadius: '6px',
                padding: '2px 7px',
                fontSize: '0.64rem',
                fontWeight: 600,
                cursor: 'pointer'
              }}
            >
              + Clonar / API
            </button>
            <button
              type="button"
              onClick={() => voice.hablar('Prueba de voz natural completada. Sistemas en lÃ­nea.', true)}
              style={{
                background: 'var(--accent-soft)',
                border: '1px solid var(--accent)',
                color: 'var(--accent)',
                borderRadius: '6px',
                padding: '2px 7px',
                fontSize: '0.64rem',
                fontWeight: 600,
                cursor: 'pointer'
              }}
            >
              Probar
            </button>
          </div>
        </div>

        <VoiceSelectorHUD
          catalogoVoces={catalogoVoces}
          vozSeleccionada={vozSeleccionada}
          onSeleccionarVoz={handleCambiarVoz}
          onEliminarVoz={handleEliminarVoz}
          onVocesActualizadas={cargarVoces}
          onAbrirEstudio={onOpenVoiceStudio}
        />

        {/* Cadencia natural */}
        <div style={{ display: 'flex', gap: '4px' }}>
          {[
            { id: '-5%', label: 'Pausado' },
            { id: '+2%', label: 'Natural' },
            { id: '+12%', label: 'Ãgil' },
          ].map((t) => (
            <button
              key={t.id}
              type="button"
              onClick={() => handleCambiarVelocidad(t.id)}
              style={{
                flex: 1,
                padding: '3px 5px',
                borderRadius: '6px',
                border: `1px solid ${velocidad === t.id ? 'var(--accent)' : 'var(--border-subtle)'}`,
                background: velocidad === t.id ? 'var(--accent-soft)' : 'transparent',
                color: velocidad === t.id ? 'var(--accent)' : 'var(--text-muted)',
                fontSize: '0.64rem',
                fontWeight: 600,
                cursor: 'pointer'
              }}
            >
              {t.label}
            </button>
          ))}
        </div>
      </div>

      {/* Volumen Host */}
      <div style={{ background: 'var(--bg-card)', padding: '0.75rem', borderRadius: '12px', border: '1px solid var(--border-subtle)' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.68rem', marginBottom: '4px' }}>
          <span style={{ color: 'var(--text-secondary)' }}>Volumen Host</span>
          <span style={{ color: 'var(--accent)', fontFamily: 'var(--font-mono)' }}>{volumen}%</span>
        </div>
        <input
          type="range"
          min={0}
          max={100}
          value={volumen}
          onChange={(e) => setVolumen(Number(e.target.value))}
          onMouseUp={() => onEjecutarComando(`media:volumen_${volumen}`)}
          style={{ width: '100%', accentColor: 'var(--accent)', cursor: 'pointer' }}
        />
      </div>

      <button type="button" onClick={() => setMandoMovilAbierto(true)} style={{ width: '100%', padding: '0.58rem', background: 'linear-gradient(135deg, rgba(234,179,8,0.18), rgba(234,179,8,0.06))', border: '1px solid var(--accent)', borderRadius: '10px', color: 'var(--accent)', fontSize: '0.74rem', fontWeight: 700, cursor: 'pointer' }}>Mando Remoto PC / Touchpad</button>
      <MobileRemoteDeck abierto={mandoMovilAbierto} onClose={() => setMandoMovilAbierto(false)} />
      <div style={{ display: 'flex', gap: '0.5rem' }}>
        <button
          type="button"
          onClick={() => {
            const next = !sonidoHud;
            setSonidoHud(next);
            sfx.habilitado = next;
          }}
          style={{
            flex: 1,
            padding: '0.5rem',
            background: 'var(--bg-card)',
            border: '1px solid var(--border-subtle)',
            borderRadius: '9px',
            color: sonidoHud ? 'var(--text-primary)' : 'var(--text-muted)',
            fontFamily: 'var(--font-sans)',
            fontSize: '0.7rem',
            cursor: 'pointer'
          }}
        >
          SFX: {sonidoHud ? 'On' : 'Off'}
        </button>
        <button
          type="button"
          onClick={() => onEjecutarComando('diagnÃ³stico completo del sistema')}
          style={{
            flex: 1,
            padding: '0.5rem',
            background: 'var(--accent)',
            border: 'none',
            borderRadius: '9px',
            color: '#ffffff',
            fontFamily: 'var(--font-sans)',
            fontSize: '0.7rem',
            fontWeight: 600,
            cursor: 'pointer'
          }}
        >
          DiagnÃ³stico
        </button>
      </div>
    </aside>
  );
}