import { useState, useEffect } from 'react';
import { voice, VelocidadVoz, VozInfo } from '../../utils/voiceEngine';
import { sfx } from '../../utils/soundEngine';
import { getBackendUrls } from '../../services/config';
import { VoiceStudioModal } from '../modals/VoiceStudioModal';
import { VoiceSelectorHUD } from './VoiceSelectorHUD';

interface LeftCoreProps {
  estadoCore: string;
  escuchando: boolean;
  onToggleMicrofono: () => void;
  onDiagnostico: () => void;
}

export function LeftCore({ estadoCore, escuchando, onToggleMicrofono, onDiagnostico }: LeftCoreProps) {
  const [vozActiva, setVozActiva] = useState(true);
  const [catalogoVoces, setCatalogoVoces] = useState<Record<string, VozInfo>>({});
  const [vozSeleccionada, setVozSeleccionada] = useState(voice.getVozActual());
  const [velocidad, setVelocidad] = useState<VelocidadVoz>(voice.getVelocidadActual());
  const [volumen, setVolumen] = useState<number>(voice.getVolumenActual());
  const [sfxActivo, setSfxActivo] = useState<boolean>(sfx.isEnabled());
  const [modalEstudioAbierto, setModalEstudioAbierto] = useState(false);

  const cargarVoces = () => {
    voice.obtenerVocesDisponibles().then((voces) => {
      setCatalogoVoces(voces);
      const ids = Object.keys(voces);
      if (ids.length > 0 && !voces[voice.getVozActual()]) {
        setVozSeleccionada(ids[0]);
        voice.setVoz(ids[0]);
      } else {
        setVozSeleccionada(voice.getVozActual());
      }
    });
  };

  useEffect(() => {
    cargarVoces();
  }, []);

  const toggleVoz = () => {
    const nuevo = !vozActiva;
    setVozActiva(nuevo);
    voice.setHabilitada(nuevo);
    if (nuevo) voice.hablar('SÃ­ntesis de voz activada.', true);
  };

  const cambiarVoz = (nuevaVoz: string) => {
    setVozSeleccionada(nuevaVoz);
    voice.setVoz(nuevaVoz);
    sfx.playClick();
    if (vozActiva) voice.hablar('Identidad vocal actualizada.', true);
  };

  const eliminarVoz = async (idAEliminar: string) => {
    if (!idAEliminar) return;
    try {
      const { apiUrl } = getBackendUrls();
      await fetch(`${apiUrl}/voces/eliminar`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ voz_id: idAEliminar }),
      });
      sfx.playClick();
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

  const cambiarVelocidad = (nuevaVel: VelocidadVoz) => {
    setVelocidad(nuevaVel);
    voice.setVelocidad(nuevaVel);
    sfx.playClick();
    if (vozActiva) voice.hablar('Ritmo ajustado.', true);
  };

  const cambiarVolumen = (nuevoVol: number) => {
    setVolumen(nuevoVol);
    voice.setVolumen(nuevoVol);
  };

  const toggleSfx = () => {
    const nuevo = !sfxActivo;
    setSfxActivo(nuevo);
    sfx.setEnabled(nuevo);
    if (nuevo) sfx.playConfirm();
  };

  return (
    <>
      <aside className="hud-panel" style={{ display: 'flex', flexDirection: 'column', padding: '1.15rem', gap: '0.9rem', overflowY: 'auto' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <span style={{ fontSize: '0.72rem', fontWeight: 600, color: 'var(--text-secondary)', letterSpacing: '0.1em' }}>
            NÃšCLEO
          </span>
          <span className="live-badge">â— SISTEMAS EN LÃNEA</span>
        </div>

        {/* Reactor Central */}
        <div className="reactor-wrapper" style={{ padding: '0.6rem 0' }}>
          <div className={`reactor-ring ${escuchando ? 'reactor-listening' : ''}`} onClick={onToggleMicrofono}>
            <div className="reactor-ring-inner" />
            <div className="reactor-core">
              <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="var(--accent)" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3Z" />
                <path d="M19 10v2a7 7 0 0 1-14 0v-2" />
                <line x1="12" x2="12" y1="19" y2="22" />
              </svg>
              <span style={{ fontSize: '0.66rem', fontWeight: 700, letterSpacing: '0.12em', color: 'var(--text-primary)' }}>
                {escuchando ? 'ESCUCHANDO' : estadoCore === 'pensando' ? 'PROCESANDO' : 'HABLAR'}
              </span>
            </div>
          </div>
        </div>

        {/* Identidad Vocal HUD */}
        <div style={{ background: 'var(--bg-card)', padding: '0.8rem', borderRadius: '12px', border: '1px solid var(--border-subtle)', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.35rem' }}>
            <span style={{ fontSize: '0.72rem', fontWeight: 600, color: 'var(--text-secondary)' }}>Identidad Vocal</span>
            <div style={{ display: 'flex', gap: '0.3rem' }}>
              <button
                type="button"
                onClick={() => { sfx.playClick(); setModalEstudioAbierto(true); }}
                style={{ fontSize: '0.66rem', background: 'var(--bg-input)', color: 'var(--text-primary)', border: '1px solid var(--border-strong)', borderRadius: '6px', padding: '2px 7px', cursor: 'pointer', fontWeight: 600 }}
              >
                + Clonar / API
              </button>
              <button
                type="button"
                onClick={() => voice.hablar('Hola, sistemas de Harvis en lÃ­nea y listos a tus Ã³rdenes.', true)}
                style={{ fontSize: '0.66rem', background: 'var(--accent-soft)', color: 'var(--accent)', border: '1px solid var(--border-strong)', borderRadius: '6px', padding: '2px 7px', cursor: 'pointer', fontWeight: 600 }}
              >
                Probar
              </button>
            </div>
          </div>

          <VoiceSelectorHUD
            catalogoVoces={catalogoVoces}
            vozSeleccionada={vozSeleccionada}
            onSeleccionarVoz={cambiarVoz}
            onEliminarVoz={eliminarVoz}
            onVocesActualizadas={cargarVoces}
            onAbrirEstudio={() => setModalEstudioAbierto(true)}
          />

          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.35rem' }}>
            {(['pausado', 'normal', 'agil'] as VelocidadVoz[]).map((vel) => (
              <button
                key={vel}
                type="button"
                onClick={() => cambiarVelocidad(vel)}
                style={{
                  padding: '0.32rem',
                  fontSize: '0.68rem',
                  borderRadius: '6px',
                  border: velocidad === vel ? '1px solid var(--accent)' : '1px solid var(--border-subtle)',
                  background: velocidad === vel ? 'var(--accent-soft)' : 'transparent',
                  color: velocidad === vel ? 'var(--accent)' : 'var(--text-secondary)',
                  cursor: 'pointer',
                  fontWeight: velocidad === vel ? 600 : 400,
                }}
              >
                {vel === 'pausado' ? 'Pausado' : vel === 'normal' ? 'Natural' : 'Ãgil'}
              </button>
            ))}
          </div>
        </div>

        {/* Volumen del Host */}
        <div style={{ background: 'var(--bg-card)', padding: '0.75rem 0.85rem', borderRadius: '12px', border: '1px solid var(--border-subtle)' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.72rem', marginBottom: '0.35rem' }}>
            <span style={{ color: 'var(--text-secondary)', fontWeight: 600 }}>Volumen Host</span>
            <span style={{ color: 'var(--accent)', fontWeight: 700 }}>{Math.round(volumen * 100)}%</span>
          </div>
          <input
            type="range"
            min="0"
            max="1"
            step="0.05"
            value={volumen}
            onChange={(e) => cambiarVolumen(parseFloat(e.target.value))}
            style={{ width: '100%', accentColor: 'var(--accent)', cursor: 'pointer' }}
          />
        </div>

        {/* Controles Inferiores */}
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.45rem', marginTop: 'auto' }}>
          <button
            type="button"
            onClick={toggleSfx}
            style={{ padding: '0.5rem', background: 'var(--bg-card)', border: '1px solid var(--border-subtle)', borderRadius: '8px', color: 'var(--text-primary)', fontSize: '0.72rem', fontWeight: 600, cursor: 'pointer' }}
          >
            SFX: {sfxActivo ? 'On' : 'Off'}
          </button>
          <button
            type="button"
            onClick={() => { sfx.playClick(); onDiagnostico(); }}
            style={{ padding: '0.5rem', background: 'var(--accent)', border: 'none', borderRadius: '8px', color: '#fff', fontSize: '0.72rem', fontWeight: 600, cursor: 'pointer' }}
          >
            DiagnÃ³stico
          </button>
        </div>
        <button
          type="button"
          onClick={toggleVoz}
          style={{ padding: '0.45rem', background: 'transparent', border: '1px solid var(--border-subtle)', borderRadius: '8px', color: 'var(--text-secondary)', fontSize: '0.7rem', cursor: 'pointer' }}
        >
          {vozActiva ? 'Silenciar Voz IA' : 'Activar Voz IA'}
        </button>
      </aside>

      <VoiceStudioModal
        abierto={modalEstudioAbierto}
        onClose={() => setModalEstudioAbierto(false)}
        onVocesActualizadas={cargarVoces}
      />
    </>
  );
}