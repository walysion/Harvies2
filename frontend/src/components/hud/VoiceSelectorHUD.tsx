import { useState, useMemo, useEffect } from 'react';
import { createPortal } from 'react-dom';
import { voice } from '../../utils/voiceEngine';
import { getBackendUrls } from '../../services/config';

export interface VozItemHUD {
  id: string;
  nombre: string;
  motor: string;
  categoria?: string;
  tag?: string;
  favorita?: boolean;
}

interface VoiceSelectorHUDProps {
  catalogoVoces: Record<string, VozItemHUD>;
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
  { id: 'favoritas', label: 'Favoritas' },
  { id: 'chilenas', label: 'Chile y TV' },
  { id: 'frutinovelas', label: 'Frutinovelas / Calle' },
  { id: 'anime', label: 'Anime Latino' },
  { id: 'caricaturas', label: 'Caricaturas' },
  { id: 'peliculas', label: 'Pel\u00edculas' },
  { id: 'futbol', label: 'F\u00fatbol' },
  { id: 'callcenter', label: 'Call Center' },
  { id: 'famosos', label: 'Top Famosos' },
  { id: 'clonadas', label: 'Mi Voz' },
];

function limpiarEtiqueta(texto?: string): string {
  if (!texto) return 'Voz Neuronal';
  return texto
    .replace(/[^\x20-\x7E\u00C0-\u017F]/g, '')
    .replace(/\s+/g, ' ')
    .trim() || 'Voz Neuronal';
}

export function VoiceSelectorHUD({
  catalogoVoces,
  vozSeleccionada,
  onSeleccionarVoz,
  onEliminarVoz,
  onVocesActualizadas,
  onAbrirEstudio,
}: VoiceSelectorHUDProps) {
  const [abierto, setAbierto] = useState(false);
  const [categoria, setCategoria] = useState('chilenas');
  const [busqueda, setBusqueda] = useState('');
  const [resultadosNube, setResultadosNube] = useState<ResultadoNube[]>([]);
  const [buscandoNube, setBuscandoNube] = useState(false);
  const [preEscuchandoId, setPreEscuchandoId] = useState<string | null>(null);
  const [recientes, setRecientes] = useState<string[]>([]);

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
    }, 300);

    return () => clearTimeout(timer);
  }, [busqueda]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setAbierto(false);
    };
    if (abierto) window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [abierto]);

  const conteosPorCategoria = useMemo(() => {
    const counts: Record<string, number> = { todas: 0, favoritas: 0 };
    Object.values(catalogoVoces).forEach((info) => {
      counts.todas += 1;
      if (info.favorita) counts.favoritas += 1;
      const cat = info.categoria || 'chilenas';
      counts[cat] = (counts[cat] || 0) + 1;
    });
    return counts;
  }, [catalogoVoces]);

  const vocesLocalesFiltradas = useMemo(() => {
    const q = busqueda.trim().toLowerCase();
    return Object.entries(catalogoVoces)
      .filter(([, info]) => {
        const catVoz = info.categoria || 'chilenas';
        const coincideCat =
          categoria === 'todas' ||
          (categoria === 'favoritas' && info.favorita) ||
          catVoz === categoria;
        const nombreLimpio = limpiarEtiqueta(info.nombre).toLowerCase();
        const coincideTexto = !q || nombreLimpio.includes(q);
        return coincideCat && coincideTexto;
      })
      .sort((a, b) => (b[1].favorita ? 1 : 0) - (a[1].favorita ? 1 : 0));
  }, [catalogoVoces, categoria, busqueda]);

  const vozActualInfo = catalogoVoces[vozSeleccionada];

  const elegirVoz = (id: string) => {
    onSeleccionarVoz(id);
    setRecientes((prev) => [id, ...prev.filter((x) => x !== id)].slice(0, 5));
    setAbierto(false);
  };

  const toggleFavorita = async (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    try {
      const { apiUrl } = getBackendUrls();
      await fetch(`${apiUrl}/voces/favorita`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ voz_id: id }),
      });
      onVocesActualizadas();
    } catch {
      // Silencioso
    }
  };

  const preEscuchar = (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    setPreEscuchandoId(id);
    voice.setVoz(id);
    voice.hablar('Hola, probando esta identidad vocal en Harvis.', true);
    setTimeout(() => setPreEscuchandoId(null), 3500);
  };

  const instalarYUsarDeNube = async (item: ResultadoNube) => {
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/voces/config`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          nuevo_famoso_nombre: item.titulo,
          nuevo_famoso_id: item.id,
          categoria: categoria === 'todas' || categoria === 'favoritas' ? 'chilenas' : categoria,
        }),
      });
      const data = await res.json();
      if (data.ok && data.voz_id) {
        onVocesActualizadas();
        elegirVoz(data.voz_id);
      }
    } catch {
      // Silencioso
    }
  };

  const modalPortal = abierto
    ? createPortal(
        <div
          onClick={() => setAbierto(false)}
          style={{
            position: 'fixed',
            inset: 0,
            background: 'rgba(5, 7, 11, 0.84)',
            backdropFilter: 'blur(12px)',
            WebkitBackdropFilter: 'blur(12px)',
            zIndex: 999999,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            padding: 'clamp(8px, 2vw, 24px)',
          }}
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className="harvis-voice-modal"
            style={{
              width: '100%',
              maxWidth: '780px',
              height: 'min(88dvh, 720px)',
              background: 'linear-gradient(180deg, #111620 0%, #0a0d13 100%)',
              border: '1px solid var(--accent)',
              borderRadius: '18px',
              boxShadow: '0 30px 90px rgba(0, 0, 0, 0.95), 0 0 30px rgba(234, 179, 8, 0.12)',
              display: 'flex',
              flexDirection: 'column',
              padding: 'clamp(0.85rem, 2.5vw, 1.35rem)',
              gap: '0.8rem',
              overflow: 'hidden',
              boxSizing: 'border-box',
            }}
          >
            {/* Cabecera Responsiva */}
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.6rem', flexWrap: 'wrap' }}>
              <div style={{ minWidth: 0 }}>
                <div style={{ fontSize: 'clamp(0.82rem, 2vw, 0.96rem)', fontWeight: 800, letterSpacing: '0.09em', color: 'var(--accent)' }}>
                  ESTUDIO DE IDENTIDAD VOCAL
                </div>
                <div style={{ fontSize: '0.72rem', color: '#9ca3af', marginTop: '2px' }}>
                  {Object.keys(catalogoVoces).length} voces reales disponibles &middot; Cat&aacute;logo local y global
                </div>
              </div>

              <div style={{ display: 'flex', gap: '0.5rem', alignItems: 'center' }}>
                <button
                  type="button"
                  onClick={() => { setAbierto(false); onAbrirEstudio(); }}
                  style={{
                    padding: '0.48rem 0.85rem',
                    borderRadius: '9px',
                    background: 'var(--accent)',
                    border: 'none',
                    color: '#0b0e14',
                    fontSize: '0.75rem',
                    fontWeight: 700,
                    cursor: 'pointer',
                    whiteSpace: 'nowrap',
                  }}
                >
                  + Clonar Audio
                </button>
                <button
                  type="button"
                  onClick={() => setAbierto(false)}
                  aria-label="Cerrar estudio vocal"
                  style={{
                    background: '#181e29',
                    border: '1px solid #2d3545',
                    borderRadius: '9px',
                    color: '#e5e7eb',
                    cursor: 'pointer',
                    padding: '0.48rem 0.78rem',
                    fontSize: '0.76rem',
                    fontWeight: 700,
                  }}
                >
                  Cerrar
                </button>
              </div>
            </div>

            {/* Buscador Principal Tactil */}
            <div style={{ position: 'relative', width: '100%' }}>
              <input
                type="text"
                autoFocus
                value={busqueda}
                onChange={(e) => setBusqueda(e.target.value)}
                placeholder="Buscar voz: Chile, Pi\u00f1era, Frutinovelas, Goku, Dross, Call Center..."
                style={{
                  width: '100%',
                  boxSizing: 'border-box',
                  padding: '0.72rem 2.4rem 0.72rem 0.95rem',
                  background: '#161c26',
                  border: '1px solid var(--border-strong)',
                  borderRadius: '11px',
                  color: '#f9fafb',
                  fontSize: '0.86rem',
                  outline: 'none',
                }}
              />
              {busqueda && (
                <button
                  type="button"
                  onClick={() => setBusqueda('')}
                  style={{
                    position: 'absolute',
                    right: '10px',
                    top: '50%',
                    transform: 'translateY(-50%)',
                    background: '#232b3a',
                    border: 'none',
                    borderRadius: '6px',
                    color: '#d1d5db',
                    cursor: 'pointer',
                    padding: '3px 7px',
                    fontSize: '0.75rem',
                    fontWeight: 700,
                  }}
                >
                  X
                </button>
              )}
            </div>

            {/* Historial de Recientes */}
            {recientes.length > 0 && (
              <div style={{ display: 'flex', gap: '0.4rem', alignItems: 'center', overflowX: 'auto', paddingBottom: '2px' }}>
                <span style={{ fontSize: '0.66rem', color: '#6b7280', fontWeight: 700, flexShrink: 0 }}>RECIENTES:</span>
                {recientes.map((rid) => {
                  const rinfo = catalogoVoces[rid];
                  if (!rinfo) return null;
                  return (
                    <button
                      key={rid}
                      type="button"
                      onClick={() => elegirVoz(rid)}
                      style={{
                        fontSize: '0.7rem',
                        padding: '4px 10px',
                        borderRadius: '7px',
                        background: '#1a202c',
                        border: '1px solid #2d3748',
                        color: '#e2e8f0',
                        cursor: 'pointer',
                        whiteSpace: 'nowrap',
                        flexShrink: 0,
                      }}
                    >
                      {limpiarEtiqueta(rinfo.nombre)}
                    </button>
                  );
                })}
              </div>
            )}

            {/* Pildoras de Categoria con Scroll Horizontal Suave en Celular */}
            <div
              className="harvis-pills-scroll"
              style={{
                display: 'flex',
                gap: '0.42rem',
                overflowX: 'auto',
                paddingBottom: '4px',
                flexShrink: 0,
                WebkitOverflowScrolling: 'touch',
              }}
            >
              {CATEGORIAS.map((cat) => {
                const activa = categoria === cat.id;
                const count = conteosPorCategoria[cat.id] || 0;
                return (
                  <button
                    key={cat.id}
                    type="button"
                    onClick={() => setCategoria(cat.id)}
                    style={{
                      padding: '0.38rem 0.78rem',
                      borderRadius: '999px',
                      fontSize: '0.73rem',
                      fontWeight: activa ? 700 : 500,
                      background: activa ? 'var(--accent)' : '#161c26',
                      color: activa ? '#0b0e14' : '#9ca3af',
                      border: activa ? '1px solid var(--accent)' : '1px solid #262f3f',
                      cursor: 'pointer',
                      whiteSpace: 'nowrap',
                      flexShrink: 0,
                    }}
                  >
                    {cat.label} ({count})
                  </button>
                );
              })}
            </div>

            {/* Cuadricula Responsiva de Tarjetas de Voz (1 col en movil, 2 cols en PC) */}
            <div
              className="harvis-dark-scroll"
              style={{
                flex: 1,
                overflowY: 'auto',
                overflowX: 'hidden',
                display: 'grid',
                gridTemplateColumns: 'repeat(auto-fill, minmax(min(100%, 310px), 1fr))',
                alignContent: 'start',
                gap: '0.55rem',
                paddingRight: '4px',
              }}
            >
              {vocesLocalesFiltradas.length === 0 ? (
                <div style={{ gridColumn: '1 / -1', padding: '1.5rem', textAlign: 'center', color: '#9ca3af', fontSize: '0.8rem', background: '#141923', borderRadius: '12px' }}>
                  No hay voces guardadas en esta categor&iacute;a con ese filtro. Prueba escribiendo arriba para buscar en el cat&aacute;logo global o clona un audio en 10 segundos.
                </div>
              ) : (
                vocesLocalesFiltradas.map(([id, info]) => {
                  const esActual = id === vozSeleccionada;
                  const sonando = preEscuchandoId === id;
                  return (
                    <div
                      key={id}
                      onClick={() => elegirVoz(id)}
                      style={{
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'space-between',
                        gap: '0.55rem',
                        padding: '0.68rem 0.82rem',
                        borderRadius: '12px',
                        background: esActual ? 'rgba(234, 179, 8, 0.14)' : '#151b25',
                        border: esActual ? '1px solid var(--accent)' : '1px solid #222b3a',
                        cursor: 'pointer',
                        minWidth: 0,
                        transition: 'border-color 0.15s ease',
                      }}
                    >
                      {/* Estrella Favorito */}
                      <button
                        type="button"
                        title="Fijar en Favoritas"
                        onClick={(e) => toggleFavorita(e, id)}
                        style={{
                          background: 'transparent',
                          border: 'none',
                          color: info.favorita ? '#facc15' : '#4b5563',
                          cursor: 'pointer',
                          padding: '4px',
                          display: 'flex',
                          alignItems: 'center',
                          flexShrink: 0,
                        }}
                      >
                        <svg width="16" height="16" viewBox="0 0 24 24" fill={info.favorita ? '#facc15' : 'none'} stroke="currentColor" strokeWidth="2">
                          <polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2" />
                        </svg>
                      </button>

                      {/* Titulo y Etiqueta */}
                      <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: '3px' }}>
                        <span
                          style={{
                            color: esActual ? 'var(--accent)' : '#f3f4f6',
                            fontSize: '0.82rem',
                            fontWeight: esActual ? 700 : 600,
                            whiteSpace: 'nowrap',
                            overflow: 'hidden',
                            textOverflow: 'ellipsis',
                          }}
                        >
                          {limpiarEtiqueta(info.nombre)}
                        </span>
                        <span style={{ fontSize: '0.68rem', color: '#9ca3af' }}>
                          {limpiarEtiqueta(info.tag)} {esActual ? ' \u00b7 ACTIVA' : ''}
                        </span>
                      </div>

                      {/* Botones Tactiles: Pre-escuchar y Eliminar */}
                      <div style={{ display: 'flex', gap: '0.35rem', flexShrink: 0 }}>
                        <button
                          type="button"
                          title="Escuchar muestra"
                          onClick={(e) => preEscuchar(e, id)}
                          style={{
                            width: '32px',
                            height: '32px',
                            borderRadius: '8px',
                            background: sonando ? 'var(--accent)' : '#202837',
                            border: '1px solid #303b4f',
                            color: sonando ? '#0b0e14' : 'var(--accent)',
                            cursor: 'pointer',
                            display: 'flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                          }}
                        >
                          <svg width="13" height="13" viewBox="0 0 24 24" fill="currentColor">
                            <polygon points="5 3 19 12 5 21 5 3" />
                          </svg>
                        </button>

                        <button
                          type="button"
                          title="Eliminar de la lista"
                          onClick={(e) => {
                            e.stopPropagation();
                            onEliminarVoz(id);
                          }}
                          style={{
                            width: '32px',
                            height: '32px',
                            borderRadius: '8px',
                            background: 'rgba(239, 68, 68, 0.14)',
                            border: '1px solid rgba(239, 68, 68, 0.4)',
                            color: '#f87171',
                            cursor: 'pointer',
                            display: 'flex',
                            alignItems: 'center',
                            justifyContent: 'center',
                          }}
                        >
                          <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4">
                            <line x1="18" y1="6" x2="6" y2="18" />
                            <line x1="6" y1="6" x2="18" y2="18" />
                          </svg>
                        </button>
                      </div>
                    </div>
                  );
                })
              )}
            </div>

            {/* Resultados Nube Global Fish Audio */}
            {busqueda.trim().length >= 2 && (
              <div className="harvis-dark-scroll" style={{ paddingTop: '0.6rem', borderTop: '1px dashed #2d3748', maxHeight: '185px', overflowY: 'auto', flexShrink: 0 }}>
                <div style={{ fontSize: '0.72rem', color: 'var(--accent)', fontWeight: 700, marginBottom: '0.4rem' }}>
                  {buscandoNube ? 'Buscando en Fish Audio Global...' : `Cat\u00e1logo Global Fish Audio (${resultadosNube.length})`}
                </div>
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(min(100%, 280px), 1fr))', gap: '0.4rem' }}>
                  {resultadosNube.map((item) => (
                    <div
                      key={item.id}
                      style={{
                        display: 'flex',
                        justifyContent: 'space-between',
                        alignItems: 'center',
                        gap: '0.5rem',
                        padding: '0.52rem 0.72rem',
                        borderRadius: '9px',
                        background: '#131924',
                        border: '1px solid #232d3f',
                      }}
                    >
                      <div style={{ minWidth: 0 }}>
                        <div style={{ fontSize: '0.78rem', color: '#f3f4f6', fontWeight: 600, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                          {limpiarEtiqueta(item.titulo)}
                        </div>
                        <div style={{ fontSize: '0.66rem', color: '#9ca3af' }}>
                          {item.autor} &middot; {item.usos} usos
                        </div>
                      </div>
                      <button
                        type="button"
                        onClick={() => instalarYUsarDeNube(item)}
                        style={{
                          flexShrink: 0,
                          padding: '0.38rem 0.72rem',
                          borderRadius: '8px',
                          background: 'var(--accent)',
                          color: '#0b0e14',
                          border: 'none',
                          fontSize: '0.72rem',
                          fontWeight: 700,
                          cursor: 'pointer',
                        }}
                      >
                        + Usar
                      </button>
                    </div>
                  ))}
                </div>
              </div>
            )}
          </div>
        </div>,
        document.body
      )
    : null;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '0.45rem', width: '100%' }}>
      {/* Boton Disparador Compacto y Responsivo */}
      <div style={{ display: 'flex', gap: '0.35rem', alignItems: 'stretch', width: '100%' }}>
        <button
          type="button"
          onClick={() => setAbierto(true)}
          style={{
            flex: 1,
            minWidth: 0,
            display: 'flex',
            justifyContent: 'space-between',
            alignItems: 'center',
            gap: '0.45rem',
            padding: '0.55rem 0.72rem',
            background: 'linear-gradient(135deg, rgba(255,255,255,0.05), rgba(234,179,8,0.08))',
            border: '1px solid var(--border-strong)',
            borderRadius: '10px',
            color: 'var(--text-primary)',
            fontSize: '0.76rem',
            fontWeight: 600,
            cursor: 'pointer',
            textAlign: 'left',
          }}
        >
          <div style={{ minWidth: 0, flex: 1, display: 'flex', flexDirection: 'column', gap: '2px' }}>
            <span style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', display: 'block' }}>
              {vozActualInfo ? limpiarEtiqueta(vozActualInfo.nombre) : 'Seleccionar voz...'}
            </span>
            <span style={{ fontSize: '0.64rem', color: 'var(--accent)', fontWeight: 600 }}>
              {limpiarEtiqueta(vozActualInfo?.tag)} &middot; Abrir cat&aacute;logo ({Object.keys(catalogoVoces).length})
            </span>
          </div>
          <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="var(--accent)" strokeWidth="2.2" style={{ flexShrink: 0 }}>
            <polyline points="6 9 12 15 18 9" />
          </svg>
        </button>

        {vozSeleccionada && (
          <button
            type="button"
            title="Quitar voz actual"
            onClick={() => onEliminarVoz(vozSeleccionada)}
            style={{
              flexShrink: 0,
              width: '34px',
              background: 'rgba(239, 68, 68, 0.14)',
              border: '1px solid rgba(239, 68, 68, 0.45)',
              color: '#f87171',
              borderRadius: '10px',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
            }}
          >
            <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4">
              <line x1="18" y1="6" x2="6" y2="18" />
              <line x1="6" y1="6" x2="18" y2="18" />
            </svg>
          </button>
        )}
      </div>

      {modalPortal}
    </div>
  );
}