import { useState, useEffect } from 'react';
import { getBackendUrls } from '../../services/config';
import { voice } from '../../utils/voiceEngine';
import { sfx } from '../../utils/soundEngine';

interface VoiceStudioModalProps {
  abierto: boolean;
  onClose: () => void;
  onVocesActualizadas: () => void;
}

interface FamosoItem {
  id: string;
  titulo: string;
  descripcion: string;
  tags: string[];
  usos: number;
  autor: string;
}

export function VoiceStudioModal({ abierto, onClose, onVocesActualizadas }: VoiceStudioModalProps) {
  const [fishKey, setFishKey] = useState('');
  const [tieneFish, setTieneFish] = useState(false);

  // Buscador de famosos y personajes en vivo
  const [busquedaFamoso, setBusquedaFamoso] = useState('');
  const [resultadosFamosos, setResultadosFamosos] = useState<FamosoItem[]>([]);
  const [buscando, setBuscando] = useState(false);

  // Clonación de voz propia
  const [nombreMuestra, setNombreMuestra] = useState('');
  const [transcripcion, setTranscripcion] = useState('');
  const [archivosMuestra, setArchivosMuestra] = useState<FileList | null>(null);
  const [estadoMsg, setEstadoMsg] = useState('');
  const [cargando, setCargando] = useState(false);

  useEffect(() => {
    if (!abierto) return;
    const { apiUrl } = getBackendUrls();
    fetch(`${apiUrl}/voces`)
      .then((r) => r.json())
      .then((data) => {
        setTieneFish(Boolean(data.tiene_fish));
      })
      .catch(() => {});
  }, [abierto]);

  if (!abierto) return null;

  const guardarApiKey = async () => {
    if (!fishKey.trim()) return;
    setCargando(true);
    setEstadoMsg('');
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/voces/config`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ fish_api_key: fishKey.trim() }),
      });
      const data = await res.json();
      if (data.ok) {
        sfx.playConfirm();
        setTieneFish(true);
        setFishKey('');
        onVocesActualizadas();
        setEstadoMsg('API Key de Fish Audio actualizada.');
      }
    } catch {
      setEstadoMsg('Error al guardar la API Key.');
    } finally {
      setCargando(false);
    }
  };

  const buscarFamososEnCatalogo = async (terminoOverride?: string) => {
    const q = (terminoOverride ?? busquedaFamoso).trim();
    if (q.length < 2) return;
    setBuscando(true);
    setEstadoMsg('');
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/voces/buscar-famosos?q=${encodeURIComponent(q)}`);
      const data = await res.json();
      if (data.ok) {
        setResultadosFamosos(data.resultados || []);
        if ((data.resultados || []).length === 0) {
          setEstadoMsg(`No se encontraron voces para "${q}". Prueba con otro nombre o en inglés.`);
        }
      } else {
        setEstadoMsg(data.error || 'No se pudo consultar el catálogo de Fish Audio.');
      }
    } catch {
      setEstadoMsg('Error de red al buscar voces de famosos.');
    } finally {
      setBuscando(false);
    }
  };

  const agregarFamosoYProbar = async (item: FamosoItem) => {
    setCargando(true);
    setEstadoMsg(`Agregando voz de ${item.titulo}...`);
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/voces/config`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          nuevo_famoso_nombre: item.titulo,
          nuevo_famoso_id: item.id,
        }),
      });
      const data = await res.json();
      if (data.ok) {
        sfx.playConfirm();
        if (data.voz_id) voice.setVoz(data.voz_id);
        onVocesActualizadas();
        setEstadoMsg(`Voz "${item.titulo}" agregada y seleccionada. Reproduciendo prueba...`);
        voice.hablar(`Hola, soy ${item.titulo}. Sistemas de Harvis listos y a tus órdenes.`, true);
      }
    } catch {
      setEstadoMsg('No se pudo agregar la voz seleccionada.');
    } finally {
      setCargando(false);
    }
  };

  const subirMuestraClonacion = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!nombreMuestra.trim() || !archivosMuestra || archivosMuestra.length === 0) return;
    setCargando(true);
    setEstadoMsg('Procesando audio y creando modelo de voz clonada...');
    try {
      const { apiUrl } = getBackendUrls();
      const form = new FormData();
      form.append('nombre', nombreMuestra.trim());
      form.append('transcripcion', transcripcion.trim());
      for (let i = 0; i < archivosMuestra.length; i++) {
        form.append('archivos', archivosMuestra[i]);
      }

      const res = await fetch(`${apiUrl}/voces/subir-muestra`, {
        method: 'POST',
        body: form,
      });
      const data = await res.json();
      if (data.ok) {
        sfx.playConfirm();
        voice.setVoz(data.voz_id);
        onVocesActualizadas();
        setNombreMuestra('');
        setTranscripcion('');
        setArchivosMuestra(null);
        setEstadoMsg('¡Tu voz clonada ya está lista y seleccionada! Reproduciendo prueba...');
        voice.hablar('Hola, esta es mi propia voz clonada hablando desde Harvis.', true);
      }
    } catch {
      setEstadoMsg('No se pudo procesar el archivo de audio.');
    } finally {
      setCargando(false);
    }
  };

  const sugerenciasRapidas = ['Goku español', 'Iron Man', 'Jarvis', 'Homero', 'Dross', 'Messi', 'Darth Vader'];

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div
        className="hud-panel"
        onClick={(e) => e.stopPropagation()}
        style={{ width: '100%', maxWidth: '650px', padding: '1.4rem', border: '1px solid var(--border-strong)', maxHeight: '90vh', overflowY: 'auto' }}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', borderBottom: '1px solid var(--border-subtle)', paddingBottom: '0.85rem', marginBottom: '1rem' }}>
          <div>
            <h2 className="hud-title" style={{ margin: 0, fontSize: '1.05rem' }}>ESTUDIO VOCAL: FAMOSOS & CLONACIÓN PROPIA</h2>
            <small style={{ color: 'var(--text-secondary)', fontSize: '0.75rem' }}>
              Catálogo público Fish Audio (+2M voces) y clonación desde notas de WhatsApp
            </small>
          </div>
          <button
            type="button"
            onClick={onClose}
            style={{ background: 'var(--bg-card)', border: '1px solid var(--border-subtle)', color: 'var(--text-secondary)', padding: '0.4rem 0.8rem', borderRadius: '8px', cursor: 'pointer' }}
          >
            Cerrar
          </button>
        </div>

        {/* 1. Buscador de Famosos y Personajes en Vivo */}
        <div style={{ background: 'var(--bg-card)', padding: '1rem', borderRadius: '12px', border: '1px solid var(--border-strong)', marginBottom: '1rem', display: 'flex', flexDirection: 'column', gap: '0.65rem' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
            <strong style={{ fontSize: '0.86rem', color: 'var(--text-primary)' }}>1. Buscar Voces de Famosos, Personajes y Actores</strong>
            <span className="live-badge">{tieneFish ? 'CATÁLOGO CONECTADO' : 'REQUIERE API KEY'}</span>
          </div>

          <div style={{ display: 'flex', gap: '0.45rem' }}>
            <input
              value={busquedaFamoso}
              onChange={(e) => setBusquedaFamoso(e.target.value)}
              onKeyDown={(e) => e.key === 'Enter' && buscarFamososEnCatalogo()}
              placeholder="Escribe un personaje o famoso (ej. Goku, Jarvis, Homero, Dross...)"
              style={{ flex: 1, padding: '0.55rem 0.75rem', background: 'var(--bg-input)', border: '1px solid var(--border-strong)', borderRadius: '8px', color: 'var(--text-primary)', fontSize: '0.78rem' }}
            />
            <button
              type="button"
              disabled={buscando}
              onClick={() => buscarFamososEnCatalogo()}
              style={{ padding: '0.55rem 1rem', background: 'var(--accent)', color: '#fff', border: 'none', borderRadius: '8px', fontWeight: 600, fontSize: '0.78rem', cursor: 'pointer' }}
            >
              {buscando ? 'Buscando...' : 'Buscar'}
            </button>
          </div>

          {/* Chips de búsqueda rápida */}
          <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap' }}>
            {sugerenciasRapidas.map((sug) => (
              <button
                key={sug}
                type="button"
                onClick={() => {
                  setBusquedaFamoso(sug);
                  buscarFamososEnCatalogo(sug);
                }}
                style={{ fontSize: '0.7rem', padding: '0.25rem 0.55rem', borderRadius: '999px', background: 'var(--bg-input)', border: '1px solid var(--border-subtle)', color: 'var(--text-secondary)', cursor: 'pointer' }}
              >
                {sug}
              </button>
            ))}
          </div>

          {/* Lista de resultados encontrados */}
          {resultadosFamosos.length > 0 && (
            <div style={{ display: 'flex', flexDirection: 'column', gap: '0.45rem', maxHeight: '210px', overflowY: 'auto', marginTop: '0.25rem', paddingRight: '4px' }}>
              {resultadosFamosos.map((item) => (
                <div
                  key={item.id}
                  style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.6rem', padding: '0.55rem 0.75rem', background: 'var(--bg-input)', borderRadius: '8px', border: '1px solid var(--border-subtle)' }}
                >
                  <div style={{ minWidth: 0 }}>
                    <div style={{ fontSize: '0.8rem', fontWeight: 600, color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                      {item.titulo}
                    </div>
                    <div style={{ fontSize: '0.69rem', color: 'var(--text-secondary)' }}>
                      Por {item.autor} · {item.usos.toLocaleString()} usos {item.tags.length > 0 ? `· ${item.tags.slice(0, 3).join(', ')}` : ''}
                    </div>
                  </div>
                  <button
                    type="button"
                    disabled={cargando}
                    onClick={() => agregarFamosoYProbar(item)}
                    style={{ flexShrink: 0, padding: '0.4rem 0.75rem', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', borderRadius: '6px', fontSize: '0.72rem', fontWeight: 600, cursor: 'pointer' }}
                  >
                    + Usar y Probar
                  </button>
                </div>
              ))}
            </div>
          )}
        </div>

        {/* 2. Clonar Tu Propia Voz */}
        <form onSubmit={subirMuestraClonacion} style={{ background: 'var(--bg-card)', padding: '1rem', borderRadius: '12px', border: '1px solid var(--border-subtle)', marginBottom: '1rem', display: 'flex', flexDirection: 'column', gap: '0.6rem' }}>
          <strong style={{ fontSize: '0.84rem', color: 'var(--text-primary)' }}>
            2. Clonar Tu Propia Voz desde Audio de WhatsApp (.OGG, .MP3, .WAV, .M4A)
          </strong>
          <input
            value={nombreMuestra}
            onChange={(e) => setNombreMuestra(e.target.value)}
            placeholder="Nombre de tu voz (ej. Walter)"
            style={{ width: '100%', padding: '0.55rem 0.75rem', background: 'var(--bg-input)', border: '1px solid var(--border-strong)', borderRadius: '8px', color: 'var(--text-primary)', fontSize: '0.78rem' }}
          />
          <input
            value={transcripcion}
            onChange={(e) => setTranscripcion(e.target.value)}
            placeholder="¿Qué dices en ese audio? (Opcional, mejora la precisión)"
            style={{ width: '100%', padding: '0.55rem 0.75rem', background: 'var(--bg-input)', border: '1px solid var(--border-subtle)', borderRadius: '8px', color: 'var(--text-primary)', fontSize: '0.76rem' }}
          />
          <input
            type="file"
            multiple
            accept="audio/*,video/mp4,.ogg,.opus,.m4a,.aac,.wma,.flac,.wav,.mp3"
            onChange={(e) => setArchivosMuestra(e.target.files)}
            style={{ fontSize: '0.75rem', color: 'var(--text-secondary)' }}
          />
          <button
            type="submit"
            disabled={cargando || !nombreMuestra.trim() || !archivosMuestra || archivosMuestra.length === 0}
            style={{ padding: '0.6rem 1rem', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', borderRadius: '8px', fontWeight: 600, fontSize: '0.76rem', cursor: 'pointer' }}
          >
            {cargando ? 'Procesando...' : 'Clonar Mi Voz Ahora'}
          </button>
        </form>

        {/* 3. API Key Fish Audio (Opcional si quieres cambiarla) */}
        <div style={{ background: 'var(--bg-card)', padding: '0.85rem 1rem', borderRadius: '12px', border: '1px solid var(--border-subtle)', display: 'flex', gap: '0.5rem', alignItems: 'center' }}>
          <input
            type="password"
            value={fishKey}
            onChange={(e) => setFishKey(e.target.value)}
            placeholder={tieneFish ? 'API Key Fish Audio activa (pega otra solo si deseas cambiarla)' : 'Pega aquí tu API Key de fish.audio...'}
            style={{ flex: 1, padding: '0.5rem 0.7rem', background: 'var(--bg-input)', border: '1px solid var(--border-subtle)', borderRadius: '8px', color: 'var(--text-primary)', fontSize: '0.75rem' }}
          />
          <button
            type="button"
            disabled={cargando || !fishKey.trim()}
            onClick={guardarApiKey}
            style={{ padding: '0.5rem 0.85rem', background: 'var(--bg-input)', border: '1px solid var(--border-strong)', color: 'var(--text-primary)', borderRadius: '8px', fontSize: '0.75rem', cursor: 'pointer' }}
          >
            Actualizar Key
          </button>
        </div>

        {estadoMsg && (
          <div style={{ marginTop: '0.85rem', padding: '0.65rem 0.85rem', background: 'var(--accent-soft)', borderRadius: '8px', color: 'var(--accent)', fontSize: '0.76rem' }}>
            {estadoMsg}
          </div>
        )}
      </div>
    </div>
  );
}
