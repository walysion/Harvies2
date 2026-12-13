Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. ACTUALIZAR pc_remote_bridge.py CON CLIC TACTIL ABSOLUTO (DPI-AWARE) + STREAM FLUIDO
# ==============================================================================
$bridgePath = Join-Path (Get-Location) "pc_remote_bridge.py"
$bridgeTxt = [System.IO.File]::ReadAllText($bridgePath, [System.Text.Encoding]::UTF8)

# Activar DPI Awareness para que las coordenadas (x, y) coincidan 100% con el monitor real
if ($bridgeTxt -notmatch "SetProcessDPIAware") {
    $bridgeTxt = $bridgeTxt -replace "(user32 = ctypes\.windll\.user32)", "`$1`ntry:`n    user32.SetProcessDPIAware()`nexcept Exception:`n    pass"
}

$funcionesTouchAbsoluto = @'
def mover_y_clic_absoluto(nx: float, ny: float, accion_clic: str = "left"):
    """Mueve el cursor a la posicion normalizada (0.0 a 1.0) de la pantalla capturada y ejecuta clic."""
    try:
        # Obtener dimensiones reales del escritorio primario / virtual
         virtual_x = user32.GetSystemMetrics(76)
         virtual_y = user32.GetSystemMetrics(77)
         virtual_w = user32.GetSystemMetrics(78)
         virtual_h = user32.GetSystemMetrics(79)
         if virtual_w <= 0 or virtual_h <= 0:
             virtual_x, virtual_y = 0, 0
             virtual_w = user32.GetSystemMetrics(0)
             virtual_h = user32.GetSystemMetrics(1)

         # ImageGrab.grab() por defecto captura el monitor principal (0, 0, SM_CXSCREEN, SM_CYSCREEN)
         screen_w = user32.GetSystemMetrics(0)
         screen_h = user32.GetSystemMetrics(1)

         px = int(max(0, min(screen_w - 1, round(nx * screen_w))))
         py = int(max(0, min(screen_h - 1, round(ny * screen_h))))
         user32.SetCursorPos(px, py)
         time.sleep(0.015)

         if accion_clic == "left":
             clic_mouse("left", False)
         elif accion_clic == "double":
             clic_mouse("left", True)
         elif accion_clic == "right":
             clic_mouse("right", False)
         elif accion_clic == "move_only":
             pass
    except Exception:
        pass

def capturar_pantalla_optimizada(calidad_modo: str = "fluido", dibujar_cursor: bool = True) -> dict:
    img = ImageGrab.grab()
    orig_w, orig_h = img.size

    # Dibujar la posicion actual del cursor en la imagen para referencia visual en el celular
    if dibujar_cursor:
        try:
            from PIL import ImageDraw
            pt = ctypes.wintypes.POINT()
            user32.GetCursorPos(ctypes.byref(pt))
            if 0 <= pt.x < orig_w and 0 <= pt.y < orig_h:
                draw = ImageDraw.Draw(img)
                r = max(6, int(orig_w * 0.005))
                draw.ellipse((pt.x - r, pt.y - r, pt.x + r, pt.y + r), outline="#38bdf8", width=3)
                draw.ellipse((pt.x - 2, pt.y - 2, pt.x + 2, pt.y + 2), fill="#eab308")
        except Exception:
            pass

    if calidad_modo == "hd":
        escala, jpg_q = 0.82, 76
    elif calidad_modo == "ultra":
        escala, jpg_q = 1.0, 85
    else:
        escala, jpg_q = 0.55, 52

    if escala < 1.0:
        img = img.resize((int(orig_w * escala), int(orig_h * escala)))

    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=jpg_q, optimize=True)
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    return {"imagen": b64, "w": orig_w, "h": orig_h, "modo": calidad_modo}
'@

if ($bridgeTxt -notmatch "import ctypes\.wintypes") {
    $bridgeTxt = $bridgeTxt -replace "import ctypes", "import ctypes`nimport ctypes.wintypes"
}

if ($bridgeTxt -notmatch "def mover_y_clic_absoluto") {
    $bridgeTxt = $bridgeTxt -replace "(def capturar_pantalla_b64)", ($funcionesTouchAbsoluto + "`n`n`$1")
}

$accionesTouchHost = @'
    elif tipo == "touch_screen_tap":
        nx = float(accion.get("nx", 0.5))
        ny = float(accion.get("ny", 0.5))
        modo_clic = str(accion.get("clic", "left"))
        await asyncio.to_thread(mover_y_clic_absoluto, nx, ny, modo_clic)
        # Enviar frame fresco inmediatamente tras el toque para ver la reaccion al instante
        await asyncio.sleep(0.08)
        paquete = await asyncio.to_thread(capturar_pantalla_optimizada, accion.get("calidad", "fluido"), True)
        await ws.send(json.dumps({"tipo": "pantalla_frame", **paquete}))

    elif tipo == "touch_screen_scroll":
        nx = float(accion.get("nx", 0.5))
        ny = float(accion.get("ny", 0.5))
        delta_y = int(accion.get("dy", -240))
        await asyncio.to_thread(mover_y_clic_absoluto, nx, ny, "move_only")
        await asyncio.to_thread(scroll_mouse, delta_y)
        await asyncio.sleep(0.06)
        paquete = await asyncio.to_thread(capturar_pantalla_optimizada, accion.get("calidad", "fluido"), True)
        await ws.send(json.dumps({"tipo": "pantalla_frame", **paquete}))

    elif tipo == "solicitar_pantalla_v2":
        calidad = str(accion.get("calidad", "fluido"))
        paquete = await asyncio.to_thread(capturar_pantalla_optimizada, calidad, True)
        await ws.send(json.dumps({"tipo": "pantalla_frame", **paquete}))
'@

if ($bridgeTxt -notmatch 'tipo == "touch_screen_tap"') {
    $bridgeTxt = $bridgeTxt -replace '(elif tipo == "solicitar_pantalla":)', ($accionesTouchHost + "`n`n    `$1")
}
Save-CleanAsciiUtf8 -RelPath "pc_remote_bridge.py" -Text $bridgeTxt

# ==============================================================================
# 2. NUEVO COMPONENTE MODULAR: LiveTouchScreenModal.tsx (MONITOR EN VIVO TACTIL)
# ==============================================================================
$liveTouchModalCode = @'
import { useState, useEffect, useRef, useCallback } from 'react';
import { createPortal } from 'react-dom';
import { getBackendUrls } from '../../services/config';

interface LiveTouchScreenModalProps {
  abierto: boolean;
  onClose: () => void;
  urlReciente?: string;
}

type ModoToque = 'left' | 'double' | 'right' | 'scroll';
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
  const [modoToque, setModoToque] = useState<ModoToque>('left');
  const [calidad, setCalidad] = useState<CalidadStream>('fluido');
  const [fpsIntervalMs, setFpsIntervalMs] = useState<number>(220);
  const [pausado, setPausado] = useState(false);
  const [rotarPaisaje, setRotarPaisaje] = useState(false);
  const [zoomNivel, setZoomNivel] = useState<1 | 1.5 | 2>(1);
  const [textoTeclado, setTextoTeclado] = useState('');
  const [mostrarTeclado, setMostrarTeclado] = useState(false);
  const [ripples, setRipples] = useState<RippleMarca[]>([]);

  const wsRef = useRef<WebSocket | null>(null);
  const imgRef = useRef<HTMLImageElement | null>(null);
  const dragStartYRef = useRef<number | null>(null);
  const dragCoordsRef = useRef<{ nx: number; ny: number }>({ nx: 0.5, ny: 0.5 });
  const esperandoFrameRef = useRef(false);

  // Bloquear scroll del body en celular mientras la pantalla en vivo este activa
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
            // Desbloqueo de seguridad si un paquete tarda mas de 900ms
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
      wsRef.current?.close();
      wsRef.current = null;
    };
  }, [abierto, calidad, fpsIntervalMs, pausado]);

  if (!abierto) return null;

  // Calcula coordenadas exactas (0.0 a 1.0) corrigiendo incluso cuando el modal esta girado 90 grados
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
      // Cuando el contenedor padre tiene rotate(90deg), el eje X visual de la imagen va de arriba hacia abajo en pantalla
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

  const handlePointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    const coords = calcularCoordenadasNormalizadas(e.clientX, e.clientY);
    if (!coords) return;

    if (modoToque === 'scroll') {
      dragStartYRef.current = rotarPaisaje ? e.clientX : e.clientY;
      dragCoordsRef.current = coords;
      return;
    }

    if (navigator.vibrate) navigator.vibrate(18);
    agregarRipple(coords.nx, coords.ny, modoToque);
    enviarAccion({
      tipo: 'touch_screen_tap',
      nx: coords.nx,
      ny: coords.ny,
      clic: modoToque,
      calidad,
    });
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (modoToque !== 'scroll' || dragStartYRef.current === null) return;
    const actualAxis = rotarPaisaje ? e.clientX : e.clientY;
    const diff = actualAxis - dragStartYRef.current;

    if (Math.abs(diff) >= 36) {
      // Deslizar dedo hacia arriba baja la pagina (como en celular natural)
      const wheelDelta = diff < 0 ? -280 : 280;
      dragStartYRef.current = actualAxis;
      enviarAccion({
        tipo: 'touch_screen_scroll',
        nx: dragCoordsRef.current.nx,
        ny: dragCoordsRef.current.ny,
        dy: wheelDelta,
        calidad,
      });
    }
  };

  const handlePointerUp = () => {
    dragStartYRef.current = null;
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
        {/* Barra Superior de Control Tactil */}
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

        {/* Barra de Teclado Remoto Desplegable (Para buscar peliculas en Prime Video / YouTube) */}
        {mostrarTeclado && (
          <div style={{ display: 'flex', gap: '0.38rem', flexWrap: 'wrap', background: '#0e1524', padding: '0.45rem', borderRadius: '10px', border: '1px solid #24324d', flexShrink: 0 }}>
            <input
              type="text"
              value={textoTeclado}
              onChange={(e) => setTextoTeclado(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') enviarTextoAlPc(true);
              }}
              placeholder="Escribe película, serie o búsqueda para enviar al PC..."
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

        {/* Lienzo Principal del Monitor en Vivo con Deteccion Tactil Exacta */}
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

              {/* Ondas Visuales (Laser Ripple) donde tocaste */}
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
              Recibiendo señal de video en vivo desde tu PC...
            </div>
          )}
        </div>

        {/* Dock Inferior de Modos Tactiles + Controles Streaming (Prime Video / Netflix / YouTube) */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.4rem', flexWrap: 'wrap', flexShrink: 0 }}>
          {/* Selector de Tipo de Toque */}
          <div style={{ display: 'flex', gap: '0.32rem', flexWrap: 'wrap' }}>
            {[
              { id: 'left', label: 'Toque = Clic', color: '#38bdf8' },
              { id: 'double', label: 'Doble Clic', color: '#10b981' },
              { id: 'right', label: 'Clic Derecho', color: '#f59e0b' },
              { id: 'scroll', label: 'Arrastrar = Bajar Página', color: '#a855f7' },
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

          {/* Atajos Multimedia de Cine + Calidad */}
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
              Cerrar Pestaña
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
              <option value="fluido">Rápido (Fluido)</option>
              <option value="hd">HD Nítido</option>
              <option value="ultra">Ultra 1080p</option>
            </select>
          </div>
        </div>
      </div>
    </div>,
    document.body
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/modals/LiveTouchScreenModal.tsx" -Text $liveTouchModalCode

# ==============================================================================
# 3. CONECTAR pcRemoteLauncher.ts CON APERTURA INTERACTIVA DE LA PANTALLA EN VIVO
# ==============================================================================
$launcherCode = @'
import { getBackendUrls } from '../services/config';

export function disparar AperturaPantallaViva(etiqueta?: string) {
  window.dispatchEvent(
    new CustomEvent('harvis:open-live-screen', {
      detail: { etiqueta: etiqueta || '' },
    })
  );
}
'@
# Escribir funcion limpia sin espacio accidental
$launcherCleanCode = @'
import { getBackendUrls } from '../services/config';

export function abrirModalPantallaViva(etiqueta?: string) {
  window.dispatchEvent(
    new CustomEvent('harvis:open-live-screen', {
      detail: { etiqueta: etiqueta || '' },
    })
  );
}

function mostrarBannerAccesoConTouch(etiqueta: string) {
  const prev = document.getElementById('harvis-pc-launch-toast');
  if (prev) prev.remove();

  const autoVer = localStorage.getItem('harvis_auto_live_screen') === '1';
  if (autoVer) {
    setTimeout(() => abrirModalPantallaViva(etiqueta), 550);
  }

  const wrap = document.createElement('div');
  wrap.id = 'harvis-pc-launch-toast';
  Object.assign(wrap.style, {
    position: 'fixed',
    bottom: '18px',
    left: '50%',
    transform: 'translateX(-50%)',
    background: 'linear-gradient(135deg, #0b111e, #152238)',
    color: '#f8fafc',
    border: '1px solid #38bdf8',
    borderRadius: '14px',
    padding: '10px 14px',
    display: 'flex',
    alignItems: 'center',
    gap: '10px',
    boxShadow: '0 14px 40px rgba(0,0,0,0.85)',
    zIndex: '9999998',
    maxWidth: '94vw',
    flexWrap: 'wrap',
  });

  const txt = document.createElement('span');
  txt.textContent = `Abierto en PC: ${etiqueta}`;
  Object.assign(txt.style, {
    fontSize: '0.75rem',
    fontWeight: '700',
    color: '#e2e8f0',
  });

  const btnVer = document.createElement('button');
  btnVer.type = 'button';
  btnVer.textContent = 'Ver Pantalla Touch en Vivo';
  Object.assign(btnVer.style, {
    padding: '6px 12px',
    borderRadius: '8px',
    background: '#38bdf8',
    color: '#06101a',
    border: 'none',
    fontSize: '0.73rem',
    fontWeight: '800',
    cursor: 'pointer',
  });
  btnVer.onclick = () => {
    wrap.remove();
    abrirModalPantallaViva(etiqueta);
  };

  const btnAuto = document.createElement('button');
  btnAuto.type = 'button';
  btnAuto.textContent = autoVer ? 'Auto: ON' : 'Auto: OFF';
  Object.assign(btnAuto.style, {
    padding: '5px 9px',
    borderRadius: '8px',
    background: autoVer ? 'rgba(16,185,129,0.2)' : '#1e293b',
    color: autoVer ? '#10b981' : '#94a3b8',
    border: '1px solid #334155',
    fontSize: '0.68rem',
    fontWeight: '700',
    cursor: 'pointer',
  });
  btnAuto.onclick = () => {
    const next = localStorage.getItem('harvis_auto_live_screen') !== '1';
    localStorage.setItem('harvis_auto_live_screen', next ? '1' : '0');
    btnAuto.textContent = next ? 'Auto: ON' : 'Auto: OFF';
    btnAuto.style.color = next ? '#10b981' : '#94a3b8';
    if (next) {
      wrap.remove();
      abrirModalPantallaViva(etiqueta);
    }
  };

  wrap.appendChild(txt);
  wrap.appendChild(btnVer);
  wrap.appendChild(btnAuto);
  document.body.appendChild(wrap);

  setTimeout(() => {
    if (document.body.contains(wrap)) wrap.remove();
  }, 6500);
}

export async function abrirEnPcHost(urlOrProtocol: string) {
  const limpio = (urlOrProtocol || '').trim();
  if (!limpio) return;

  try {
    const { apiUrl } = getBackendUrls();
    await fetch(`${apiUrl}/remoto/abrir`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ url: limpio }),
    });
    let etiqueta = limpio.replace(/^https?:\/\/(www\.)?/, '').split('/')[0];
    if (etiqueta.length > 26) etiqueta = etiqueta.slice(0, 26) + '...';
    mostrarBannerAccesoConTouch(etiqueta);
  } catch (err) {
    console.error('Error enviando acceso directo al PC:', err);
  }
}

export function instalarInterceptorAccesosPc() {
  const w = window as unknown as { __harvisPcInterceptorInstalled?: boolean };
  if (w.__harvisPcInterceptorInstalled) return;
  w.__harvisPcInterceptorInstalled = true;

  const originalOpen = window.open.bind(window);

  window.open = function (url?: string | URL, target?: string, features?: string): Window | null {
    const strUrl = url ? String(url) : '';
    if (!strUrl || strUrl.startsWith('blob:') || strUrl.startsWith('data:')) {
      return originalOpen(url, target, features);
    }

    if (
      strUrl.startsWith('http://') ||
      strUrl.startsWith('https://') ||
      strUrl.startsWith('spotify:') ||
      strUrl.startsWith('discord:') ||
      strUrl.startsWith('steam://') ||
      strUrl.startsWith('ms-settings:')
    ) {
      void abrirEnPcHost(strUrl);
      return null;
    }

    return originalOpen(url, target, features);
  };

  document.addEventListener(
    'click',
    (e) => {
      const targetEl = e.target as HTMLElement | null;
      if (!targetEl) return;
      const anchor = targetEl.closest('a');
      if (!anchor) return;

      const href = anchor.getAttribute('href') || '';
      const isDownload = anchor.hasAttribute('download') || href.startsWith('blob:') || href.startsWith('data:');
      if (isDownload) return;

      if (
        href.startsWith('http://') ||
        href.startsWith('https://') ||
        href.startsWith('spotify:') ||
        href.startsWith('discord:') ||
        href.startsWith('steam://')
      ) {
        e.preventDefault();
        e.stopPropagation();
        void abrirEnPcHost(href);
      }
    },
    true
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/utils/pcRemoteLauncher.ts" -Text $launcherCleanCode

# ==============================================================================
# 4. INTEGRAR BOTON DIRECTO "Pantalla PC en Vivo (Touch)" Y LISTENER EN LeftCorePanel.tsx
# ==============================================================================
$lcpPath = Join-Path (Get-Location) "frontend/src/components/hud/LeftCorePanel.tsx"
$lcpTxt = [System.IO.File]::ReadAllText($lcpPath, [System.Text.Encoding]::UTF8)

if ($lcpTxt -notmatch "LiveTouchScreenModal") {
    if ($lcpTxt -notmatch "useEffect") {
        $lcpTxt = $lcpTxt -replace "import \{ useState \} from 'react';", "import { useState, useEffect } from 'react';"
    }
    $lcpTxt = $lcpTxt -replace "import \{ SystemMonitorModal \} from '\.\./modals/SystemMonitorModal';", "import { SystemMonitorModal } from '../modals/SystemMonitorModal';`nimport { LiveTouchScreenModal } from '../modals/LiveTouchScreenModal';"

    $hookListener = @'
  const [monitorPcAbierto, setMonitorPcAbierto] = useState(false);
  const [pantallaVivaAbierta, setPantallaVivaAbierta] = useState(false);
  const [urlVivaReciente, setUrlVivaReciente] = useState('');

  useEffect(() => {
    const handler = (ev: Event) => {
      const custom = ev as CustomEvent<{ etiqueta?: string }>;
      setUrlVivaReciente(custom.detail?.etiqueta || '');
      setPantallaVivaAbierta(true);
    };
    window.addEventListener('harvis:open-live-screen', handler);
    return () => window.removeEventListener('harvis:open-live-screen', handler);
  }, []);
'@

    $lcpTxt = $lcpTxt -replace "const \[monitorPcAbierto, setMonitorPcAbierto\] = useState\(false\);", $hookListener

    $botonPantallaViva = @'
      <button
        type="button"
        onClick={() => setPantallaVivaAbierta(true)}
        style={{
          width: '100%',
          padding: '0.52rem',
          background: 'linear-gradient(90deg, rgba(56, 189, 248, 0.2), rgba(168, 85, 247, 0.16))',
          border: '1px solid #38bdf8',
          borderRadius: '10px',
          color: '#38bdf8',
          fontSize: '0.73rem',
          fontWeight: 800,
          cursor: 'pointer',
        }}
      >
        Pantalla PC en Vivo (Touch)
      </button>
      <LiveTouchScreenModal
        abierto={pantallaVivaAbierta}
        onClose={() => setPantallaVivaAbierta(false)}
        urlReciente={urlVivaReciente}
      />
'@

    $lcpTxt = $lcpTxt -replace "(<SystemMonitorModal abierto=\{monitorPcAbierto\} onClose=\{\(\) => setMonitorPcAbierto\(false\)\} />)", ("`$1`n" + $botonPantallaViva)
    Save-CleanAsciiUtf8 -RelPath "frontend/src/components/hud/LeftCorePanel.tsx" -Text $lcpTxt
}

# ==============================================================================
# 5. COPIAR AL CONTENEDOR FRONTEND Y REINICIAR PUENTE WINDOWS CON WATCHDOG
# ==============================================================================
docker cp frontend/src/components/modals/LiveTouchScreenModal.tsx harviesdos_frontend:/app/src/components/modals/LiveTouchScreenModal.tsx
docker cp frontend/src/utils/pcRemoteLauncher.ts harviesdos_frontend:/app/src/utils/pcRemoteLauncher.ts
docker cp frontend/src/components/hud/LeftCorePanel.tsx harviesdos_frontend:/app/src/components/hud/LeftCorePanel.tsx
docker compose restart frontend

# Reiniciar el puente Python para cargar SetProcessDPIAware y touch_screen_tap
Get-Process python -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
if (Test-Path "harvis_bridge_watchdog.py") {
    $rutaWatchdog = Join-Path (Get-Location) "harvis_bridge_watchdog.py"
    Start-Process python -WindowStyle Hidden -ArgumentList "`"$rutaWatchdog`""
} else {
    $rutaBridge = Join-Path (Get-Location) "pc_remote_bridge.py"
    Start-Process python -ArgumentList "`"$rutaBridge`""
}

Write-Host "`nPantalla PC en Vivo con Control Tactil Directo instalada con exito!" -ForegroundColor Green