Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Write-Utf8NoBom {
    param([string]$Path, [string]$Content)
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    $fullPath = Join-Path (Get-Location) $Path
    $dir = Split-Path $fullPath -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($fullPath, $Content, $utf8NoBom)
}

# ==============================================================================
# 1. COMPONENTE VISUAL PRO: VoiceSelectorHUD.tsx (ADAPTADO A voice.vozId)
# ==============================================================================
$voiceSelectorCode = @'
import { useState, useMemo, useRef, useEffect } from 'react';
import { voice } from '../../utils/voiceEngine';
import { sfx } from '../../utils/soundEngine';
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
  { id: 'favoritas', label: '★ Favoritas' },
  { id: 'chilenas', label: '🇨🇱 Chile & Personajes' },
  { id: 'frutinovelas', label: '🍓 Frutinovelas & Calle' },
  { id: 'anime', label: '🔥 Anime Latino' },
  { id: 'caricaturas', label: '🎬 Caricaturas' },
  { id: 'peliculas', label: '🎥 Películas' },
  { id: 'futbol', label: '⚽ Fútbol' },
  { id: 'callcenter', label: '🎧 Call Center' },
  { id: 'famosos', label: '⭐ Top Famosos' },
  { id: 'clonadas', label: '🎙️ Mi Voz' },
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
  const [categoria, setCategoria] = useState('chilenas');
  const [busqueda, setBusqueda] = useState('');
  const [resultadosNube, setResultadosNube] = useState<ResultadoNube[]>([]);
  const [buscandoNube, setBuscandoNube] = useState(false);
  const [preEscuchandoId, setPreEscuchandoId] = useState<string | null>(null);
  const [recientes, setRecientes] = useState<string[]>([]);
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
        const coincideTexto = !q || info.nombre.toLowerCase().includes(q) || (info.tag || '').toLowerCase().includes(q);
        return coincideCat && coincideTexto;
      })
      .sort((a, b) => (b[1].favorita ? 1 : 0) - (a[1].favorita ? 1 : 0));
  }, [catalogoVoces, categoria, busqueda]);

  const vozActualInfo = catalogoVoces[vozSeleccionada];

  const elegirVoz = (id: string) => {
    onSeleccionarVoz(id);
    setRecientes((prev) => [id, ...prev.filter((x) => x !== id)].slice(0, 4));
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
      sfx.playClick();
      onVocesActualizadas();
    } catch {
      // Silencioso
    }
  };

  const preEscuchar = (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    setPreEscuchandoId(id);
    voice.setVoz(id);
    voice.hablar('Qué pasa mi sangre, sistemas de Harvis en línea.', true);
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
        sfx.playConfirm();
        onVocesActualizadas();
        elegirVoz(data.voz_id);
      }
    } catch {
      // Silencioso
    }
  };

  return (
    <div ref={contenedorRef} style={{ position: 'relative', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
      {/* Botón Disparador Estilo HUD */}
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
            gap: '0.45rem',
            padding: '0.52rem 0.7rem',
            background: 'linear-gradient(135deg, rgba(255,255,255,0.05), rgba(234,179,8,0.08))',
            border: abierto ? '1px solid var(--accent)' : '1px solid var(--border-strong)',
            borderRadius: '10px',
            color: 'var(--text-primary)',
            fontSize: '0.75rem',
            fontWeight: 600,
            cursor: 'pointer',
            textAlign: 'left',
          }}
        >
          <div style={{ minWidth: 0, display: 'flex', flexDirection: 'column', gap: '2px' }}>
            <span style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {vozActualInfo ? vozActualInfo.nombre : 'Seleccionar identidad vocal...'}
            </span>
            <span style={{ fontSize: '0.62rem', color: 'var(--accent)', fontWeight: 700 }}>
              {vozActualInfo?.tag || '🇨🇱 Estudio Vocal'} · Clic para buscar / filtrar
            </span>
          </div>
          <span style={{ color: 'var(--accent)', fontSize: '0.72rem', flexShrink: 0 }}>
            {abierto ? '▲' : '▼'}
          </span>
        </button>

        {vozSeleccionada && (
          <button
            type="button"
            title="Descartar esta voz de la lista"
            onClick={() => onEliminarVoz(vozSeleccionada)}
            style={{
              flexShrink: 0,
              width: '32px',
              height: '38px',
              background: 'rgba(239, 68, 68, 0.14)',
              border: '1px solid rgba(239, 68, 68, 0.45)',
              color: '#f87171',
              borderRadius: '10px',
              fontWeight: 700,
              fontSize: '0.8rem',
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

      {/* Panel Flotante Glassmorphism */}
      {abierto && (
        <div
          style={{
            position: 'fixed',
            top: '90px',
            left: '24px',
            width: '420px',
            maxWidth: 'calc(100vw - 32px)',
            maxHeight: '78vh',
            background: 'rgba(11, 15, 22, 0.97)',
            backdropFilter: 'blur(18px)',
            border: '1px solid var(--accent)',
            borderRadius: '16px',
            boxShadow: '0 24px 60px rgba(0,0,0,0.92)',
            zIndex: 9999,
            display: 'flex',
            flexDirection: 'column',
            padding: '0.95rem',
            gap: '0.65rem',
          }}
        >
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
            <div>
              <span style={{ fontSize: '0.74rem', fontWeight: 800, letterSpacing: '0.09em', color: 'var(--accent)' }}>
                ESTUDIO DE IDENTIDAD VOCAL
              </span>
              <div style={{ fontSize: '0.65rem', color: '#9ca3af' }}>
                {Object.keys(catalogoVoces).length} voces cargadas · Buscador global conectado
              </div>
            </div>
            <div style={{ display: 'flex', gap: '0.4rem', alignItems: 'center' }}>
              <button
                type="button"
                onClick={() => { setAbierto(false); onAbrirEstudio(); }}
                style={{
                  padding: '0.3rem 0.6rem',
                  borderRadius: '7px',
                  background: 'var(--accent-soft)',
                  border: '1px solid var(--accent)',
                  color: 'var(--accent)',
                  fontSize: '0.67rem',
                  fontWeight: 700,
                  cursor: 'pointer',
                }}
              >
                + Clonar 10s
              </button>
              <button
                type="button"
                onClick={() => setAbierto(false)}
                style={{ background: '#161b22', border: '1px solid #30363d', borderRadius: '7px', color: '#9ca3af', cursor: 'pointer', padding: '0.25rem 0.5rem', fontSize: '0.78rem' }}
              >
                ✕
              </button>
            </div>
          </div>

          <div style={{ position: 'relative' }}>
            <input
              type="text"
              autoFocus
              value={busqueda}
              onChange={(e) => setBusqueda(e.target.value)}
              placeholder="Buscar: Piñera, Loco Rene, Chile, Frutinovelas, Goku..."
              style={{
                width: '100%',
                padding: '0.58rem 2rem 0.58rem 0.8rem',
                background: '#161b22',
                border: '1px solid var(--accent)',
                borderRadius: '10px',
                color: '#f3f5f8',
                fontSize: '0.79rem',
                outline: 'none',
              }}
            />
            {busqueda && (
              <button
                type="button"
                onClick={() => setBusqueda('')}
                style={{ position: 'absolute', right: '8px', top: '50%', transform: 'translateY(-50%)', background: 'transparent', border: 'none', color: '#9ca3af', cursor: 'pointer', fontSize: '0.8rem' }}
              >
                ✕
              </button>
            )}
          </div>

          {recientes.length > 0 && (
            <div style={{ display: 'flex', gap: '0.3rem', alignItems: 'center', flexWrap: 'wrap' }}>
              <span style={{ fontSize: '0.63rem', color: '#6b7280', fontWeight: 700 }}>RECIENTES:</span>
              {recientes.map((rid) => {
                const rinfo = catalogoVoces[rid];
                if (!rinfo) return null;
                return (
                  <button
                    key={rid}
                    type="button"
                    onClick={() => elegirVoz(rid)}
                    style={{
                      fontSize: '0.64rem',
                      padding: '2px 7px',
                      borderRadius: '6px',
                      background: '#1c2128',
                      border: '1px solid #30363d',
                      color: '#d1d5db',
                      cursor: 'pointer',
                      maxWidth: '115px',
                      whiteSpace: 'nowrap',
                      overflow: 'hidden',
                      textOverflow: 'ellipsis',
                    }}
                  >
                    {rinfo.nombre}
                  </button>
                );
              })}
            </div>
          )}

          <div style={{ display: 'flex', gap: '0.32rem', flexWrap: 'wrap' }}>
            {CATEGORIAS.map((cat) => {
              const activa = categoria === cat.id;
              const count = conteosPorCategoria[cat.id] || 0;
              return (
                <button
                  key={cat.id}
                  type="button"
                  onClick={() => setCategoria(cat.id)}
                  style={{
                    padding: '0.26rem 0.58rem',
                    borderRadius: '999px',
                    fontSize: '0.67rem',
                    fontWeight: activa ? 700 : 500,
                    background: activa ? 'var(--accent)' : '#161b22',
                    color: activa ? '#0b0e14' : '#9ca3af',
                    border: activa ? '1px solid var(--accent)' : '1px solid #262c36',
                    cursor: 'pointer',
                  }}
                >
                  {cat.label} ({count})
                </button>
              );
            })}
          </div>

          <div style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.38rem', paddingRight: '3px' }}>
            {vocesLocalesFiltradas.map(([id, info]) => {
              const esActual = id === vozSeleccionada;
              const sonando = preEscuchandoId === id;
              return (
                <div
                  key={id}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: '0.45rem',
                    padding: '0.5rem 0.65rem',
                    borderRadius: '10px',
                    background: esActual ? 'rgba(234, 179, 8, 0.14)' : '#161b22',
                    border: esActual ? '1px solid var(--accent)' : '1px solid #21262d',
                  }}
                >
                  <button
                    type="button"
                    title="Marcar como favorita"
                    onClick={(e) => toggleFavorita(e, id)}
                    style={{
                      background: 'transparent',
                      border: 'none',
                      color: info.favorita ? '#facc15' : '#4b5563',
                      fontSize: '0.85rem',
                      cursor: 'pointer',
                      padding: 0,
                    }}
                  >
                    ★
                  </button>

                  <button
                    type="button"
                    onClick={() => elegirVoz(id)}
                    style={{
                      flex: 1,
                      minWidth: 0,
                      background: 'transparent',
                      border: 'none',
                      textAlign: 'left',
                      cursor: 'pointer',
                      display: 'flex',
                      flexDirection: 'column',
                      gap: '2px',
                    }}
                  >
                    <span
                      style={{
                        color: esActual ? 'var(--accent)' : '#f3f4f6',
                        fontSize: '0.76rem',
                        fontWeight: esActual ? 700 : 500,
                        whiteSpace: 'nowrap',
                        overflow: 'hidden',
                        textOverflow: 'ellipsis',
                      }}
                    >
                      {info.nombre}
                    </span>
                    <span style={{ fontSize: '0.62rem', color: '#9ca3af' }}>
                      {info.tag || '☁️ Fish Pro'} {esActual ? '· ACTIVA' : ''}
                    </span>
                  </button>

                  <button
                    type="button"
                    title="Pre-escuchar esta voz"
                    onClick={(e) => preEscuchar(e, id)}
                    style={{
                      padding: '4px 8px',
                      borderRadius: '6px',
                      background: sonando ? 'var(--accent)' : '#21262d',
                      border: '1px solid #30363d',
                      color: sonando ? '#0b0e14' : 'var(--accent)',
                      fontSize: '0.68rem',
                      fontWeight: 700,
                      cursor: 'pointer',
                    }}
                  >
                    {sonando ? '🔊' : '▶'}
                  </button>

                  <button
                    type="button"
                    title="Eliminar voz"
                    onClick={(e) => {
                      e.stopPropagation();
                      onEliminarVoz(id);
                    }}
                    style={{
                      padding: '4px 7px',
                      borderRadius: '6px',
                      background: 'rgba(239, 68, 68, 0.12)',
                      border: '1px solid rgba(239, 68, 68, 0.35)',
                      color: '#f87171',
                      fontSize: '0.68rem',
                      cursor: 'pointer',
                    }}
                  >
                    ✕
                  </button>
                </div>
              );
            })}

            {busqueda.trim().length >= 2 && (
              <div style={{ marginTop: '0.45rem', paddingTop: '0.5rem', borderTop: '1px dashed #30363d' }}>
                <div style={{ fontSize: '0.68rem', color: 'var(--accent)', fontWeight: 700, marginBottom: '0.38rem' }}>
                  {buscandoNube ? 'Buscando en el catálogo global de Fish Audio...' : `Catálogo Global Fish Audio (${resultadosNube.length})`}
                </div>
                {resultadosNube.map((item) => (
                  <div
                    key={item.id}
                    style={{
                      display: 'flex',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      gap: '0.45rem',
                      padding: '0.45rem 0.65rem',
                      borderRadius: '9px',
                      background: '#121822',
                      border: '1px solid #1f2937',
                      marginBottom: '0.32rem',
                    }}
                  >
                    <div style={{ minWidth: 0 }}>
                      <div style={{ fontSize: '0.74rem', color: '#f3f4f6', fontWeight: 600, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                        {item.titulo}
                      </div>
                      <div style={{ fontSize: '0.63rem', color: '#9ca3af' }}>
                        Por {item.autor} · {item.usos} usos
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => instalarYUsarDeNube(item)}
                      style={{
                        flexShrink: 0,
                        padding: '0.3rem 0.6rem',
                        borderRadius: '7px',
                        background: 'var(--accent)',
                        color: '#0b0e14',
                        border: 'none',
                        fontSize: '0.68rem',
                        fontWeight: 700,
                        cursor: 'pointer',
                      }}
                    >
                      + Agregar
                    </button>
                  </div>
                ))}

                {!buscandoNube && resultadosNube.length === 0 && vocesLocalesFiltradas.length === 0 && (
                  <div style={{ padding: '0.7rem', background: '#161b22', borderRadius: '10px', fontSize: '0.72rem', color: '#9ca3af', textAlign: 'center' }}>
                    Nadie ha subido todavía esa voz pública a Fish Audio.
                    <br />
                    <button
                      type="button"
                      onClick={() => { setAbierto(false); onAbrirEstudio(); }}
                      style={{ marginTop: '0.45rem', padding: '0.38rem 0.75rem', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', borderRadius: '7px', fontSize: '0.71rem', fontWeight: 700, cursor: 'pointer' }}
                    >
                      Clonarla en 10s con un audio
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
# 2. INYECTAR VoiceSelectorHUD EN EL ARCHIVO REAL: LeftCorePanel.tsx
# ==============================================================================
$leftCorePanelCode = @'
import { useState, useEffect, useCallback } from 'react';
import type { EstadoCore } from '../../types/harvis';
import { CyberIcon } from '../icons/CyberIcon';
import { sfx } from '../../utils/soundEngine';
import { voice } from '../../utils/voiceEngine';
import { getBackendUrls } from '../../services/config';
import { VoiceSelectorHUD, type VozItemHUD } from './VoiceSelectorHUD';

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
  const [vozSeleccionada, setVozSeleccionada] = useState(voice.vozId);
  const [velocidad, setVelocidad] = useState(voice.velocidad);
  const [catalogoVoces, setCatalogoVoces] = useState<Record<string, VozItemHUD>>({
    'edge:es-CL-LorenzoNeural': {
      id: 'edge:es-CL-LorenzoNeural',
      nombre: 'Lorenzo — Voz Chilena Natural',
      motor: 'edge',
      categoria: 'chilenas',
      tag: '🇨🇱 Chile',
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
              tag: info.tag || '🇨🇱 Chile',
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
    voice.hablar('Sincronización vocal completada. Todos los sistemas listos.', true);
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

  const handleCambiarVelocidad = (nuevaVel: string) => {
    setVelocidad(nuevaVel);
    voice.setVelocidad(nuevaVel);
    voice.hablar('Cadencia vocal calibrada.', true);
  };

  return (
    <aside className="hud-panel" style={{ padding: '1rem', display: 'flex', flexDirection: 'column', justifyContent: 'space-between', gap: '0.75rem', overflowY: 'auto' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <span style={{ fontSize: '0.7rem', color: 'var(--text-muted)', fontWeight: 600, letterSpacing: '0.08em' }}>NÚCLEO</span>
        <span style={{
          fontSize: '0.66rem',
          padding: '3px 9px',
          borderRadius: '999px',
          background: 'var(--accent-soft)',
          border: '1px solid var(--border-subtle)',
          color: colorEstado,
          fontWeight: 600
        }}>
          ● {hablando ? 'HABLANDO...' : estadoSistema}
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

      {/* Selector de Voz HUD Avanzado + Estudio de Clonación */}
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
              onClick={() => voice.hablar('Prueba de voz natural completada. Sistemas en línea.', true)}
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
            { id: '+12%', label: 'Ágil' },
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
          onClick={() => onEjecutarComando('diagnóstico completo del sistema')}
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
          Diagnóstico
        </button>
      </div>
    </aside>
  );
}
'@
Write-Utf8NoBom -Path "frontend/src/components/hud/LeftCorePanel.tsx" -Content $leftCorePanelCode

# ==============================================================================
# 3. RECONSTRUIR FRONTEND EN DOCKER PARA APLICAR EL CAMBIO AL INSTANTE
# ==============================================================================
docker compose up -d --build frontend
Write-Host "`n✅ LeftCorePanel.tsx actualizado con VoiceSelectorHUD y reconstruido en Docker!" -ForegroundColor Green