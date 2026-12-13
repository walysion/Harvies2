import { useState, useRef, useEffect } from 'react';
import { createPortal } from 'react-dom';
import { getBackendUrls } from '../../services/config';
import { voice } from '../../utils/voiceEngine';

interface MobileRemoteDeckProps {
  abierto: boolean;
  onClose: () => void;
}

type TabRemoto = 'touchpad' | 'sensores' | 'audio' | 'camara' | 'energia' | 'pantalla';

interface AlarmaItem {
  id: string;
  hora: string;
  etiqueta: string;
  activa: boolean;
}

interface ProcesoItem {
  pid: number;
  nombre: string;
  ram_mb: number;
}

export function MobileRemoteDeck({ abierto, onClose }: MobileRemoteDeckProps) {
  const [tab, setTab] = useState<TabRemoto>('touchpad');
  const [wsConectado, setWsConectado] = useState(false);
  const [hostWindowsActivo, setHostWindowsActivo] = useState(false);

  // Touchpad & Numpad
  const [textoTeclado, setTextoTeclado] = useState('');
  const [mostrarNumpad, setMostrarNumpad] = useState(false);
  const [sensibilidad, setSensibilidad] = useState(2.2);

  // Sensores (Air Mouse, Volante, Agitar)
  const [airMouseActivo, setAirMouseActivo] = useState(false);
  const [shakeActivo, setShakeActivo] = useState(false);

  // Audio & Soundboard
  const [textoIntercom, setTextoIntercom] = useState('');

  // Camara & Escaner / QR
  const [urlAbrirPc, setUrlAbrirPc] = useState('');
  const [estadoEscaner, setEstadoEscaner] = useState('');

  // Energia, Alarmas & Telemetria CPU/RAM
  const [brillo, setBrillo] = useState(80);
  const [minutosApagado, setMinutosApagado] = useState(45);
  const [macWol, setMacWol] = useState('');
  const [alarmas, setAlarmas] = useState<AlarmaItem[]>([]);
  const [nuevaHora, setNuevaHora] = useState('07:30');
  const [nuevaEtiqueta, setNuevaEtiqueta] = useState('Despertar Walter');
  const [telemetria, setTelemetria] = useState<{ cpu: number; ram: number; temp: number | null }>({ cpu: 0, ram: 0, temp: null });

  // Pantalla & Procesos
  const [pantallaImg, setPantallaImg] = useState<string>('');
  const [procesos, setProcesos] = useState<ProcesoItem[]>([]);
  const [estadoArchivo, setEstadoArchivo] = useState<string>('');

  const wsRef = useRef<WebSocket | null>(null);
  const pointerRef = useRef<{ x: number; y: number; time: number; active: boolean } | null>(null);

  const vibrar = (ms = 18) => {
    if (typeof navigator !== 'undefined' && 'vibrate' in navigator) {
      try { navigator.vibrate(ms); } catch {}
    }
  };

  const enviarAccionHost = (accion: Record<string, any>) => {
    if (wsRef.current && wsRef.current.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion }));
    }
  };

  useEffect(() => {
    if (!abierto) return;
    const { wsUrl, apiUrl } = getBackendUrls();
    const remotoWsUrl = wsUrl.replace(/\/ws$/, '/ws/remoto');
    const ws = new WebSocket(remotoWsUrl);
    wsRef.current = ws;

    ws.onopen = () => {
      setWsConectado(true);
      ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_telemetria' } }));
    };
    ws.onclose = () => setWsConectado(false);
    ws.onmessage = (ev) => {
      try {
        const msg = JSON.parse(ev.data);
        if (msg.tipo === 'pantalla_frame' && msg.imagen) {
          setPantallaImg(`data:image/jpeg;base64,${msg.imagen}`);
          setHostWindowsActivo(true);
        } else if (msg.tipo === 'lista_procesos' && Array.isArray(msg.procesos)) {
          setProcesos(msg.procesos);
          setHostWindowsActivo(true);
        } else if (msg.tipo === 'telemetria_pc') {
          setTelemetria({ cpu: msg.cpu || 0, ram: msg.ram || 0, temp: msg.temp ?? null });
          setHostWindowsActivo(true);
        } else if (msg.tipo === 'host_online') {
          setHostWindowsActivo(true);
        }
      } catch {}
    };

    fetch(`${apiUrl}/remoto/alarmas`)
      .then((r) => r.json())
      .then((d) => { if (Array.isArray(d.alarmas)) setAlarmas(d.alarmas); })
      .catch(() => {});

    return () => {
      ws.close();
      wsRef.current = null;
    };
  }, [abierto]);

  // Sensor Giroscopio -> Air Mouse en el aire
  useEffect(() => {
    if (!airMouseActivo || !abierto) return;
    const onOrientation = (e: DeviceOrientationEvent) => {
      if (e.gamma === null || e.beta === null) return;
      const dx = Math.abs(e.gamma) > 3 ? e.gamma * 0.75 : 0;
      const dy = Math.abs(e.beta - 45) > 3 ? (e.beta - 45) * 0.75 : 0;
      if (dx !== 0 || dy !== 0) {
        enviarAccionHost({ tipo: 'mouse_move', dx, dy });
      }
    };
    window.addEventListener('deviceorientation', onOrientation);
    return () => window.removeEventListener('deviceorientation', onOrientation);
  }, [airMouseActivo, abierto]);

  // Sensor Acelerometro -> Agitar celular para silenciar PC
  useEffect(() => {
    if (!shakeActivo || !abierto) return;
    let lastShake = 0;
    const onMotion = (e: DeviceMotionEvent) => {
      const acc = e.accelerationIncludingGravity;
      if (!acc) return;
      const fuerza = Math.abs(acc.x || 0) + Math.abs(acc.y || 0) + Math.abs(acc.z || 0);
      if (fuerza > 36 && Date.now() - lastShake > 1500) {
        lastShake = Date.now();
        vibrar(60);
        enviarAccionHost({ tipo: 'audio_control', cmd: 'mute' });
      }
    };
    window.addEventListener('devicemotion', onMotion);
    return () => window.removeEventListener('devicemotion', onMotion);
  }, [shakeActivo, abierto]);

  const deltaAcumRef = useRef<{ dx: number; dy: number; rafId: number | null }>({ dx: 0, dy: 0, rafId: null });

  const onPadPointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    e.currentTarget.setPointerCapture(e.pointerId);
    pointerRef.current = { x: e.clientX, y: e.clientY, time: Date.now(), active: true };
  };

  const onPadPointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!pointerRef.current || !pointerRef.current.active) return;
    const dx = (e.clientX - pointerRef.current.x) * sensibilidad;
    const dy = (e.clientY - pointerRef.current.y) * sensibilidad;
    pointerRef.current.x = e.clientX;
    pointerRef.current.y = e.clientY;

    deltaAcumRef.current.dx += dx;
    deltaAcumRef.current.dy += dy;

    if (deltaAcumRef.current.rafId === null) {
      deltaAcumRef.current.rafId = requestAnimationFrame(() => {
        const sendDx = Math.round(deltaAcumRef.current.dx);
        const sendDy = Math.round(deltaAcumRef.current.dy);
        deltaAcumRef.current.dx = 0;
        deltaAcumRef.current.dy = 0;
        deltaAcumRef.current.rafId = null;
        if (sendDx !== 0 || sendDy !== 0) {
          enviarAccionHost({ tipo: 'mouse_move', dx: sendDx, dy: sendDy });
        }
      });
    }
  };

  const onPadPointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!pointerRef.current) return;
    const duracion = Date.now() - pointerRef.current.time;
    if (duracion < 190) {
      vibrar(15);
      enviarAccionHost({ tipo: 'mouse_click', button: e.button === 2 ? 'right' : 'left' });
    }
    pointerRef.current = null;
  };

  const agregarAlarma = async () => {
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/remoto/alarmas`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ hora: nuevaHora, etiqueta: nuevaEtiqueta }),
      });
      const data = await res.json();
      if (data.ok) { vibrar(20); setAlarmas(data.alarmas); }
    } catch {}
  };

  const eliminarAlarma = async (id: string) => {
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/remoto/alarmas/${id}`, { method: 'DELETE' });
      const data = await res.json();
      if (data.ok) setAlarmas(data.alarmas);
    } catch {}
  };

  const capturarCamaraAlEscritorio = (file?: File) => {
    if (!file) return;
    setEstadoEscaner('Enviando escaneo al Escritorio del PC...');
    const reader = new FileReader();
    reader.onload = () => {
      enviarAccionHost({
        tipo: 'guardar_escaneo',
        imagen_b64: reader.result,
        nombre: `escaneo_harvis_${Date.now()}.jpg`,
      });
      vibrar(30);
      setEstadoEscaner('Guardado en el Escritorio de tu PC!');
    };
    reader.readAsDataURL(file);
  };

  const subirArchivoAlPc = async (file?: File) => {
    if (!file) return;
    setEstadoArchivo('Transfiriendo archivo...');
    try {
      const { apiUrl } = getBackendUrls();
      const fd = new FormData();
      fd.append('archivo', file);
      const res = await fetch(`${apiUrl}/remoto/subir-archivo`, { method: 'POST', body: fd });
      const data = await res.json();
      if (data.ok) {
        vibrar(25);
        setEstadoArchivo(`Recibido en PC: ${data.archivo}`);
      }
    } catch {
      setEstadoArchivo('Error de transferencia');
    }
  };

  if (!abierto) return null;

  return createPortal(
    <div
      onClick={onClose}
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(5, 7, 11, 0.88)',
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
          maxWidth: '760px',
          height: 'min(93dvh, 780px)',
          background: 'linear-gradient(180deg, #10151f 0%, #090c12 100%)',
          border: '1px solid var(--accent)',
          borderRadius: '18px',
          boxShadow: '0 25px 80px rgba(0,0,0,0.95)',
          display: 'flex',
          flexDirection: 'column',
          padding: 'clamp(0.8rem, 2.2vw, 1.2rem)',
          gap: '0.7rem',
          overflow: 'hidden',
          boxSizing: 'border-box',
        }}
      >
        {/* Cabecera */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
          <div>
            <div style={{ fontSize: '0.86rem', fontWeight: 800, letterSpacing: '0.08em', color: 'var(--accent)' }}>
              SUITE MANDO REMOTO TOTAL PC
            </div>
            <div style={{ fontSize: '0.68rem', color: hostWindowsActivo ? '#10b981' : wsConectado ? '#38bdf8' : '#f59e0b' }}>
              {hostWindowsActivo ? 'Puente Windows Win32 conectado y listo' : wsConectado ? 'Enlace WebSocket activo' : 'Conectando...'}
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            style={{ padding: '0.45rem 0.8rem', borderRadius: '9px', background: '#1a202c', border: '1px solid #2d3748', color: '#f3f4f6', fontSize: '0.75rem', fontWeight: 700, cursor: 'pointer' }}
          >
            Cerrar
          </button>
        </div>

        {/* Pestanas Tactiles */}
        <div className="harvis-pills-scroll" style={{ display: 'flex', gap: '0.38rem', overflowX: 'auto', paddingBottom: '4px', flexShrink: 0 }}>
          {[
            { id: 'touchpad', label: 'Touchpad & Teclado' },
            { id: 'sensores', label: 'Air Mouse & Sensores' },
            { id: 'audio', label: 'Audio & Soundboard' },
            { id: 'camara', label: 'Camara / OCR / Web' },
            { id: 'energia', label: 'Alarmas & CPU/RAM' },
            { id: 'pantalla', label: 'Pantalla & Archivos' },
          ].map((item) => (
            <button
              key={item.id}
              type="button"
              onClick={() => { vibrar(12); setTab(item.id as TabRemoto); }}
              style={{
                padding: '0.4rem 0.8rem',
                borderRadius: '999px',
                fontSize: '0.73rem',
                fontWeight: 700,
                background: tab === item.id ? 'var(--accent)' : '#161c26',
                color: tab === item.id ? '#0b0e14' : '#9ca3af',
                border: tab === item.id ? '1px solid var(--accent)' : '1px solid #252e3d',
                cursor: 'pointer',
                whiteSpace: 'nowrap',
                flexShrink: 0,
              }}
            >
              {item.label}
            </button>
          ))}
        </div>

        {/* Cuerpo Scrolleable */}
        <div className="harvis-dark-scroll" style={{ flex: 1, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.7rem', paddingRight: '2px' }}>
          {/* TAB 1: TOUCHPAD DE ALTA PRECISION + TECLADO + NUMPAD */}
          {tab === 'touchpad' && (
            <>
              <div style={{ display: 'flex', gap: '0.45rem', alignItems: 'stretch' }}>
                <div
                  onPointerDown={onPadPointerDown}
                  onPointerMove={onPadPointerMove}
                  onPointerUp={onPadPointerUp}
                  onContextMenu={(e) => { e.preventDefault(); enviarAccionHost({ tipo: 'mouse_click', button: 'right' }); }}
                  style={{
                    flex: 1,
                    height: '215px',
                    borderRadius: '14px',
                    background: 'radial-gradient(circle at center, rgba(234,179,8,0.1), #121722)',
                    border: '1px dashed var(--accent)',
                    display: 'flex',
                    flexDirection: 'column',
                    alignItems: 'center',
                    justifyContent: 'center',
                    userSelect: 'none',
                    touchAction: 'none',
                    color: '#9ca3af',
                    fontSize: '0.76rem',
                    textAlign: 'center',
                    padding: '1rem',
                    cursor: 'crosshair',
                  }}
                >
                  <div style={{ fontWeight: 800, color: 'var(--accent)', marginBottom: '4px' }}>TOUCHPAD WIN32 DE ALTA VELOCIDAD</div>
                  <div>Desliza para mover cursor &middot; Toque = Clic &middot; Doble clic abajo</div>
                </div>

                {/* Barra lateral de Scroll Tactil */}
                <div style={{ display: 'flex', flexDirection: 'column', gap: '0.4rem', width: '54px' }}>
                  <button
                    type="button"
                    onClick={() => { vibrar(10); enviarAccionHost({ tipo: 'mouse_scroll', dy: 240 }); }}
                    style={{ flex: 1, borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: 'var(--accent)', fontWeight: 800, fontSize: '0.72rem', cursor: 'pointer' }}
                  >
                    Subir
                  </button>
                  <button
                    type="button"
                    onClick={() => { vibrar(10); enviarAccionHost({ tipo: 'mouse_scroll', dy: -240 }); }}
                    style={{ flex: 1, borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: 'var(--accent)', fontWeight: 800, fontSize: '0.72rem', cursor: 'pointer' }}
                  >
                    Bajar
                  </button>
                </div>
              </div>

              {/* Botones Clic Izq / Doble Clic / Clic Der */}
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr 1fr', gap: '0.45rem' }}>
                <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'mouse_click', button: 'left' }); }} style={{ padding: '0.65rem', borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                  Clic Izq
                </button>
                <button type="button" onClick={() => { vibrar(20); enviarAccionHost({ tipo: 'mouse_click', button: 'left', double: true }); }} style={{ padding: '0.65rem', borderRadius: '10px', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                  Doble Clic
                </button>
                <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'mouse_click', button: 'right' }); }} style={{ padding: '0.65rem', borderRadius: '10px', background: '#18202c', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                  Clic Der
                </button>
              </div>

              {/* Sensibilidad */}
              <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem', fontSize: '0.72rem', color: '#9ca3af' }}>
                <span>Velocidad cursor:</span>
                <input type="range" min={1} max={5} step={0.2} value={sensibilidad} onChange={(e) => setSensibilidad(Number(e.target.value))} style={{ flex: 1, accentColor: 'var(--accent)' }} />
                <span style={{ color: 'var(--accent)', fontWeight: 700 }}>{sensibilidad.toFixed(1)}x</span>
              </div>

              {/* Teclado Remoto + Toggle Numpad */}
              <div style={{ display: 'flex', gap: '0.4rem' }}>
                <input
                  type="text"
                  value={textoTeclado}
                  onChange={(e) => setTextoTeclado(e.target.value)}
                  placeholder="Escribir texto directo al PC..."
                  style={{ flex: 1, padding: '0.6rem 0.75rem', borderRadius: '10px', background: '#161c26', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.78rem', outline: 'none' }}
                />
                <button
                  type="button"
                  onClick={() => {
                    vibrar(15);
                    enviarAccionHost({ tipo: 'keyboard_type', texto: textoTeclado, enter: true });
                    setTextoTeclado('');
                  }}
                  style={{ padding: '0.6rem 0.85rem', borderRadius: '10px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.75rem', cursor: 'pointer' }}
                >
                  Enviar
                </button>
                <button
                  type="button"
                  onClick={() => setMostrarNumpad(!mostrarNumpad)}
                  style={{ padding: '0.6rem 0.7rem', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#e5e7eb', fontWeight: 700, fontSize: '0.72rem', cursor: 'pointer' }}
                >
                  123
                </button>
              </div>

              {mostrarNumpad && (
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: '0.38rem', background: '#131822', padding: '0.6rem', borderRadius: '11px' }}>
                  {['7', '8', '9', '/', '4', '5', '6', '*', '1', '2', '3', '-', '0', '.', 'enter', '+'].map((k) => (
                    <button
                      key={k}
                      type="button"
                      onClick={() => { vibrar(12); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: [k] }); }}
                      style={{ padding: '0.58rem', borderRadius: '8px', background: k === 'enter' ? 'var(--accent)' : '#1d2534', border: 'none', color: k === 'enter' ? '#0b0e14' : '#f3f4f6', fontWeight: 800, fontSize: '0.8rem', cursor: 'pointer' }}
                    >
                      {k === 'enter' ? 'OK' : k}
                    </button>
                  ))}
                </div>
              )}

              {/* Atajos Rapidos */}
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(88px, 1fr))', gap: '0.38rem' }}>
                {[
                  { label: 'Alt + Tab', teclas: ['alt', 'tab'] },
                  { label: 'Escritorio', teclas: ['win', 'd'] },
                  { label: 'Copiar', teclas: ['ctrl', 'c'] },
                  { label: 'Pegar', teclas: ['ctrl', 'v'] },
                  { label: 'Cerrar Tab', teclas: ['ctrl', 'w'] },
                  { label: 'Esc', teclas: ['esc'] },
                ].map((k) => (
                  <button key={k.label} type="button" onClick={() => { vibrar(12); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: k.teclas }); }} style={{ padding: '0.48rem', borderRadius: '8px', background: '#141923', border: '1px solid #252e3d', color: '#d1d5db', fontSize: '0.71rem', fontWeight: 600, cursor: 'pointer' }}>
                    {k.label}
                  </button>
                ))}
              </div>
            </>
          )}

          {/* TAB 2: AIR MOUSE GIROSCOPIO, AGITAR PARA SILENCIAR & CRUCETA */}
          {tab === 'sensores' && (
            <>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.5rem' }}>
                <button
                  type="button"
                  onClick={() => { vibrar(25); setAirMouseActivo(!airMouseActivo); }}
                  style={{
                    padding: '0.85rem',
                    borderRadius: '12px',
                    background: airMouseActivo ? 'var(--accent)' : '#161d29',
                    border: '1px solid var(--accent)',
                    color: airMouseActivo ? '#0b0e14' : 'var(--accent)',
                    fontWeight: 800,
                    fontSize: '0.76rem',
                    cursor: 'pointer',
                  }}
                >
                  {airMouseActivo ? 'Air Mouse: ACTIVO' : 'Activar Air Mouse (Giroscopio)'}
                </button>

                <button
                  type="button"
                  onClick={() => { vibrar(25); setShakeActivo(!shakeActivo); }}
                  style={{
                    padding: '0.85rem',
                    borderRadius: '12px',
                    background: shakeActivo ? '#10b981' : '#161d29',
                    border: '1px solid #10b981',
                    color: shakeActivo ? '#0b0e14' : '#10b981',
                    fontWeight: 800,
                    fontSize: '0.76rem',
                    cursor: 'pointer',
                  }}
                >
                  {shakeActivo ? 'Agitar = Mute: ON' : 'Agitar para Silenciar PC'}
                </button>
              </div>

              {/* Cruceta Direccional / Presentador */}
              <div style={{ background: '#141923', padding: '1rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>CRUCETA DIRECCIONAL / PRESENTADOR DIAPOSITIVAS</div>
                <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['up'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                  Arriba
                </button>
                <div style={{ display: 'flex', gap: '0.5rem' }}>
                  <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['left'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                    Anterior
                  </button>
                  <button type="button" onClick={() => { vibrar(20); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['enter'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 800, cursor: 'pointer' }}>
                    OK
                  </button>
                  <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['right'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                    Siguiente
                  </button>
                </div>
                <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'keyboard_hotkey', teclas: ['down'] }); }} style={{ width: '76px', height: '48px', borderRadius: '10px', background: '#1e2636', border: '1px solid #303c54', color: '#fff', fontWeight: 700, cursor: 'pointer' }}>
                  Abajo
                </button>
              </div>
            </>
          )}

          {/* TAB 3: AUDIO, VOLUMEN, MULTIMEDIA Y SOUNDBOARD CHILENO */}
          {tab === 'audio' && (
            <>
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>VOLUMEN & MULTIMEDIA YOUTUBE / SPOTIFY</div>
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.45rem' }}>
                  <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'audio_control', cmd: 'vol_down' }); }} style={{ padding: '0.65rem', borderRadius: '9px', background: '#1c2331', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, cursor: 'pointer' }}>
                    Vol -
                  </button>
                  <button type="button" onClick={() => { vibrar(25); enviarAccionHost({ tipo: 'audio_control', cmd: 'mute' }); }} style={{ padding: '0.65rem', borderRadius: '9px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontWeight: 700, cursor: 'pointer' }}>
                    Mute
                  </button>
                  <button type="button" onClick={() => { vibrar(15); enviarAccionHost({ tipo: 'audio_control', cmd: 'vol_up' }); }} style={{ padding: '0.65rem', borderRadius: '9px', background: '#1c2331', border: '1px solid #2d3748', color: '#f3f4f6', fontWeight: 700, cursor: 'pointer' }}>
                    Vol +
                  </button>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(5, 1fr)', gap: '0.35rem' }}>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'prev' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}>
                    Ant
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'seek_back' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}>
                    -5s
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'play_pause' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontSize: '0.72rem', fontWeight: 800, cursor: 'pointer' }}>
                    Play
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'seek_fwd' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}>
                    +5s
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'next' })} style={{ padding: '0.55rem 0.2rem', borderRadius: '8px', background: '#18202c', border: '1px solid #2a3444', color: '#e5e7eb', fontSize: '0.7rem', fontWeight: 600, cursor: 'pointer' }}>
                    Sig
                  </button>
                </div>

                <button type="button" onClick={() => enviarAccionHost({ tipo: 'audio_control', cmd: 'salida:sound' })} style={{ padding: '0.52rem', borderRadius: '8px', background: '#1a2230', border: '1px solid #2d384b', color: '#d1d5db', fontSize: '0.72rem', fontWeight: 600, cursor: 'pointer' }}>
                  Cambiar Salida de Audio (Audifonos / Parlantes / TV)
                </button>
              </div>

              {/* Soundboard con Voz Actual */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>SOUNDBOARD CHILENO & INTERCOMUNICADOR</div>
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.4rem' }}>
                  {[
                    'Que pasa mi sangre, estamos en linea!',
                    'Oye hermano, contesta el telefono po!',
                    'Sistemas de Harvis al cien por ciento.',
                    'Alerta maxima en la habitacion!',
                  ].map((frase) => (
                    <button
                      key={frase}
                      type="button"
                      onClick={() => {
                        vibrar(20);
                        voice.hablar(frase, true);
                        if (wsRef.current?.readyState === WebSocket.OPEN) {
                          wsRef.current.send(JSON.stringify({ tipo: 'walkie_talkie', texto: frase }));
                        }
                      }}
                      style={{ padding: '0.55rem', borderRadius: '8px', background: '#1a2230', border: '1px solid #2d3748', color: '#f3f4f6', fontSize: '0.7rem', textAlign: 'left', cursor: 'pointer' }}
                    >
                      {frase}
                    </button>
                  ))}
                </div>

                <div style={{ display: 'flex', gap: '0.4rem', marginTop: '4px' }}>
                  <input
                    type="text"
                    value={textoIntercom}
                    onChange={(e) => setTextoIntercom(e.target.value)}
                    placeholder="Escribe lo que quieres que diga el PC..."
                    style={{ flex: 1, padding: '0.55rem 0.7rem', borderRadius: '9px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.76rem' }}
                  />
                  <button
                    type="button"
                    onClick={() => {
                      if (!textoIntercom.trim()) return;
                      voice.hablar(textoIntercom, true);
                      if (wsRef.current?.readyState === WebSocket.OPEN) {
                        wsRef.current.send(JSON.stringify({ tipo: 'walkie_talkie', texto: textoIntercom }));
                      }
                      setTextoIntercom('');
                    }}
                    style={{ padding: '0.55rem 0.8rem', borderRadius: '9px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}
                  >
                    Decir
                  </button>
                </div>
              </div>
            </>
          )}

          {/* TAB 4: ESCANER CAMARA AL ESCRITORIO & LANZADOR DE ENLACES */}
          {tab === 'camara' && (
            <>
              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>ESCANER DE DOCUMENTOS / BOLETAS AL ESCRITORIO DEL PC</div>
                <div style={{ fontSize: '0.71rem', color: '#9ca3af' }}>
                  Toma una foto con la camara de tu celular y se guardara automaticamente en el Escritorio de Windows.
                </div>
                <input
                  type="file"
                  accept="image/*"
                  capture="environment"
                  onChange={(e) => capturarCamaraAlEscritorio(e.target.files?.[0])}
                  style={{ fontSize: '0.76rem', color: '#f3f4f6' }}
                />
                {estadoEscaner && <div style={{ fontSize: '0.72rem', color: '#10b981', fontWeight: 600 }}>{estadoEscaner}</div>}
              </div>

              <div style={{ background: '#141923', padding: '0.85rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--accent)' }}>ABRIR ENLACE O BUSQUEDA DIRECTO EN CHROME DEL PC</div>
                <div style={{ display: 'flex', gap: '0.4rem' }}>
                  <input
                    type="text"
                    value={urlAbrirPc}
                    onChange={(e) => setUrlAbrirPc(e.target.value)}
                    placeholder="Pega link de YouTube, TikTok o texto a buscar..."
                    style={{ flex: 1, padding: '0.58rem 0.75rem', borderRadius: '9px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.76rem' }}
                  />
                  <button
                    type="button"
                    onClick={() => {
                      if (!urlAbrirPc.trim()) return;
                      vibrar(20);
                      enviarAccionHost({ tipo: 'abrir_url_pc', url: urlAbrirPc });
                      setUrlAbrirPc('');
                    }}
                    style={{ padding: '0.58rem 0.85rem', borderRadius: '9px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.75rem', cursor: 'pointer' }}
                  >
                    Abrir en PC
                  </button>
                </div>
              </div>
            </>
          )}

          {/* TAB 5: MONITOR CPU/RAM, ALARMAS, ENERGIA Y WAKE-ON-LAN */}
          {tab === 'energia' && (
            <>
              {/* Monitor Telemetria CPU/RAM/Temp */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                <div style={{ display: 'flex', gap: '1rem', fontSize: '0.76rem' }}>
                  <span>CPU: <strong style={{ color: 'var(--accent)' }}>{telemetria.cpu}%</strong></span>
                  <span>RAM: <strong style={{ color: '#38bdf8' }}>{telemetria.ram}%</strong></span>
                  {telemetria.temp !== null && <span>Temp: <strong style={{ color: '#f87171' }}>{telemetria.temp}&deg;C</strong></span>}
                </div>
                <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_telemetria' })} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: '#1e2636', border: '1px solid #303c54', color: '#f3f4f6', fontSize: '0.7rem', cursor: 'pointer' }}>
                  Medir
                </button>
              </div>

              {/* Alarmas */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>ALARMAS DESPERTADOR EN PC</div>
                <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap' }}>
                  <input type="time" value={nuevaHora} onChange={(e) => setNuevaHora(e.target.value)} style={{ padding: '0.48rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.78rem' }} />
                  <input type="text" value={nuevaEtiqueta} onChange={(e) => setNuevaEtiqueta(e.target.value)} placeholder="Motivo..." style={{ flex: 1, minWidth: '130px', padding: '0.48rem 0.65rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.76rem' }} />
                  <button type="button" onClick={agregarAlarma} style={{ padding: '0.48rem 0.8rem', borderRadius: '8px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.74rem', cursor: 'pointer' }}>
                    + Alarma
                  </button>
                </div>
                {alarmas.map((a) => (
                  <div key={a.id} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.42rem 0.6rem', borderRadius: '8px', background: '#1a212e', fontSize: '0.76rem' }}>
                    <span><strong style={{ color: 'var(--accent)' }}>{a.hora}</strong> &mdash; {a.etiqueta}</span>
                    <button type="button" onClick={() => eliminarAlarma(a.id)} style={{ background: 'transparent', border: 'none', color: '#f87171', fontWeight: 700, cursor: 'pointer' }}>X</button>
                  </div>
                ))}
              </div>

              {/* Brillo & Temporizador */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.73rem' }}>
                  <span style={{ fontWeight: 700, color: 'var(--accent)' }}>BRILLO PANTALLA PC</span>
                  <span>{brillo}%</span>
                </div>
                <input type="range" min={10} max={100} value={brillo} onChange={(e) => setBrillo(Number(e.target.value))} onPointerUp={() => enviarAccionHost({ tipo: 'brillo', nivel: brillo })} style={{ width: '100%', accentColor: 'var(--accent)' }} />

                <div style={{ display: 'flex', gap: '0.4rem', alignItems: 'center', flexWrap: 'wrap', marginTop: '4px' }}>
                  <input type="number" min={5} max={360} value={minutosApagado} onChange={(e) => setMinutosApagado(Number(e.target.value))} style={{ width: '70px', padding: '0.45rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.76rem' }} />
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'apagar_timer', minutos: minutosApagado })} style={{ padding: '0.48rem 0.72rem', borderRadius: '8px', background: '#1f2937', border: '1px solid #374151', color: '#f3f4f6', fontSize: '0.72rem', cursor: 'pointer' }}>
                    Apagar en {minutosApagado}m
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'cancelar_apagado' })} style={{ padding: '0.48rem 0.72rem', borderRadius: '8px', background: 'transparent', border: '1px solid #374151', color: '#9ca3af', fontSize: '0.72rem', cursor: 'pointer' }}>
                    Cancelar
                  </button>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.45rem' }}>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'bloquear' })} style={{ padding: '0.58rem', borderRadius: '9px', background: '#1e2636', border: '1px solid #2f3b52', color: '#f3f4f6', fontWeight: 700, fontSize: '0.73rem', cursor: 'pointer' }}>
                    Bloquear PC
                  </button>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'suspender' })} style={{ padding: '0.58rem', borderRadius: '9px', background: 'rgba(239,68,68,0.14)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontWeight: 700, fontSize: '0.73rem', cursor: 'pointer' }}>
                    Suspender PC
                  </button>
                </div>
              </div>

              {/* Wake-on-LAN */}
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', gap: '0.4rem' }}>
                <input type="text" value={macWol} onChange={(e) => setMacWol(e.target.value)} placeholder="MAC PC (ej. AA:BB:CC:DD:EE:FF)" style={{ flex: 1, padding: '0.5rem 0.7rem', borderRadius: '8px', background: '#1b2230', border: '1px solid #2d3748', color: '#f9fafb', fontSize: '0.75rem' }} />
                <button type="button" onClick={() => enviarAccionHost({ tipo: 'energia', modo: 'wol', mac: macWol })} style={{ padding: '0.5rem 0.8rem', borderRadius: '8px', background: '#10b981', border: 'none', color: '#0b0e14', fontWeight: 700, fontSize: '0.73rem', cursor: 'pointer' }}>
                  Encender WOL
                </button>
              </div>
            </>
          )}

          {/* TAB 6: VISTA DE PANTALLA, PROCESOS Y ENVIO DE ARCHIVOS */}
          {tab === 'pantalla' && (
            <>
              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <span style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>VISTA EN VIVO DEL MONITOR</span>
                  <div style={{ display: 'flex', gap: '0.35rem' }}>
                    <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_pantalla', hd: false })} style={{ padding: '0.34rem 0.6rem', borderRadius: '7px', background: '#1f2937', border: '1px solid #374151', color: '#f3f4f6', fontSize: '0.7rem', cursor: 'pointer' }}>
                      Refrescar
                    </button>
                    <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_pantalla', hd: true })} style={{ padding: '0.34rem 0.6rem', borderRadius: '7px', background: 'var(--accent)', border: 'none', color: '#0b0e14', fontSize: '0.7rem', fontWeight: 700, cursor: 'pointer' }}>
                      HD
                    </button>
                  </div>
                </div>
                {pantallaImg ? (
                  <img src={pantallaImg} alt="Monitor PC" style={{ width: '100%', borderRadius: '9px', border: '1px solid #2d3748' }} />
                ) : (
                  <div style={{ padding: '1.1rem', textAlign: 'center', color: '#9ca3af', fontSize: '0.74rem', background: '#0f131c', borderRadius: '9px' }}>
                    Toca &quot;Refrescar&quot; para ver la pantalla de tu PC aqui.
                  </div>
                )}
              </div>

              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.4rem' }}>
                <div style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>TRANSFERIR ARCHIVO AL PC</div>
                <input type="file" onChange={(e) => subirArchivoAlPc(e.target.files?.[0])} style={{ fontSize: '0.74rem', color: '#d1d5db' }} />
                {estadoArchivo && <div style={{ fontSize: '0.7rem', color: '#10b981' }}>{estadoArchivo}</div>}
              </div>

              <div style={{ background: '#141923', padding: '0.8rem', borderRadius: '12px', border: '1px solid #222b3a', display: 'flex', flexDirection: 'column', gap: '0.4rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <span style={{ fontSize: '0.74rem', fontWeight: 700, color: 'var(--accent)' }}>ADMINISTRADOR DE TAREAS (RAM)</span>
                  <button type="button" onClick={() => enviarAccionHost({ tipo: 'solicitar_procesos' })} style={{ padding: '0.32rem 0.6rem', borderRadius: '7px', background: '#1f2937', border: '1px solid #374151', color: '#f3f4f6', fontSize: '0.7rem', cursor: 'pointer' }}>
                    Actualizar
                  </button>
                </div>
                {procesos.map((p) => (
                  <div key={p.pid} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '0.4rem 0.6rem', borderRadius: '8px', background: '#1a212e', fontSize: '0.73rem' }}>
                    <span style={{ color: '#e5e7eb' }}>{p.nombre} ({p.ram_mb} MB)</span>
                    <button type="button" onClick={() => enviarAccionHost({ tipo: 'matar_proceso', pid: p.pid })} style={{ padding: '2px 8px', borderRadius: '6px', background: 'rgba(239,68,68,0.16)', border: '1px solid rgba(239,68,68,0.4)', color: '#f87171', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
                      Cerrar
                    </button>
                  </div>
                ))}
              </div>
            </>
          )}
        </div>
      </div>
    </div>,
    document.body
  );
}