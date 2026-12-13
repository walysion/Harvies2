import { useState, useEffect, useRef } from 'react';
import { createPortal } from 'react-dom';
import { getBackendUrls } from '../../services/config';

interface SuperCommandHubProps {
  abierto: boolean;
  onClose: () => void;
}

interface ArchivoItem {
  nombre: string;
  es_dir: boolean;
  tam_kb: number;
  ruta: string;
}

export function SuperCommandHub({ abierto, onClose }: SuperCommandHubProps) {
  const [tab, setTab] = useState<'apps' | 'archivos' | 'ventanas' | 'portapapeles' | 'seguridad'>('apps');
  const [carpeta, setCarpeta] = useState<'downloads' | 'desktop' | 'documents'>('downloads');
  const [archivos, setArchivos] = useState<ArchivoItem[]>([]);
  const [ventanaActiva, setVentanaActiva] = useState('Escritorio Windows');
  const [estadoBooster, setEstadoBooster] = useState('');

  // Portapapeles Universal (15 items)
  const [nuevoClip, setNuevoClip] = useState('');
  const [historialClip, setHistorialClip] = useState<string[]>([
    'http://192.168.1.86:5175',
    'Diagn\u00f3stico H.A.R.V.I.S. activo',
  ]);

  // Seguridad PIN 4 digitos
  const [pinGuardado, setPinGuardado] = useState(() => localStorage.getItem('harvis_pin') || '');
  const [pinInput, setPinInput] = useState('');
  const [desbloqueado, setDesbloqueado] = useState(() => !localStorage.getItem('harvis_pin'));

  const wsRef = useRef<WebSocket | null>(null);

  // Bloquear scroll del fondo en celular mientras el modal este abierto
  useEffect(() => {
    if (!abierto) return;
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = prevOverflow;
    };
  }, [abierto]);

  useEffect(() => {
    if (!abierto) return;
    const { wsUrl } = getBackendUrls();
    const ws = new WebSocket(wsUrl.replace(/\/ws$/, '/ws/remoto'));
    wsRef.current = ws;

    ws.onopen = () => {
      ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'listar_archivos', carpeta } }));
    };
    ws.onmessage = (ev) => {
      try {
        const msg = JSON.parse(ev.data);
        if (msg.tipo === 'lista_archivos' && Array.isArray(msg.archivos)) {
          setArchivos(msg.archivos);
        } else if (msg.tipo === 'ventana_activa') {
          setVentanaActiva(msg.titulo);
        } else if (msg.tipo === 'booster_ok') {
          setEstadoBooster(msg.mensaje);
          setTimeout(() => setEstadoBooster(''), 4500);
        }
      } catch {}
    };

    return () => {
      ws.close();
      wsRef.current = null;
    };
  }, [abierto, carpeta]);

  const enviar = (accion: Record<string, unknown>) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion }));
    }
  };

  if (!abierto) return null;

  return createPortal(
    <div
      onClick={onClose}
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(4, 6, 11, 0.9)',
        backdropFilter: 'blur(14px)',
        zIndex: 999999,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 'clamp(8px, 2vw, 20px)',
      }}
    >
      <div
        onClick={(e) => e.stopPropagation()}
        style={{
          width: '100%',
          maxWidth: '740px',
          height: 'min(90dvh, 740px)',
          background: 'linear-gradient(180deg, #101623 0%, #080b12 100%)',
          border: '1px solid var(--accent)',
          borderRadius: '18px',
          display: 'flex',
          flexDirection: 'column',
          padding: 'clamp(0.85rem, 2.2vw, 1.25rem)',
          gap: '0.7rem',
          overflow: 'hidden',
        }}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem' }}>
          <div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, color: 'var(--accent)', letterSpacing: '0.08em' }}>
              CENTRO DE AUTOMATIZACI&Oacute;N &amp; APPS PC
            </div>
            <div style={{ fontSize: '0.68rem', color: '#94a3b8' }}>
              Ventana activa: <strong style={{ color: '#e2e8f0' }}>{ventanaActiva}</strong>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            style={{ padding: '0.42rem 0.8rem', borderRadius: '9px', background: '#1e293b', border: '1px solid #334155', color: '#f8fafc', fontSize: '0.74rem', fontWeight: 700, cursor: 'pointer' }}
          >
            Cerrar
          </button>
        </div>

        {/* Gaming Booster Banner */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', background: 'linear-gradient(90deg, rgba(16,185,129,0.16), rgba(56,189,248,0.08))', border: '1px solid rgba(16,185,129,0.45)', borderRadius: '11px', padding: '0.55rem 0.8rem', gap: '0.5rem' }}>
          <div style={{ fontSize: '0.72rem', color: '#e2e8f0' }}>
            {estadoBooster || 'Optimiza RAM y activa energ\u00eda Alto Rendimiento antes de jugar'}
          </div>
          <button
            type="button"
            onClick={() => enviar({ tipo: 'gaming_booster' })}
            style={{ flexShrink: 0, padding: '0.42rem 0.78rem', borderRadius: '8px', background: '#10b981', border: 'none', color: '#06120e', fontSize: '0.72rem', fontWeight: 800, cursor: 'pointer' }}
          >
            Gaming Booster
          </button>
        </div>

        {/* Tabs */}
        <div className="harvis-pills-scroll" style={{ display: 'flex', gap: '0.4rem', overflowX: 'auto', paddingBottom: '4px', flexShrink: 0 }}>
          {[
            { id: 'apps', label: 'Lanzador Apps' },
            { id: 'archivos', label: 'Explorador Archivos' },
            { id: 'ventanas', label: 'Ventanas & Monitor' },
            { id: 'portapapeles', label: 'Portapapeles' },
            { id: 'seguridad', label: 'PIN Seguridad' },
          ].map((t) => (
            <button
              key={t.id}
              type="button"
              onClick={() => setTab(t.id as typeof tab)}
              style={{
                padding: '0.38rem 0.78rem',
                borderRadius: '999px',
                fontSize: '0.72rem',
                fontWeight: 700,
                background: tab === t.id ? 'var(--accent)' : '#161f2e',
                color: tab === t.id ? '#0b0e14' : '#94a3b8',
                border: 'none',
                cursor: 'pointer',
                whiteSpace: 'nowrap',
              }}
            >
              {t.label}
            </button>
          ))}
        </div>

        <div className="harvis-dark-scroll" style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.65rem' }}>
          {!desbloqueado ? (
            <div style={{ padding: '1.5rem', background: '#131b2b', borderRadius: '12px', textAlign: 'center', display: 'flex', flexDirection: 'column', gap: '0.6rem', alignItems: 'center' }}>
              <div style={{ fontSize: '0.8rem', fontWeight: 700, color: 'var(--accent)' }}>INGRESA TU PIN DE 4 D&Iacute;GITOS</div>
              <input
                type="password"
                maxLength={4}
                value={pinInput}
                onChange={(e) => setPinInput(e.target.value)}
                placeholder="****"
                style={{ width: '120px', textAlign: 'center', fontSize: '1.1rem', padding: '0.5rem', borderRadius: '8px', background: '#0b101b', border: '1px solid var(--accent)', color: '#fff' }}
              />
              <button
                type="button"
                onClick={() => { if (pinInput === pinGuardado) setDesbloqueado(true); }}
                style={{ padding: '0.48rem 1rem', borderRadius: '8px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, cursor: 'pointer' }}
              >
                Desbloquear
              </button>
            </div>
          ) : (
            <>
              {/* TAB 1: LANZADOR DE APPS Y JUEGOS */}
              {tab === 'apps' && (
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(145px, 1fr))', gap: '0.55rem' }}>
                  {[
                    { id: 'chrome', label: 'Google Chrome' },
                    { id: 'vscode', label: 'Visual Studio Code' },
                    { id: 'spotify', label: 'Spotify M\u00fasica' },
                    { id: 'discord', label: 'Discord Voz' },
                    { id: 'steam', label: 'Steam Juegos' },
                    { id: 'explorer', label: 'Explorador Archivos' },
                    { id: 'taskmgr', label: 'Admin. de Tareas' },
                    { id: 'calc', label: 'Calculadora' },
                  ].map((app) => (
                    <button
                      key={app.id}
                      type="button"
                      onClick={() => enviar({ tipo: 'lanzar_app', app: app.id })}
                      style={{
                        padding: '0.85rem 0.65rem',
                        borderRadius: '11px',
                        background: '#141d2e',
                        border: '1px solid #24314a',
                        color: '#f1f5f9',
                        fontSize: '0.75rem',
                        fontWeight: 700,
                        cursor: 'pointer',
                        textAlign: 'center',
                      }}
                    >
                      {app.label}
                    </button>
                  ))}
                </div>
              )}

              {/* TAB 2: EXPLORADOR DE ARCHIVOS REMOTO */}
              {tab === 'archivos' && (
                <>
                  <div style={{ display: 'flex', gap: '0.4rem' }}>
                    {[
                      { id: 'downloads', label: 'Descargas' },
                      { id: 'desktop', label: 'Escritorio' },
                      { id: 'documents', label: 'Documentos' },
                    ].map((c) => (
                      <button
                        key={c.id}
                        type="button"
                        onClick={() => setCarpeta(c.id as typeof carpeta)}
                        style={{
                          padding: '0.38rem 0.75rem',
                          borderRadius: '8px',
                          background: carpeta === c.id ? '#38bdf8' : '#161f2e',
                          color: carpeta === c.id ? '#07111a' : '#cbd5e1',
                          border: 'none',
                          fontSize: '0.72rem',
                          fontWeight: 700,
                          cursor: 'pointer',
                        }}
                      >
                        {c.label}
                      </button>
                    ))}
                  </div>

                  <div style={{ display: 'flex', flexDirection: 'column', gap: '0.35rem' }}>
                    {archivos.map((a) => (
                      <div key={a.ruta} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.45rem 0.68rem', borderRadius: '8px', background: '#141d2e', fontSize: '0.73rem' }}>
                        <span style={{ color: a.es_dir ? 'var(--accent)' : '#f1f5f9', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                          {a.es_dir ? `[Carpeta] ${a.nombre}` : `${a.nombre} (${a.tam_kb} KB)`}
                        </span>
                        <button
                          type="button"
                          onClick={() => enviar({ tipo: 'abrir_archivo_pc', ruta: a.ruta })}
                          style={{ flexShrink: 0, padding: '3px 8px', borderRadius: '6px', background: 'rgba(56,189,248,0.16)', border: '1px solid rgba(56,189,248,0.45)', color: '#38bdf8', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}
                        >
                          Abrir en PC
                        </button>
                      </div>
                    ))}
                  </div>
                </>
              )}

              {/* TAB 3: CONTROL DE VENTANAS Y MONITORES */}
              {tab === 'ventanas' && (
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.55rem' }}>
                  {[
                    { modo: 'minimizar_todo', label: 'Mostrar Escritorio (Win+D)' },
                    { modo: 'maximizar', label: 'Maximizar Ventana' },
                    { modo: 'cambiar_app', label: 'Cambiar Programa (Alt+Tab)' },
                    { modo: 'mover_monitor', label: 'Mover a Otro Monitor' },
                    { modo: 'cerrar_ventana', label: 'Cerrar Ventana (Alt+F4)' },
                  ].map((v) => (
                    <button
                      key={v.modo}
                      type="button"
                      onClick={() => enviar({ tipo: 'control_ventana', modo: v.modo })}
                      style={{ padding: '0.78rem', borderRadius: '10px', background: '#141d2e', border: '1px solid #24314a', color: '#f1f5f9', fontSize: '0.74rem', fontWeight: 700, cursor: 'pointer' }}
                    >
                      {v.label}
                    </button>
                  ))}
                </div>
              )}

              {/* TAB 4: PORTAPAPELES UNIVERSAL */}
              {tab === 'portapapeles' && (
                <>
                  <div style={{ display: 'flex', gap: '0.4rem' }}>
                    <input
                      type="text"
                      value={nuevoClip}
                      onChange={(e) => setNuevoClip(e.target.value)}
                      placeholder="Guardar texto o link en portapapeles compartido..."
                      style={{ flex: 1, padding: '0.55rem 0.75rem', borderRadius: '9px', background: '#161f2e', border: '1px solid #2d3a52', color: '#f8fafc', fontSize: '0.76rem' }}
                    />
                    <button
                      type="button"
                      onClick={() => {
                        if (!nuevoClip.trim()) return;
                        setHistorialClip((prev) => [nuevoClip.trim(), ...prev].slice(0, 15));
                        enviar({ tipo: 'keyboard_type', texto: nuevoClip.trim(), enter: false });
                        setNuevoClip('');
                      }}
                      style={{ padding: '0.55rem 0.85rem', borderRadius: '9px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.75rem', cursor: 'pointer' }}
                    >
                      Enviar
                    </button>
                  </div>

                  {historialClip.map((item, idx) => (
                    <div key={idx} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.45rem 0.68rem', borderRadius: '8px', background: '#141d2e', fontSize: '0.73rem', gap: '0.5rem' }}>
                      <span style={{ color: '#e2e8f0', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{item}</span>
                      <button
                        type="button"
                        onClick={() => navigator.clipboard?.writeText(item)}
                        style={{ flexShrink: 0, padding: '3px 8px', borderRadius: '6px', background: '#1e293b', border: '1px solid #334155', color: '#cbd5e1', fontSize: '0.67rem', cursor: 'pointer' }}
                      >
                        Copiar
                      </button>
                    </div>
                  ))}
                </>
              )}

              {/* TAB 5: SEGURIDAD PIN */}
              {tab === 'seguridad' && (
                <div style={{ background: '#141d2e', padding: '0.9rem', borderRadius: '11px', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                  <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>CONFIGURAR PIN DE PROTECCI&Oacute;N M&Oacute;VIL</div>
                  <div style={{ display: 'flex', gap: '0.45rem' }}>
                    <input
                      type="password"
                      maxLength={4}
                      value={pinInput}
                      onChange={(e) => setPinInput(e.target.value)}
                      placeholder="Nuevo PIN 4 d\u00edgitos"
                      style={{ width: '150px', padding: '0.48rem', borderRadius: '8px', background: '#0b101b', border: '1px solid #2d3a52', color: '#fff' }}
                    />
                    <button
                      type="button"
                      onClick={() => {
                        if (pinInput.length === 4) {
                          localStorage.setItem('harvis_pin', pinInput);
                          setPinGuardado(pinInput);
                          setPinInput('');
                        }
                      }}
                      style={{ padding: '0.48rem 0.85rem', borderRadius: '8px', background: '#10b981', border: 'none', color: '#06120e', fontWeight: 700, fontSize: '0.73rem', cursor: 'pointer' }}
                    >
                      Guardar PIN
                    </button>
                    {pinGuardado && (
                      <button
                        type="button"
                        onClick={() => { localStorage.removeItem('harvis_pin'); setPinGuardado(''); }}
                        style={{ padding: '0.48rem 0.75rem', borderRadius: '8px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontSize: '0.72rem', cursor: 'pointer' }}
                      >
                        Quitar PIN
                      </button>
                    )}
                  </div>
                </div>
              )}
            </>
          )}
        </div>
      </div>
    </div>,
    document.body
  );
}