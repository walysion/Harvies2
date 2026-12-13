import { useState, useEffect, useRef, useCallback } from 'react';
import { createPortal } from 'react-dom';
import { getBackendUrls } from '../../services/config';

interface LiveTouchScreenModalProps {
  abierto: boolean;
  onClose: () => void;
  urlReciente?: string;
}

type ModoToque = 'move_tap' | 'double' | 'right' | 'scroll';
type CalidadStream = 'fluido' | 'hd' | 'ultra';

interface RippleMarca {
  id: number;
  xPct: number;
  yPct: number;
  tipo: ModoToque;
}

export function LiveTouchScreenModal({
  abierto,
  onClose,
  urlReciente,
}: LiveTouchScreenModalProps) {
  const [frameB64, setFrameB64] = useState<string | null>(null);
  const [conectado, setConectado] = useState(false);
  const [modoToque, setModoToque] = useState<ModoToque>('move_tap');
  const [calidad, setCalidad] = useState<CalidadStream>('fluido');
  const [fpsIntervalMs, setFpsIntervalMs] = useState<number>(200);
  const [pausado, setPausado] = useState(false);
  const [rotarPaisaje, setRotarPaisaje] = useState(false);
  const [zoomNivel, setZoomNivel] = useState<1 | 1.5 | 2>(1);
  const [textoTeclado, setTextoTeclado] = useState('');
  const [mostrarTeclado, setMostrarTeclado] = useState(false);
  const [ripples, setRipples] = useState<RippleMarca[]>([]);

  const wsRef = useRef<WebSocket | null>(null);
  const imgRef = useRef<HTMLImageElement | null>(null);
  const esperandoFrameRef = useRef(false);

  const pointerDownPosRef = useRef<{ x: number; y: number; time: number } | null>(null);
  const movedDuringTouchRef = useRef(false);
  const lastMoveSentRef = useRef(0);
  const lastScrollAxisRef = useRef<number | null>(null);
  const dragCoordsRef = useRef<{ nx: number; ny: number }>({ nx: 0.5, ny: 0.5 });
  const longPressTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    if (!abierto) return;
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = prev;
    };
  }, [abierto]);

  const enviarAccion = useCallback((accion: Record<string, unknown>) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion }));
    }
  }, []);

  useEffect(() => {
    if (!abierto) return;
    let cerrado = false;
    let timerStream: ReturnType<typeof setInterval> | null = null;
    let reconnectTimer: ReturnType<typeof setTimeout> | null = null;

    const conectar = () => {
      const { wsUrl } = getBackendUrls();
      const ws = new WebSocket(wsUrl.replace(/\/ws$/, '/ws/remoto'));
      wsRef.current = ws;

      ws.onopen = () => {
        setConectado(true);
        esperandoFrameRef.current = false;
        ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_pantalla_v2', calidad } }));

        timerStream = setInterval(() => {
          if (ws.readyState === WebSocket.OPEN && !pausado && !esperandoFrameRef.current) {
            esperandoFrameRef.current = true;
            ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_pantalla_v2', calidad } }));
            setTimeout(() => {
              esperandoFrameRef.current = false;
            }, 900);
          }
        }, fpsIntervalMs);
      };

      ws.onmessage = (ev) => {
        try {
          const msg = JSON.parse(ev.data);
          if (msg.tipo === 'pantalla_frame' && msg.imagen) {
            esperandoFrameRef.current = false;
            setFrameB64(`data:image/jpeg;base64,${msg.imagen}`);
          }
        } catch {}
      };

      ws.onclose = () => {
        setConectado(false);
        if (timerStream) clearInterval(timerStream);
        if (!cerrado) {
          reconnectTimer = setTimeout(conectar, 1500);
        }
      };
    };

    conectar();

    return () => {
      cerrado = true;
      if (timerStream) clearInterval(timerStream);
      if (reconnectTimer) clearTimeout(reconnectTimer);
      if (longPressTimerRef.current) clearTimeout(longPressTimerRef.current);
      wsRef.current?.close();
      wsRef.current = null;
    };
  }, [abierto, calidad, fpsIntervalMs, pausado]);

  if (!abierto) return null;

  const calcularCoordenadasNormalizadas = (clientX: number, clientY: number) => {
    const img = imgRef.current;
    if (!img) return null;
    const rect = img.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) return null;

    let nx = 0.5;
    let ny = 0.5;

    if (!rotarPaisaje) {
      nx = (clientX - rect.left) / rect.width;
      ny = (clientY - rect.top) / rect.height;
    } else {
      nx = (clientY - rect.top) / rect.height;
      ny = 1 - (clientX - rect.left) / rect.width;
    }

    return {
      nx: Math.max(0, Math.min(1, Number(nx.toFixed(4)))),
      ny: Math.max(0, Math.min(1, Number(ny.toFixed(4)))),
    };
  };

  const agregarRipple = (nx: number, ny: number, tipo: ModoToque) => {
    const id = Date.now() + Math.random();
    setRipples((prev) => [...prev.slice(-4), { id, xPct: nx * 100, yPct: ny * 100, tipo }]);
    setTimeout(() => {
      setRipples((prev) => prev.filter((r) => r.id !== id));
    }, 650);
  };

  const limpiarLongPress = () => {
    if (longPressTimerRef.current) {
      clearTimeout(longPressTimerRef.current);
      longPressTimerRef.current = null;
    }
  };

  const handlePointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    const coords = calcularCoordenadasNormalizadas(e.clientX, e.clientY);
    if (!coords) return;

    pointerDownPosRef.current = { x: e.clientX, y: e.clientY, time: Date.now() };
    movedDuringTouchRef.current = false;
    dragCoordsRef.current = coords;

    if (modoToque === 'scroll') {
      lastScrollAxisRef.current = rotarPaisaje ? e.clientX : e.clientY;
      return;
    }

    // Mover cursor al punto inicial del toque para previsualizar en vivo
    enviarAccion({
      tipo: 'touch_screen_move',
      nx: coords.nx,
      ny: coords.ny,
      calidad,
      frame: false,
    });
    lastMoveSentRef.current = Date.now();

    if (modoToque === 'move_tap') {
      longPressTimerRef.current = setTimeout(() => {
        if (!movedDuringTouchRef.current && pointerDownPosRef.current) {
          movedDuringTouchRef.current = true;
          if (navigator.vibrate) navigator.vibrate(25);
          agregarRipple(coords.nx, coords.ny, 'right');
          enviarAccion({
            tipo: 'touch_screen_tap',
            nx: coords.nx,
            ny: coords.ny,
            clic: 'right',
            calidad,
          });
        }
      }, 550);
    }
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!pointerDownPosRef.current) return;
    const dx = e.clientX - pointerDownPosRef.current.x;
    const dy = e.clientY - pointerDownPosRef.current.y;
    if (Math.hypot(dx, dy) > 10) {
      movedDuringTouchRef.current = true;
      limpiarLongPress();
    }

    const coords = calcularCoordenadasNormalizadas(e.clientX, e.clientY);
    if (!coords) return;
    dragCoordsRef.current = coords;

    if (modoToque === 'scroll') {
      const actualAxis = rotarPaisaje ? e.clientX : e.clientY;
      if (lastScrollAxisRef.current === null) {
        lastScrollAxisRef.current = actualAxis;
        return;
      }
      const diff = actualAxis - lastScrollAxisRef.current;
      if (Math.abs(diff) >= 34) {
        const wheelDelta = diff < 0 ? -280 : 280;
        lastScrollAxisRef.current = actualAxis;
        enviarAccion({
          tipo: 'touch_screen_scroll',
          nx: coords.nx,
          ny: coords.ny,
          dy: wheelDelta,
          calidad,
        });
      }
      return;
    }

    // Arrastre tactil continuo del cursor en tiempo real
    const ahora = Date.now();
    if (ahora - lastMoveSentRef.current >= 55) {
      lastMoveSentRef.current = ahora;
      enviarAccion({
        tipo: 'touch_screen_move',
        nx: coords.nx,
        ny: coords.ny,
        calidad,
        frame: true,
      });
    }
  };

  const handlePointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
    limpiarLongPress();
    const start = pointerDownPosRef.current;
    pointerDownPosRef.current = null;
    lastScrollAxisRef.current = null;

    if (!start || modoToque === 'scroll') return;

    const coords = calcularCoordenadasNormalizadas(e.clientX, e.clientY) || dragCoordsRef.current;
    const duracion = Date.now() - start.time;

    // Si fue un toque corto sin arrastrar lejos, ejecuta el clic correspondiente
    if (!movedDuringTouchRef.current && duracion < 650) {
      if (navigator.vibrate) navigator.vibrate(18);
      const tipoClic = modoToque === 'double' ? 'double' : modoToque === 'right' ? 'right' : 'left';
      agregarRipple(coords.nx, coords.ny, modoToque);
      enviarAccion({
        tipo: 'touch_screen_tap',
        nx: coords.nx,
        ny: coords.ny,
        clic: tipoClic,
        calidad,
      });
    } else if (movedDuringTouchRef.current) {
      // Al terminar de arrastrar el cursor, pedir un fotograma limpio con su posicion final
      enviarAccion({
        tipo: 'touch_screen_move',
        nx: coords.nx,
        ny: coords.ny,
        calidad,
        frame: true,
      });
    }
  };

  const enviarTextoAlPc = (conEnter: boolean) => {
    if (!textoTeclado.trim()) return;
    enviarAccion({ tipo: 'keyboard_type', texto: textoTeclado, enter: conEnter });
    setTextoTeclado('');
  };

  return createPortal(
    <div
      onClick={onClose}
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(2, 4, 8, 0.96)',
        backdropFilter: 'blur(14px)',
        zIndex: 9999999,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: rotarPaisaje ? '0px' : 'clamp(4px, 1.2vw, 14px)',
      }}
    >
      <style>{`
        @keyframes harvisTouchRipple {
          0% { transform: translate(-50%, -50%) scale(0.35); opacity: 1; }
          100% { transform: translate(-50%, -50%) scale(2.1); opacity: 0; }
        }
      `}</style>

      <div
        onClick={(e) => e.stopPropagation()}
        style={
          rotarPaisaje
            ? {
                width: '100vh',
                height: '100vw',
                transform: 'rotate(90deg)',
                transformOrigin: 'center center',
                background: '#060911',
                display: 'flex',
                flexDirection: 'column',
                padding: '0.5rem',
                gap: '0.4rem',
                boxSizing: 'border-box',
                overflow: 'hidden',
              }
            : {
                width: '100%',
                maxWidth: '1180px',
                height: 'min(95dvh, 880px)',
                background: 'linear-gradient(180deg, #0b101b 0%, #05070c 100%)',
                border: '1px solid #38bdf8',
                borderRadius: '16px',
                boxShadow: '0 25px 90px rgba(0,0,0,0.95)',
                display: 'flex',
                flexDirection: 'column',
                padding: 'clamp(0.55rem, 1.5vw, 0.95rem)',
                gap: '0.5rem',
                boxSizing: 'border-box',
                overflow: 'hidden',
              }
        }
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.4rem', flexWrap: 'wrap', flexShrink: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.45rem', flexWrap: 'wrap' }}>
            <span style={{ fontSize: '0.8rem', fontWeight: 900, color: '#38bdf8', letterSpacing: '0.06em' }}>
              PANTALLA PC EN VIVO (TOUCH)
            </span>
            <span
              style={{
                fontSize: '0.62rem',
                padding: '2px 7px',
                borderRadius: '999px',
                background: conectado ? 'rgba(16,185,129,0.16)' : 'rgba(245,158,11,0.16)',
                color: conectado ? '#10b981' : '#f59e0b',
                fontWeight: 700,
              }}
            >
              {conectado ? (pausado ? 'PAUSADO' : 'EN VIVO') : 'CONECTANDO...'}
            </span>
            {urlReciente && (
              <span style={{ fontSize: '0.64rem', color: '#94a3b8' }}>
                &middot; {urlReciente}
              </span>
            )}
          </div>

          <div style={{ display: 'flex', gap: '0.3rem', flexWrap: 'wrap' }}>
            <button
              type="button"
              onClick={() => setMostrarTeclado(!mostrarTeclado)}
              style={{
                padding: '0.34rem 0.62rem',
                borderRadius: '8px',
                background: mostrarTeclado ? 'var(--accent)' : '#161f2e',
                border: '1px solid var(--accent)',
                color: mostrarTeclado ? '#090d16' : 'var(--accent)',
                fontSize: '0.68rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              Teclado
            </button>
            <button
              type="button"
              onClick={() => setZoomNivel((z) => (z === 1 ? 1.5 : z === 1.5 ? 2 : 1))}
              style={{
                padding: '0.34rem 0.62rem',
                borderRadius: '8px',
                background: zoomNivel > 1 ? '#38bdf8' : '#161f2e',
                border: '1px solid #334155',
                color: zoomNivel > 1 ? '#061019' : '#e2e8f0',
                fontSize: '0.68rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              Zoom {zoomNivel}x
            </button>
            <button
              type="button"
              onClick={() => setRotarPaisaje(!rotarPaisaje)}
              style={{
                padding: '0.34rem 0.62rem',
                borderRadius: '8px',
                background: rotarPaisaje ? '#10b981' : '#161f2e',
                border: '1px solid #10b981',
                color: rotarPaisaje ? '#05120d' : '#10b981',
                fontSize: '0.68rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              {rotarPaisaje ? 'Vertical' : 'Horizontal Full'}
            </button>
            <button
              type="button"
              onClick={() => setPausado(!pausado)}
              style={{
                padding: '0.34rem 0.58rem',
                borderRadius: '8px',
                background: pausado ? '#f59e0b' : '#161f2e',
                border: '1px solid #334155',
                color: pausado ? '#090d16' : '#cbd5e1',
                fontSize: '0.67rem',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              {pausado ? 'Reanudar' : 'Pausar'}
            </button>
            <button
              type="button"
              onClick={onClose}
              style={{
                padding: '0.34rem 0.7rem',
                borderRadius: '8px',
                background: 'rgba(239,68,68,0.2)',
                border: '1px solid rgba(239,68,68,0.5)',
                color: '#f87171',
                fontSize: '0.69rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              Cerrar
            </button>
          </div>
        </div>

        {mostrarTeclado && (
          <div style={{ display: 'flex', gap: '0.38rem', flexWrap: 'wrap', background: '#0e1524', padding: '0.45rem', borderRadius: '10px', border: '1px solid #24324d', flexShrink: 0 }}>
            <input
              type="text"
              value={textoTeclado}
              onChange={(e) => setTextoTeclado(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') enviarTextoAlPc(true);
              }}
              placeholder="Escribe pel\u00edcula, serie o b\u00fasqueda para enviar al PC..."
              style={{
                flex: 1,
                minWidth: '170px',
                padding: '0.44rem 0.68rem',
                borderRadius: '8px',
                background: '#070b12',
                border: '1px solid #334155',
                color: '#f8fafc',
                fontSize: '0.75rem',
                outline: 'none',
              }}
            />
            <button
              type="button"
              onClick={() => enviarTextoAlPc(true)}
              style={{ padding: '0.42rem 0.75rem', borderRadius: '8px', background: 'var(--accent)', border: 'none', color: '#090d16', fontWeight: 800, fontSize: '0.72rem', cursor: 'pointer' }}
            >
              Escribir + Enter
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'keyboard_hotkey', teclas: ['backspace'] })}
              style={{ padding: '0.42rem 0.62rem', borderRadius: '8px', background: '#1e293b', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.7rem', cursor: 'pointer' }}
            >
              Borrar
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'keyboard_hotkey', teclas: ['esc'] })}
              style={{ padding: '0.42rem 0.62rem', borderRadius: '8px', background: '#1e293b', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.7rem', cursor: 'pointer' }}
            >
              ESC
            </button>
          </div>
        )}

        <div
          style={{
            flex: 1,
            background: '#030509',
            borderRadius: '12px',
            border: '1px solid #1e293b',
            overflow: zoomNivel > 1 ? 'auto' : 'hidden',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            position: 'relative',
            touchAction: zoomNivel > 1 ? 'pan-x pan-y' : 'none',
            userSelect: 'none',
          }}
        >
          {frameB64 ? (
            <div
              onPointerDown={handlePointerDown}
              onPointerMove={handlePointerMove}
              onPointerUp={handlePointerUp}
              onPointerCancel={handlePointerUp}
              style={{
                position: 'relative',
                display: 'inline-block',
                width: zoomNivel > 1 ? `${zoomNivel * 100}%` : 'auto',
                maxWidth: zoomNivel > 1 ? 'none' : '100%',
                maxHeight: zoomNivel > 1 ? 'none' : '100%',
                cursor: modoToque === 'scroll' ? 'ns-resize' : 'crosshair',
              }}
            >
              <img
                ref={imgRef}
                src={frameB64}
                alt="Monitor PC en Vivo"
                draggable={false}
                style={{
                  display: 'block',
                  width: zoomNivel > 1 ? '100%' : 'auto',
                  maxWidth: zoomNivel > 1 ? 'none' : '100%',
                  maxHeight: zoomNivel > 1 ? 'none' : rotarPaisaje ? 'calc(100vw - 92px)' : 'calc(95dvh - 165px)',
                  objectFit: 'contain',
                  borderRadius: '6px',
                  pointerEvents: 'none',
                }}
              />

              {ripples.map((r) => (
                <div
                  key={r.id}
                  style={{
                    position: 'absolute',
                    left: `${r.xPct}%`,
                    top: `${r.yPct}%`,
                    width: '30px',
                    height: '30px',
                    borderRadius: '50%',
                    border: `2.5px solid ${
                      r.tipo === 'right' ? '#f59e0b' : r.tipo === 'double' ? '#10b981' : '#38bdf8'
                    }`,
                    background: 'rgba(56, 189, 248, 0.22)',
                    pointerEvents: 'none',
                    animation: 'harvisTouchRipple 0.62s ease-out forwards',
                  }}
                />
              ))}
            </div>
          ) : (
            <div style={{ color: '#94a3b8', fontSize: '0.8rem', textAlign: 'center', padding: '1.5rem' }}>
              Recibiendo se\u00f1al de video en vivo desde tu PC...
            </div>
          )}
        </div>

        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.4rem', flexWrap: 'wrap', flexShrink: 0 }}>
          <div style={{ display: 'flex', gap: '0.32rem', flexWrap: 'wrap' }}>
            {[
              { id: 'move_tap', label: 'Arrastrar Cursor + Toque', color: '#38bdf8' },
              { id: 'double', label: 'Doble Clic', color: '#10b981' },
              { id: 'right', label: 'Clic Derecho', color: '#f59e0b' },
              { id: 'scroll', label: 'Arrastrar = Bajar P\u00e1gina', color: '#a855f7' },
            ].map((m) => (
              <button
                key={m.id}
                type="button"
                onClick={() => setModoToque(m.id as ModoToque)}
                style={{
                  padding: '0.38rem 0.68rem',
                  borderRadius: '8px',
                  background: modoToque === m.id ? m.color : '#131c2b',
                  color: modoToque === m.id ? '#060a12' : '#cbd5e1',
                  border: `1px solid ${modoToque === m.id ? m.color : '#24324d'}`,
                  fontSize: '0.68rem',
                  fontWeight: 800,
                  cursor: 'pointer',
                }}
              >
                {m.label}
              </button>
            ))}
          </div>

          <div style={{ display: 'flex', gap: '0.3rem', flexWrap: 'wrap', alignItems: 'center' }}>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'audio_control', cmd: 'play_pause' })}
              style={{ padding: '0.35rem 0.6rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #334155', color: '#f8fafc', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Play/Pausa
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'keyboard_hotkey', teclas: ['f'] })}
              style={{ padding: '0.35rem 0.6rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #334155', color: '#f8fafc', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Full (F)
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'audio_control', cmd: 'vol_down' })}
              style={{ padding: '0.35rem 0.55rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #334155', color: '#cbd5e1', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Vol -
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'audio_control', cmd: 'vol_up' })}
              style={{ padding: '0.35rem 0.55rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #334155', color: '#cbd5e1', fontSize: '0.67rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Vol +
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'keyboard_hotkey', teclas: ['ctrl', 'w'] })}
              style={{ padding: '0.35rem 0.58rem', borderRadius: '7px', background: 'rgba(239,68,68,0.14)', border: '1px solid rgba(239,68,68,0.38)', color: '#f87171', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Cerrar Pesta\u00f1a
            </button>

            <select
              value={calidad}
              onChange={(e) => {
                const q = e.target.value as CalidadStream;
                setCalidad(q);
                setFpsIntervalMs(q === 'fluido' ? 200 : q === 'hd' ? 350 : 550);
              }}
              style={{
                padding: '0.34rem 0.5rem',
                borderRadius: '7px',
                background: '#0e1524',
                border: '1px solid #38bdf8',
                color: '#38bdf8',
                fontSize: '0.66rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              <option value="fluido">R\u00e1pido (Fluido)</option>
              <option value="hd">HD N\u00edtido</option>
              <option value="ultra">Ultra 1080p</option>
            </select>
          </div>
        </div>
      </div>
    </div>,
    document.body
  );
}