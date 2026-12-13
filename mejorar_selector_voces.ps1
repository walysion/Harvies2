Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

# Función auxiliar para guardar en UTF-8 limpio (sin caracteres raros â€” / Ã¡)
function Write-Utf8NoBom {
    param([string]$Path, [string]$Content)
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    $fullPath = Join-Path (Get-Location) $Path
    $dir = Split-Path $fullPath -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($fullPath, $Content, $utf8NoBom)
}

# ==============================================================================
# 1. COMPONENTE VISUAL PRO: VoiceSelectorHUD.tsx (BUSCADOR EN VIVO + FILTROS + X)
# ==============================================================================
$voiceSelectorCode = @'
import { useState, useMemo, useRef, useEffect } from 'react';
import { voice, VozInfo } from '../../utils/voiceEngine';
import { sfx } from '../../utils/soundEngine';
import { getBackendUrls } from '../../services/config';

interface VoiceSelectorHUDProps {
  catalogoVoces: Record<string, VozInfo>;
  vozSeleccionada: string;
  onSeleccionarVoz: (id: string) => void;
  onEliminarVoz: (id: string) => void;
  onVocesActualizadas: () => void;
  onAbrirEstudio: () => void;
}

interface ResultadoNube {
  id: string;
  titulo: string;
  usos: number;
  autor: string;
}

const CATEGORIAS = [
  { id: 'todas', label: 'Todas' },
  { id: 'chilenas', label: 'Chile & Personajes' },
  { id: 'frutinovelas', label: 'Frutinovelas & Calle' },
  { id: 'anime', label: 'Anime Latino' },
  { id: 'caricaturas', label: 'Caricaturas' },
  { id: 'peliculas', label: 'Películas' },
  { id: 'futbol', label: 'Fútbol' },
  { id: 'callcenter', label: 'Call Center' },
  { id: 'famosos', label: 'Top Famosos' },
  { id: 'clonadas', label: 'Mi Voz' },
];

export function VoiceSelectorHUD({
  catalogoVoces,
  vozSeleccionada,
  onSeleccionarVoz,
  onEliminarVoz,
  onVocesActualizadas,
  onAbrirEstudio,
}: VoiceSelectorHUDProps) {
  const [abierto, setAbierto] = useState(false);
  const [categoria, setCategoria] = useState('todas');
  const [busqueda, setBusqueda] = useState('');
  const [resultadosNube, setResultadosNube] = useState<ResultadoNube[]>([]);
  const [buscandoNube, setBuscandoNube] = useState(false);
  const contenedorRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const handleClickOutside = (e: MouseEvent) => {
      if (contenedorRef.current && !contenedorRef.current.contains(e.target as Node)) {
        setAbierto(false);
      }
    };
    document.addEventListener('mousedown', handleClickOutside);
    return () => document.removeEventListener('mousedown', handleClickOutside);
  }, []);

  // Búsqueda en vivo en el catálogo global de Fish Audio cuando el usuario escribe
  useEffect(() => {
    const q = busqueda.trim();
    if (q.length < 2) {
      setResultadosNube([]);
      return;
    }
    const timer = setTimeout(async () => {
      setBuscandoNube(true);
      try {
        const { apiUrl } = getBackendUrls();
        const res = await fetch(`${apiUrl}/voces/buscar-famosos?q=${encodeURIComponent(q)}`);
        const data = await res.json();
        if (data.ok && Array.isArray(data.resultados)) {
          setResultadosNube(data.resultados);
        }
      } catch {
        // Silencioso
      } finally {
        setBuscandoNube(false);
      }
    }, 350);

    return () => clearTimeout(timer);
  }, [busqueda]);

  const vocesLocalesFiltradas = useMemo(() => {
    const q = busqueda.trim().toLowerCase();
    return Object.entries(catalogoVoces).filter(([, info]) => {
      const catVoz = (info as any).categoria || 'famosos';
      const coincideCat = categoria === 'todas' || catVoz === categoria;
      const coincideTexto = !q || info.nombre.toLowerCase().includes(q);
      return coincideCat && coincideTexto;
    });
  }, [catalogoVoces, categoria, busqueda]);

  const vozActualInfo = catalogoVoces[vozSeleccionada];

  const instalarYUsarDeNube = async (item: ResultadoNube) => {
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/voces/config`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          nuevo_famoso_nombre: item.titulo,
          nuevo_famoso_id: item.id,
          categoria: categoria === 'todas' ? 'chilenas' : categoria,
        }),
      });
      const data = await res.json();
      if (data.ok && data.voz_id) {
        sfx.playConfirm();
        onVocesActualizadas();
        onSeleccionarVoz(data.voz_id);
        setAbierto(false);
      }
    } catch {
      // Silencioso
    }
  };

  return (
    <div ref={contenedorRef} style={{ position: 'relative', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
      {/* Botón principal que muestra la voz activa */}
      <div style={{ display: 'flex', gap: '0.35rem', alignItems: 'center' }}>
        <button
          type="button"
          onClick={() => { sfx.playClick(); setAbierto(!abierto); }}
          style={{
            flex: 1,
            minWidth: 0,
            display: 'flex',
            justifyContent: 'space-between',
            alignItems: 'center',
            gap: '0.4rem',
            padding: '0.52rem 0.7rem',
            background: 'var(--bg-input)',
            border: abierto ? '1px solid var(--accent)' : '1px solid var(--border-strong)',
            borderRadius: '9px',
            color: 'var(--text-primary)',
            fontSize: '0.76rem',
            fontWeight: 600,
            cursor: 'pointer',
            textAlign: 'left',
          }}
        >
          <span style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
            {vozActualInfo ? vozActualInfo.nombre : 'Seleccionar identidad vocal...'}
          </span>
          <span style={{ color: 'var(--accent)', fontSize: '0.7rem', flexShrink: 0 }}>
            {abierto ? '▲' : '▼'}
          </span>
        </button>

        {vozSeleccionada && (
          <button
            type="button"
            title="Eliminar esta voz"
            onClick={() => onEliminarVoz(vozSeleccionada)}
            style={{
              flexShrink: 0,
              width: '32px',
              height: '33px',
              background: 'rgba(239, 68, 68, 0.14)',
              border: '1px solid rgba(239, 68, 68, 0.45)',
              color: '#f87171',
              borderRadius: '9px',
              fontWeight: 700,
              fontSize: '0.78rem',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
            }}
          >
            ✕
          </button>
        )}
      </div>

      {/* Panel desplegable HUD con buscador en tiempo real y filtros */}
      {abierto && (
        <div
          style={{
            position: 'fixed',
            top: '130px',
            left: '24px',
            width: '360px',
            maxWidth: 'calc(100vw - 32px)',
            maxHeight: '72vh',
            background: '#0d1117',
            border: '1px solid var(--accent)',
            borderRadius: '14px',
            boxShadow: '0 20px 50px rgba(0,0,0,0.85)',
            zIndex: 9999,
            display: 'flex',
            flexDirection: 'column',
            padding: '0.85rem',
            gap: '0.6rem',
          }}
        >
          {/* Cabecera + Buscador */}
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
            <span style={{ fontSize: '0.72rem', fontWeight: 700, letterSpacing: '0.08em', color: 'var(--accent)' }}>
              SELECTOR VOCAL NEURONAL ({Object.keys(catalogoVoces).length})
            </span>
            <button
              type="button"
              onClick={() => setAbierto(false)}
              style={{ background: 'transparent', border: 'none', color: 'var(--text-secondary)', cursor: 'pointer', fontSize: '0.85rem' }}
            >
              ✕
            </button>
          </div>

          <input
            type="text"
            autoFocus
            value={busqueda}
            onChange={(e) => setBusqueda(e.target.value)}
            placeholder="Buscar: Loco Rene, Piñera, Chile, Goku, Rick..."
            style={{
              width: '100%',
              padding: '0.52rem 0.75rem',
              background: '#161b22',
              border: '1px solid var(--border-strong)',
              borderRadius: '8px',
              color: '#f3f5f8',
              fontSize: '0.78rem',
              outline: 'none',
            }}
          />

          {/* Píldoras de Filtro por Categoría */}
          <div style={{ display: 'flex', gap: '0.3rem', flexWrap: 'wrap' }}>
            {CATEGORIAS.map((cat) => {
              const activa = categoria === cat.id;
              return (
                <button
                  key={cat.id}
                  type="button"
                  onClick={() => setCategoria(cat.id)}
                  style={{
                    padding: '0.24rem 0.55rem',
                    borderRadius: '999px',
                    fontSize: '0.67rem',
                    fontWeight: activa ? 700 : 500,
                    background: activa ? 'var(--accent)' : '#161b22',
                    color: activa ? '#0b0e14' : '#9ca3af',
                    border: activa ? '1px solid var(--accent)' : '1px solid #262c36',
                    cursor: 'pointer',
                  }}
                >
                  {cat.label}
                </button>
              );
            })}
          </div>

          {/* Lista Scrolleable de Voces */}
          <div style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.35rem', paddingRight: '2px' }}>
            {vocesLocalesFiltradas.map(([id, info]) => {
              const esActual = id === vozSeleccionada;
              return (
                <div
                  key={id}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: '0.4rem',
                    padding: '0.45rem 0.6rem',
                    borderRadius: '8px',
                    background: esActual ? 'rgba(234, 179, 8, 0.14)' : '#161b22',
                    border: esActual ? '1px solid var(--accent)' : '1px solid #21262d',
                  }}
                >
                  <button
                    type="button"
                    onClick={() => {
                      onSeleccionarVoz(id);
                      setAbierto(false);
                    }}
                    style={{
                      flex: 1,
                      minWidth: 0,
                      background: 'transparent',
                      border: 'none',
                      color: esActual ? 'var(--accent)' : '#e6edf3',
                      fontSize: '0.75rem',
                      fontWeight: esActual ? 700 : 500,
                      textAlign: 'left',
                      cursor: 'pointer',
                      whiteSpace: 'nowrap',
                      overflow: 'hidden',
                      textOverflow: 'ellipsis',
                    }}
                  >
                    {info.nombre}
                  </button>

                  <button
                    type="button"
                    title="Escuchar muestra rápida"
                    onClick={(e) => {
                      e.stopPropagation();
                      voice.setVoz(id);
                      voice.hablar('Hola, probando esta identidad vocal en Harvis.', true);
                    }}
                    style={{
                      padding: '2px 6px',
                      borderRadius: '5px',
                      background: '#21262d',
                      border: '1px solid #30363d',
                      color: 'var(--accent)',
                      fontSize: '0.66rem',
                      cursor: 'pointer',
                    }}
                  >
                    ▶
                  </button>

                  <button
                    type="button"
                    title="Quitar de la lista"
                    onClick={(e) => {
                      e.stopPropagation();
                      onEliminarVoz(id);
                    }}
                    style={{
                      padding: '2px 6px',
                      borderRadius: '5px',
                      background: 'rgba(239, 68, 68, 0.12)',
                      border: '1px solid rgba(239, 68, 68, 0.35)',
                      color: '#f87171',
                      fontSize: '0.66rem',
                      cursor: 'pointer',
                    }}
                  >
                    ✕
                  </button>
                </div>
              );
            })}

            {/* Resultados en vivo desde la nube de Fish Audio al escribir */}
            {busqueda.trim().length >= 2 && (
              <div style={{ marginTop: '0.4rem', paddingTop: '0.45rem', borderTop: '1px dashed #30363d' }}>
                <div style={{ fontSize: '0.67rem', color: 'var(--accent)', fontWeight: 700, marginBottom: '0.35rem' }}>
                  {buscandoNube ? 'Buscando en Fish Audio Global...' : `Resultados en Nube Fish Audio (${resultadosNube.length})`}
                </div>
                {resultadosNube.map((item) => (
                  <div
                    key={item.id}
                    style={{
                      display: 'flex',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      gap: '0.4rem',
                      padding: '0.42rem 0.6rem',
                      borderRadius: '8px',
                      background: '#121822',
                      border: '1px solid #1f2937',
                      marginBottom: '0.3rem',
                    }}
                  >
                    <div style={{ minWidth: 0 }}>
                      <div style={{ fontSize: '0.73rem', color: '#f3f4f6', fontWeight: 600, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                        {item.titulo}
                      </div>
                      <div style={{ fontSize: '0.63rem', color: '#9ca3af' }}>
                        {item.autor} · {item.usos} usos
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => instalarYUsarDeNube(item)}
                      style={{
                        flexShrink: 0,
                        padding: '0.28rem 0.55rem',
                        borderRadius: '6px',
                        background: 'var(--accent)',
                        color: '#0b0e14',
                        border: 'none',
                        fontSize: '0.67rem',
                        fontWeight: 700,
                        cursor: 'pointer',
                      }}
                    >
                      + Usar
                    </button>
                  </div>
                ))}

                {!buscandoNube && resultadosNube.length === 0 && vocesLocalesFiltradas.length === 0 && (
                  <div style={{ padding: '0.6rem', background: '#161b22', borderRadius: '8px', fontSize: '0.71rem', color: '#9ca3af', textAlign: 'center' }}>
                    No existe aún ese personaje en Fish Audio.
                    <br />
                    <button
                      type="button"
                      onClick={() => { setAbierto(false); onAbrirEstudio(); }}
                      style={{ marginTop: '0.4rem', padding: '0.35rem 0.7rem', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', borderRadius: '6px', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}
                    >
                      Clonarlo desde un audio de 10s
                    </button>
                  </div>
                )}
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
'@
Write-Utf8NoBom -Path "frontend/src/components/hud/VoiceSelectorHUD.tsx" -Content $voiceSelectorCode

# ==============================================================================
# 2. CONECTAR EL NUEVO SELECTOR VISUAL EN LeftCore.tsx
# ==============================================================================
$leftCoreCode = @'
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
    if (nuevo) voice.hablar('Síntesis de voz activada.', true);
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
            NÚCLEO
          </span>
          <span className="live-badge">● SISTEMAS EN LÍNEA</span>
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

        {/* Selector Visual de Identidad Vocal con Buscador y Filtros */}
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
                onClick={() => voice.hablar('Hola, sistemas de Harvis en línea y listos a tus órdenes.', true)}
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

          {/* Cadencia / Velocidad */}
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
                {vel === 'pausado' ? 'Pausado' : vel === 'normal' ? 'Natural' : 'Ágil'}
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
            Diagnóstico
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
'@
Write-Utf8NoBom -Path "frontend/src/components/hud/LeftCore.tsx" -Content $leftCoreCode

# ==============================================================================
# 3. LIMPIAR ACENTOS ROTOS EN backend/app/main.py Y PRECARGAR VOCES
# ==============================================================================
$mainPy = [System.IO.File]::ReadAllText((Join-Path (Get-Location) "backend/app/main.py"), [System.Text.Encoding]::UTF8)
$mainPy = $mainPy -replace "Ã¡", "á" -replace "Ã©", "é" -replace "Ã­", "í" -replace "Ã³", "ó" -replace "Ãº", "ú" -replace "Ã±", "ñ" -replace "â€”", "-"
Write-Utf8NoBom -Path "backend/app/main.py" -Content $mainPy

docker compose restart backend frontend
Start-Sleep -Seconds 3
$res = Invoke-RestMethod -Uri "http://localhost:8005/api/voces/precargar-categorias" -Method Post
Write-Host "`nComponente VoiceSelectorHUD instalado y $($res.total_cargadas) voces cargadas sin errores de codificacion!" -ForegroundColor Green