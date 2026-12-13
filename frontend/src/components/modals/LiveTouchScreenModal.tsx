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
  const [fpsIntervalMs, setFpsIntervalMs] = useState<number>(220);
  const [pausado, setPausado] = useState(false);
  const [pausadoPorOculto, setPausadoPorOculto] = useState(false);
  const [rotarPaisaje, setRotarPaisaje] = useState(false);
  const [zoomNivel, setZoomNivel] = useState<1 | 1.5 | 2>(1);
  const [textoTeclado, setTextoTeclado] = useState('');
  const [mostrarTeclado, setMostrarTeclado] = useState(false);
  const [mostrarExtraMovil, setMostrarExtraMovil] = useState(false);
  const [escuchandoVoz, setEscuchandoVoz] = useState(false);
  const [estadoRapido, setEstadoRapido] = useState<string | null>(null);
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

  const notificarRapido = useCallback((msg: string) => {
    setEstadoRapido(msg);
    setTimeout(() => {
      setEstadoRapido((prev) => (prev === msg ? null : prev));
    }, 2400);
  }, []);

  useEffect(() => {
    if (!abierto) return;
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = prev;
    };
  }, [abierto]);

  // Ahorro de bateria y datos en el celular al cambiar de app o bloquear pantalla
  useEffect(() => {
    if (!abierto) return;
    const onVisibility = () => {
      if (document.hidden) {
        setPausadoPorOculto(true);
      } else {
        setPausadoPorOculto(false);
      }
    };
    document.addEventListener('visibilitychange', onVisibility);
    return () => document.removeEventListener('visibilitychange', onVisibility);
  }, [abierto]);

  const enviarAccion = useCallback((accion: Record<string, unknown>) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion }));
    }
  }, []);

  const streamActivo = !pausado && !pausadoPorOculto;

  useEffect(() => {
    if (!abierto) return;
    let cerrado = false;
    let timerStream: ReturnType<typeof setInterval> | null = null;
    let reconnectTimer: ReturnType<typeof setTimeout> | null = null;

    const conectar = () => {
      const { remoteWsUrl } = getBackendUrls();
      const ws = new WebSocket(remoteWsUrl);
      wsRef.current = ws;

      ws.onopen = () => {
        setConectado(true);
        esperandoFrameRef.current = false;
        if (streamActivo) {
          ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_pantalla_v2', calidad } }));
        }

        timerStream = setInterval(() => {
          if (ws.readyState === WebSocket.OPEN && streamActivo && !esperandoFrameRef.current) {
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
          } else if (msg.tipo === 'clipboard_pc' && typeof msg.texto === 'string') {
            setTextoTeclado(msg.texto);
            notificarRapido('Portapapeles tra\u00eddo desde el PC');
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
  }, [abierto, calidad, fpsIntervalMs, streamActivo, notificarRapido]);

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
      if (Math.abs(diff) >= 32) {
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
    notificarRapido(conEnter ? 'Enviado + Enter al PC' : 'Texto enviado al PC');
    setTextoTeclado('');
  };

  const dictarPorVozMovil = () => {
    const SpeechRec =
      (window as unknown as { SpeechRecognition?: new () => any; webkitSpeechRecognition?: new () => any })
        .SpeechRecognition ||
      (window as unknown as { webkitSpeechRecognition?: new () => any }).webkitSpeechRecognition;

    if (!SpeechRec) {
      notificarRapido('Dictado no soportado en este navegador');
      return;
    }
    const rec = new SpeechRec();
    rec.lang = 'es-CL';
    rec.interimResults = false;
    setEscuchandoVoz(true);
    rec.onresult = (ev: { results: ArrayLike<ArrayLike<{ transcript: string }>> }) => {
      const dicho = ev.results?.[0]?.[0]?.transcript || '';
      if (dicho) {
        setTextoTeclado(dicho);
        enviarAccion({ tipo: 'keyboard_type', texto: dicho, enter: true });
        notificarRapido(`Dictado: "${dicho}"`);
      }
    };
    rec.onerror = () => notificarRapido('No se pudo capturar voz');
    rec.onend = () => setEscuchandoVoz(false);
    rec.start();
  };

  const silenciarVozNavegador = () => {
    try {
      if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
        window.speechSynthesis.cancel();
      }
      enviarAccion({ tipo: 'audio_control', cmd: 'mute' });
      notificarRapido('Voz detenida / Mute enviado');
    } catch {}
  };

  const macroModoPelicula = () => {
    enviarAccion({ tipo: 'abrir_url_pc', url: 'https://www.primevideo.com', categoria: 'web' });
    setTimeout(() => enviarAccion({ tipo: 'audio_control', cmd: 'vol_up' }), 500);
    setTimeout(() => enviarAccion({ tipo: 'keyboard_hotkey', teclas: ['f'] }), 1100);
    notificarRapido('Macro Pel\u00edcula activada');
  };

  const macroModoTrabajo = () => {
    enviarAccion({ tipo: 'show_desktop' });
    setTimeout(() => enviarAccion({ tipo: 'abrir_url_pc', url: 'https://web.whatsapp.com', categoria: 'web' }), 400);
    notificarRapido('Macro Trabajo activada');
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
                gap: '0.45rem',
                boxSizing: 'border-box',
                overflow: 'hidden',
              }
        }
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.35rem', flexWrap: 'wrap', flexShrink: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem', flexWrap: 'wrap' }}>
            <span style={{ fontSize: '0.78rem', fontWeight: 900, color: '#38bdf8', letterSpacing: '0.05em' }}>
              PANTALLA PC EN VIVO (M\u00d3VIL)
            </span>
            <span
              style={{
                fontSize: '0.6rem',
                padding: '2px 7px',
                borderRadius: '999px',
                background: conectado ? 'rgba(16,185,129,0.16)' : 'rgba(245,158,11,0.16)',
                color: conectado ? '#10b981' : '#f59e0b',
                fontWeight: 700,
              }}
            >
              {conectado ? (pausadoPorOculto ? 'AHORRO' : pausado ? 'PAUSADO' : 'EN VIVO') : 'RECONECTANDO...'}
            </span>
            {estadoRapido && (
              <span style={{ fontSize: '0.62rem', color: '#38bdf8', fontWeight: 700 }}>
                &middot; {estadoRapido}
              </span>
            )}
            {!estadoRapido && urlReciente && (
              <span style={{ fontSize: '0.62rem', color: '#94a3b8' }}>
                &middot; {urlReciente}
              </span>
            )}
          </div>

          <div style={{ display: 'flex', gap: '0.28rem', flexWrap: 'wrap' }}>
            <button
              type="button"
              onClick={() => setMostrarTeclado(!mostrarTeclado)}
              style={{
                padding: '0.32rem 0.56rem',
                borderRadius: '8px',
                background: mostrarTeclado ? '#38bdf8' : '#161f2e',
                border: '1px solid #38bdf8',
                color: mostrarTeclado ? '#061019' : '#38bdf8',
                fontSize: '0.66rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              Teclado/Voz
            </button>
            <button
              type="button"
              onClick={() => setMostrarExtraMovil(!mostrarExtraMovil)}
              style={{
                padding: '0.32rem 0.56rem',
                borderRadius: '8px',
                background: mostrarExtraMovil ? '#a855f7' : '#161f2e',
                border: '1px solid #a855f7',
                color: mostrarExtraMovil ? '#fff' : '#d8b4fe',
                fontSize: '0.66rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              Macros/PC
            </button>
            <button
              type="button"
              onClick={() => setZoomNivel((z) => (z === 1 ? 1.5 : z === 1.5 ? 2 : 1))}
              style={{
                padding: '0.32rem 0.54rem',
                borderRadius: '8px',
                background: zoomNivel > 1 ? '#38bdf8' : '#161f2e',
                border: '1px solid #334155',
                color: zoomNivel > 1 ? '#061019' : '#e2e8f0',
                fontSize: '0.66rem',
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
                padding: '0.32rem 0.54rem',
                borderRadius: '8px',
                background: rotarPaisaje ? '#10b981' : '#161f2e',
                border: '1px solid #10b981',
                color: rotarPaisaje ? '#05120d' : '#10b981',
                fontSize: '0.66rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              {rotarPaisaje ? 'Vertical' : 'Horizontal'}
            </button>
            <button
              type="button"
              onClick={() => setPausado(!pausado)}
              style={{
                padding: '0.32rem 0.52rem',
                borderRadius: '8px',
                background: pausado ? '#f59e0b' : '#161f2e',
                border: '1px solid #334155',
                color: pausado ? '#090d16' : '#cbd5e1',
                fontSize: '0.65rem',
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
                padding: '0.32rem 0.65rem',
                borderRadius: '8px',
                background: 'rgba(239,68,68,0.2)',
                border: '1px solid rgba(239,68,68,0.5)',
                color: '#f87171',
                fontSize: '0.67rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              Cerrar
            </button>
          </div>
        </div>

        {mostrarTeclado && (
          <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap', background: '#0e1524', padding: '0.42rem', borderRadius: '10px', border: '1px solid #24324d', flexShrink: 0 }}>
            <input
              type="text"
              value={textoTeclado}
              onChange={(e) => setTextoTeclado(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') enviarTextoAlPc(true);
              }}
              placeholder="Escribe o dicta para enviar al PC..."
              style={{
                flex: 1,
                minWidth: '150px',
                padding: '0.42rem 0.62rem',
                borderRadius: '8px',
                background: '#070b12',
                border: '1px solid #334155',
                color: '#f8fafc',
                fontSize: '0.73rem',
                outline: 'none',
              }}
            />
            <button
              type="button"
              onClick={dictarPorVozMovil}
              style={{
                padding: '0.4rem 0.62rem',
                borderRadius: '8px',
                background: escuchandoVoz ? '#ef4444' : '#1e293b',
                border: '1px solid #38bdf8',
                color: '#f8fafc',
                fontWeight: 800,
                fontSize: '0.68rem',
                cursor: 'pointer',
              }}
            >
              {escuchandoVoz ? 'Escuchando...' : 'Dictar'}
            </button>
            <button
              type="button"
              onClick={() => enviarTextoAlPc(true)}
              style={{ padding: '0.4rem 0.68rem', borderRadius: '8px', background: '#38bdf8', border: 'none', color: '#061019', fontWeight: 800, fontSize: '0.68rem', cursor: 'pointer' }}
            >
              Enviar + Enter
            </button>
            <button
              type="button"
              onClick={() => {
                if (textoTeclado.trim()) {
                  enviarAccion({ tipo: 'clipboard_set', texto: textoTeclado.trim() });
                  notificarRapido('Copiado al PC');
                } else {
                  enviarAccion({ tipo: 'clipboard_get' });
                }
              }}
              style={{ padding: '0.4rem 0.58rem', borderRadius: '8px', background: '#1e293b', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.66rem', cursor: 'pointer' }}
            >
              {textoTeclado.trim() ? 'A Portapapeles PC' : 'Traer Portapapeles'}
            </button>
            <button
              type="button"
              onClick={silenciarVozNavegador}
              style={{ padding: '0.4rem 0.56rem', borderRadius: '8px', background: 'rgba(245,158,11,0.16)', border: '1px solid #f59e0b', color: '#fbbf24', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Callar Voz
            </button>
          </div>
        )}

        {mostrarExtraMovil && (
          <div style={{ display: 'flex', gap: '0.32rem', flexWrap: 'wrap', background: '#111626', padding: '0.4rem', borderRadius: '10px', border: '1px solid #2e244d', flexShrink: 0 }}>
            <button
              type="button"
              onClick={macroModoPelicula}
              style={{ padding: '0.36rem 0.6rem', borderRadius: '8px', background: '#1d2842', border: '1px solid #38bdf8', color: '#7dd3fc', fontSize: '0.66rem', fontWeight: 800, cursor: 'pointer' }}
            >
              Macro Pel\u00edcula
            </button>
            <button
              type="button"
              onClick={macroModoTrabajo}
              style={{ padding: '0.36rem 0.6rem', borderRadius: '8px', background: '#1d2842', border: '1px solid #10b981', color: '#6ee7b7', fontSize: '0.66rem', fontWeight: 800, cursor: 'pointer' }}
            >
              Macro Trabajo
            </button>
            <button
              type="button"
              onClick={() => { enviarAccion({ tipo: 'alt_tab' }); notificarRapido('Alt+Tab enviado'); }}
              style={{ padding: '0.36rem 0.56rem', borderRadius: '8px', background: '#1e293b', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.66rem', cursor: 'pointer' }}
            >
              Alt+Tab
            </button>
            <button
              type="button"
              onClick={() => { enviarAccion({ tipo: 'show_desktop' }); notificarRapido('Escritorio mostrado'); }}
              style={{ padding: '0.36rem 0.56rem', borderRadius: '8px', background: '#1e293b', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.66rem', cursor: 'pointer' }}
            >
              Escritorio
            </button>
            <button
              type="button"
              onClick={() => { enviarAccion({ tipo: 'lock_pc' }); notificarRapido('PC bloqueado'); }}
              style={{ padding: '0.36rem 0.56rem', borderRadius: '8px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.45)', color: '#fca5a5', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Bloquear PC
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
                  maxHeight: zoomNivel > 1 ? 'none' : rotarPaisaje ? 'calc(100vw - 92px)' : 'calc(95dvh - 175px)',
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

        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.35rem', flexWrap: 'wrap', flexShrink: 0 }}>
          <div style={{ display: 'flex', gap: '0.28rem', flexWrap: 'wrap' }}>
            {[
              { id: 'move_tap', label: 'Arrastrar + Toque', color: '#38bdf8' },
              { id: 'double', label: 'Doble Clic', color: '#10b981' },
              { id: 'right', label: 'Clic Derecho', color: '#f59e0b' },
              { id: 'scroll', label: 'Bajar P\u00e1gina', color: '#a855f7' },
            ].map((m) => (
              <button
                key={m.id}
                type="button"
                onClick={() => setModoToque(m.id as ModoToque)}
                style={{
                  padding: '0.36rem 0.62rem',
                  borderRadius: '8px',
                  background: modoToque === m.id ? m.color : '#131c2b',
                  color: modoToque === m.id ? '#060a12' : '#cbd5e1',
                  border: `1px solid ${modoToque === m.id ? m.color : '#24324d'}`,
                  fontSize: '0.66rem',
                  fontWeight: 800,
                  cursor: 'pointer',
                }}
              >
                {m.label}
              </button>
            ))}
          </div>

          <div style={{ display: 'flex', gap: '0.26rem', flexWrap: 'wrap', alignItems: 'center' }}>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'audio_control', cmd: 'prev' })}
              style={{ padding: '0.34rem 0.52rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Prev
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'audio_control', cmd: 'play_pause' })}
              style={{ padding: '0.34rem 0.58rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #38bdf8', color: '#7dd3fc', fontSize: '0.66rem', fontWeight: 800, cursor: 'pointer' }}
            >
              Play/Pausa
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'audio_control', cmd: 'next' })}
              style={{ padding: '0.34rem 0.52rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Next
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'keyboard_hotkey', teclas: ['f'] })}
              style={{ padding: '0.34rem 0.54rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #334155', color: '#f8fafc', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Full (F)
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'audio_control', cmd: 'vol_down' })}
              style={{ padding: '0.34rem 0.5rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #334155', color: '#cbd5e1', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Vol -
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'audio_control', cmd: 'vol_up' })}
              style={{ padding: '0.34rem 0.5rem', borderRadius: '7px', background: '#161f2e', border: '1px solid #334155', color: '#cbd5e1', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Vol +
            </button>
            <button
              type="button"
              onClick={() => enviarAccion({ tipo: 'keyboard_hotkey', teclas: ['ctrl', 'w'] })}
              style={{ padding: '0.34rem 0.54rem', borderRadius: '7px', background: 'rgba(239,68,68,0.14)', border: '1px solid rgba(239,68,68,0.38)', color: '#f87171', fontSize: '0.65rem', fontWeight: 700, cursor: 'pointer' }}
            >
              Cerrar Pesta\u00f1a
            </button>

            <select
              value={calidad}
              onChange={(e) => {
                const q = e.target.value as CalidadStream;
                setCalidad(q);
                setFpsIntervalMs(q === 'fluido' ? 220 : q === 'hd' ? 380 : 600);
              }}
              style={{
                padding: '0.32rem 0.46rem',
                borderRadius: '7px',
                background: '#0e1524',
                border: '1px solid #38bdf8',
                color: '#38bdf8',
                fontSize: '0.65rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              <option value="fluido">R\u00e1pido (Ahorro)</option>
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