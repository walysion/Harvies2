import { useState } from 'react';
import type { PildoraCategoria, CategoriaId } from '../../types/harvis';
import { PILDORAS_HARVIS, CATEGORIAS_HUD } from '../../data/pildorasData';
import { CyberIcon } from '../icons/CyberIcon';
import { sfx } from '../../utils/soundEngine';

interface CenterWorkspaceProps {
  categoriaActiva: CategoriaId;
  onCambiarCategoria: (c: CategoriaId) => void;
  onSelectPildora: (p: PildoraCategoria) => void;
  onHoverComando: (cmd: string | null) => void;
}

export function CenterWorkspace({
  categoriaActiva,
  onCambiarCategoria,
  onSelectPildora,
  onHoverComando
}: CenterWorkspaceProps) {
  const [filtro, setFiltro] = useState('');
  const [compacto, setCompacto] = useState(false);
  const [favoritos, setFavoritos] = useState<string[]>(() => {
    const saved = localStorage.getItem('harvis_favs');
    return saved ? JSON.parse(saved) : ['cine', 'musica', 'dev', 'telemetria', 'puente', 'notas'];
  });

  const toggleFavorito = (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    sfx.playBlip(950, 0.04);
    const nuevos = favoritos.includes(id)
      ? favoritos.filter((f) => f !== id)
      : [...favoritos, id];
    setFavoritos(nuevos);
    localStorage.setItem('harvis_favs', JSON.stringify(nuevos));
  };

  const catInfo = CATEGORIAS_HUD.find((c) => c.id === categoriaActiva) || CATEGORIAS_HUD[0];

  const modulosFiltrados = PILDORAS_HARVIS.filter((p) => {
    const coincideTexto =
      p.titulo.toLowerCase().includes(filtro.toLowerCase()) ||
      p.subtitulo.toLowerCase().includes(filtro.toLowerCase());
    if (!coincideTexto) return false;
    if (filtro.trim()) return true;
    if (categoriaActiva === 'favoritos') return favoritos.includes(p.id);
    return p.categoria === categoriaActiva;
  });

  return (
    <main className="hud-panel" style={{ padding: '1.15rem', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      {/* Navegación por Pestañas Limpia estilo Apple / Linear */}
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: '0.4rem', marginBottom: '0.9rem', borderBottom: '1px solid var(--border-subtle)', paddingBottom: '0.8rem' }}>
        {CATEGORIAS_HUD.map((cat, idx) => {
          const activa = categoriaActiva === cat.id && !filtro.trim();
          return (
            <button
              key={cat.id}
              type="button"
              onClick={() => {
                sfx.playBlip(720 + idx * 45, 0.04);
                setFiltro('');
                onCambiarCategoria(cat.id);
              }}
              style={{
                background: activa ? 'var(--accent-soft)' : 'transparent',
                border: `1px solid ${activa ? 'var(--accent)' : 'transparent'}`,
                color: activa ? 'var(--accent)' : 'var(--text-secondary)',
                borderRadius: '10px',
                padding: '0.45rem 0.8rem',
                fontFamily: 'var(--font-sans)',
                fontSize: '0.76rem',
                fontWeight: activa ? 600 : 500,
                cursor: 'pointer',
                display: 'flex',
                alignItems: 'center',
                gap: '6px',
                transition: 'all 0.18s ease'
              }}
            >
              <CyberIcon name={cat.iconoId} size={15} color={activa ? 'var(--accent)' : 'var(--text-secondary)'} />
              <span>{cat.nombre}</span>
            </button>
          );
        })}
      </div>

      {/* Sub-barra de búsqueda */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.6rem', marginBottom: '0.9rem' }}>
        <span style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', fontWeight: 600 }}>
          {filtro.trim() ? 'Resultados' : catInfo.nombre} <span style={{ color: 'var(--text-muted)' }}>({modulosFiltrados.length})</span>
        </span>
        <div style={{ display: 'flex', gap: '0.45rem' }}>
          <input
            value={filtro}
            onChange={(e) => setFiltro(e.target.value)}
            placeholder="Filtrar módulos..."
            style={{
              background: 'var(--bg-input)',
              border: '1px solid var(--border-subtle)',
              borderRadius: '9px',
              padding: '0.38rem 0.75rem',
              color: 'var(--text-primary)',
              fontFamily: 'var(--font-sans)',
              fontSize: '0.76rem',
              outline: 'none'
            }}
          />
          <button
            type="button"
            onClick={() => setCompacto(!compacto)}
            style={{
              background: 'var(--bg-card)',
              border: '1px solid var(--border-subtle)',
              borderRadius: '9px',
              padding: '0.38rem 0.7rem',
              color: 'var(--text-secondary)',
              cursor: 'pointer',
              fontFamily: 'var(--font-sans)',
              fontSize: '0.72rem'
            }}
          >
            {compacto ? 'Detalle' : 'Compacto'}
          </button>
        </div>
      </div>

      {/* Grid de Tarjetas Limpias con Squircles */}
      <div className="bento-grid" style={{ overflowY: 'auto', paddingRight: '4px', flex: 1, alignContent: 'start' }}>
        {modulosFiltrados.map((p) => {
          const esFav = favoritos.includes(p.id);
          return (
            <div
              key={p.id}
              onClick={() => {
                sfx.playBlip(840, 0.05);
                onSelectPildora(p);
              }}
              onMouseEnter={() => onHoverComando(`Módulo: ${p.titulo}`)}
              onMouseLeave={() => onHoverComando(null)}
              className="bento-card"
            >
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                <div className="apple-squircle">
                  <CyberIcon name={p.iconoId} size={19} color="var(--accent)" />
                </div>

                <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                  {p.badgeVivo && <span className="live-badge">{p.badgeVivo}</span>}
                  <button
                    type="button"
                    onClick={(e) => toggleFavorito(e, p.id)}
                    title={esFav ? 'Quitar de Fijados' : 'Fijar en Inicio'}
                    style={{ background: 'none', border: 'none', padding: '2px', cursor: 'pointer' }}
                  >
                    <CyberIcon name="star" size={15} filled={esFav} color={esFav ? '#f59e0b' : 'var(--text-muted)'} />
                  </button>
                </div>
              </div>

              <div>
                <div style={{ fontWeight: 600, fontSize: '0.86rem', color: 'var(--text-primary)' }}>
                  {p.titulo}
                </div>
                {!compacto && (
                  <div style={{ fontSize: '0.74rem', color: 'var(--text-secondary)', marginTop: '4px', lineHeight: '1.38' }}>
                    {p.subtitulo}
                  </div>
                )}
              </div>
            </div>
          );
        })}
      </div>
    </main>
  );
}
