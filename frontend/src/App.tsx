import { useState, useEffect, useRef } from 'react';
import './hud.css';
import type { PildoraCategoria, TemaNeon, CategoriaId, ToastHud } from './types/harvis';
import { CATEGORIAS_HUD } from './data/pildorasData';
import { useHarvisSocket } from './hooks/useHarvisSocket';
import { getBackendUrls } from './services/config';
import { AuroraCanvas } from './components/hud/AuroraCanvas';
import { TopTickerBar } from './components/hud/TopTickerBar';
import { LeftCorePanel } from './components/hud/LeftCorePanel';
import { CenterWorkspace } from './components/hud/CenterWorkspace';
import { RightTerminalPanel } from './components/hud/RightTerminalPanel';
import { HarvisModal } from './components/modals/HarvisModal';
import { SpotlightPalette } from './components/modals/SpotlightPalette';
import { VoiceStudioModal } from './components/modals/VoiceStudioModal';
import { CyberIcon } from './components/icons/CyberIcon';
import { sfx } from './utils/soundEngine';
import { voice } from './utils/voiceEngine';

export function App() {
  const {
    conectado,
    estadoSistema,
    estadoCore,
    mensajes,
    nodosConectados,
    clipboardCompartido,
    notasCompartidas,
    enviarComando,
    sincronizarClipboard,
    sincronizarNota,
    limpiarConsola
  } = useHarvisSocket();

  const [categoriaActiva, setCategoriaActiva] = useState<CategoriaId>('favoritos');
  const [pildoraActiva, setPildoraActiva] = useState<PildoraCategoria | null>(null);
  const [spotlightAbierto, setSpotlightAbierto] = useState(false);
  const [voiceStudioAbierto, setVoiceStudioAbierto] = useState(false);
  const [vocesRefresh, setVocesRefresh] = useState(0);
  const [escuchandoVoz, setEscuchandoVoz] = useState(false);
  const [salaOscura, setSalaOscura] = useState(false);
  const [previewCmd, setPreviewCmd] = useState<string | null>(null);
  const [toasts, setToasts] = useState<ToastHud[]>([]);
  const [tema, setTema] = useState<TemaNeon>(() => {
    const saved = localStorage.getItem('harvis_tema') as TemaNeon;
    return ['obsidian', 'apple', 'champagne', 'daylight'].includes(saved) ? saved : 'obsidian';
  });
  const { host } = getBackendUrls();
  const recognitionRef = useRef<unknown>(null);

  const lanzarToast = (titulo: string, detalle: string, color = 'var(--accent)') => {
    const id = Date.now() + Math.random();
    setToasts((prev) => [...prev, { id, titulo, detalle, color }]);
    setTimeout(() => {
      setToasts((prev) => prev.filter((t) => t.id !== id));
    }, 3200);
  };

  useEffect(() => {
    document.documentElement.setAttribute('data-theme', tema);
    localStorage.setItem('harvis_tema', tema);
  }, [tema]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        sfx.playBlip(980, 0.05);
        setSpotlightAbierto((prev) => !prev);
      }
      if (e.altKey && ['1', '2', '3', '4', '5', '6'].includes(e.key)) {
        e.preventDefault();
        const cat = CATEGORIAS_HUD[Number(e.key) - 1];
        if (cat) {
          sfx.playBlip(800, 0.04);
          setCategoriaActiva(cat.id);
          lanzarToast(`Sección: ${cat.nombre}`, 'Cambio rápido por teclado');
        }
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, []);

  const toggleReconocimientoVoz = () => {
    voice.detener();
    const SpeechRec = (window as unknown as { SpeechRecognition?: new () => unknown; webkitSpeechRecognition?: new () => unknown }).SpeechRecognition ||
                      (window as unknown as { webkitSpeechRecognition?: new () => unknown }).webkitSpeechRecognition;

    if (!SpeechRec) {
      lanzarToast('Micrófono', 'Navegador sin soporte WebSpeech API', '#ef4444');
      return;
    }

    if (escuchandoVoz && recognitionRef.current) {
      (recognitionRef.current as { stop: () => void }).stop();
      setEscuchandoVoz(false);
      return;
    }

    const rec = new SpeechRec() as {
      lang: string;
      interimResults: boolean;
      onstart: () => void;
      onend: () => void;
      onresult: (e: { results: ArrayLike<ArrayLike<{ transcript: string }>> }) => void;
      start: () => void;
    };
    rec.lang = 'es-ES';
    rec.interimResults = false;
    rec.onstart = () => {
      sfx.playConfirm();
      setEscuchandoVoz(true);
    };
    rec.onend = () => setEscuchandoVoz(false);
    rec.onresult = (event) => {
      const texto = event.results[0][0].transcript;
      if (texto) enviarComando(texto);
    };

    recognitionRef.current = rec;
    rec.start();
  };

  return (
    <div className={`cyber-bg ${salaOscura ? 'sala-oscura' : ''}`}>
      <AuroraCanvas tema={tema} />

      <div style={{ position: 'relative', zIndex: 2, display: 'flex', flexDirection: 'column', minHeight: '100vh' }}>
        <TopTickerBar
          conectado={conectado}
          host={host}
          nodos={nodosConectados}
          tema={tema}
          onCambiarTema={(t) => {
            setTema(t);
            lanzarToast('Tema Visual', `Cambiado a ${t.toUpperCase()}`);
          }}
          salaOscura={salaOscura}
          onToggleSalaOscura={() => {
            setSalaOscura(!salaOscura);
            lanzarToast('Iluminación', !salaOscura ? 'Modo atenuado activado' : 'Brillo estándar restaurado');
          }}
          onOpenSpotlight={() => setSpotlightAbierto(true)}
        />

        <div className="cockpit-grid">
          <LeftCorePanel
            conectado={conectado}
            estadoSistema={estadoSistema}
            estadoCore={estadoCore}
            escuchandoVoz={escuchandoVoz}
            onToggleVoz={toggleReconocimientoVoz}
            onEjecutarComando={enviarComando}
            onOpenVoiceStudio={() => setVoiceStudioAbierto(true)}
            refreshTrigger={vocesRefresh}
          />

          <CenterWorkspace
            categoriaActiva={categoriaActiva}
            onCambiarCategoria={setCategoriaActiva}
            onSelectPildora={setPildoraActiva}
            onHoverComando={setPreviewCmd}
          />

          <RightTerminalPanel
            mensajes={mensajes}
            onEnviarComando={enviarComando}
            onLimpiar={limpiarConsola}
            previewComando={previewCmd}
          />
        </div>
      </div>

      <nav className="mobile-nav">
        {CATEGORIAS_HUD.map((cat) => (
          <button
            key={cat.id}
            type="button"
            onClick={() => setCategoriaActiva(cat.id)}
            style={{
              background: 'none',
              border: 'none',
              color: categoriaActiva === cat.id ? 'var(--accent)' : 'var(--text-secondary)',
              display: 'flex',
              flexDirection: 'column',
              alignItems: 'center',
              gap: '3px',
              fontSize: '0.6rem',
              fontFamily: 'var(--font-sans)'
            }}
          >
            <CyberIcon name={cat.iconoId} size={18} color={categoriaActiva === cat.id ? 'var(--accent)' : 'var(--text-secondary)'} />
            <span>{cat.nombre.split(' ')[0]}</span>
          </button>
        ))}
      </nav>

      <div style={{ position: 'fixed', top: '56px', right: '16px', display: 'flex', flexDirection: 'column', gap: '0.5rem', zIndex: 1000, pointerEvents: 'none' }}>
        {toasts.map((t) => (
          <div
            key={t.id}
            style={{
              background: 'var(--bg-elevated)',
              backdropFilter: 'blur(18px)',
              borderLeft: `3px solid ${t.color}`,
              borderTop: '1px solid var(--border-subtle)',
              borderRight: '1px solid var(--border-subtle)',
              borderBottom: '1px solid var(--border-subtle)',
              padding: '0.65rem 0.95rem',
              borderRadius: '10px',
              boxShadow: '0 10px 28px rgba(0,0,0,0.35)',
              minWidth: '230px'
            }}
          >
            <div style={{ color: t.color, fontSize: '0.75rem', fontWeight: 600 }}>{t.titulo}</div>
            <div style={{ color: 'var(--text-secondary)', fontSize: '0.7rem', marginTop: '2px' }}>{t.detalle}</div>
          </div>
        ))}
      </div>

      <HarvisModal
        pildora={pildoraActiva}
        onClose={() => setPildoraActiva(null)}
        onEjecutarComando={(cmd) => {
          enviarComando(cmd);
          lanzarToast('Orden transmitida', cmd);
        }}
        temaActual={tema}
        onCambiarTema={setTema}
        conectado={conectado}
        nodos={nodosConectados}
        clipboardCompartido={clipboardCompartido}
        onSyncClipboard={(txt) => {
          sincronizarClipboard(txt);
          lanzarToast('Puente PC ↔ Móvil', 'Portapapeles sincronizado');
        }}
        notasCompartidas={notasCompartidas}
        onSyncNota={(txt) => {
          sincronizarNota(txt);
          lanzarToast('Bóveda de Notas', 'Nota guardada y sincronizada');
        }}
      />

      <SpotlightPalette
        abierto={spotlightAbierto}
        onClose={() => setSpotlightAbierto(false)}
        onSelectPildora={setPildoraActiva}
        onEjecutarComando={enviarComando}
      />

      <VoiceStudioModal
        abierto={voiceStudioAbierto}
        onClose={() => setVoiceStudioAbierto(false)}
        onVocesActualizadas={() => setVocesRefresh((n) => n + 1)}
      />
    </div>
  );
}

export default App;
