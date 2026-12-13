Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. CORREGIR SALTO DE PANTALLA EN BACKEND (CANAL REMOTO AISLADO DEL CHAT)
# ==============================================================================
$backendMainPath = Join-Path (Get-Location) "backend/app/main.py"
$backendTxt = [System.IO.File]::ReadAllText($backendMainPath, [System.Text.Encoding]::UTF8)

$nuevoWsAislado = @'
REMOTO_CONNECTIONS: List[WebSocket] = []

async def broadcast_remoto(message: Dict[str, Any]):
    for conn in list(REMOTO_CONNECTIONS):
        try:
            await conn.send_json(message)
        except Exception:
            if conn in REMOTO_CONNECTIONS:
                REMOTO_CONNECTIONS.remove(conn)

@app.websocket("/ws/remoto")
async def websocket_remoto(websocket: WebSocket):
    await websocket.accept()
    REMOTO_CONNECTIONS.append(websocket)
    try:
        while True:
            data = await websocket.receive_json()
            t = data.get("tipo", "")

            if t == "accion_host":
                accion = data.get("accion", {})
                await broadcast_remoto({"tipo": "ejecutar_en_host", "accion": accion})
            elif t in ["pantalla_frame", "lista_procesos", "telemetria_pc", "host_online", "lista_archivos", "ventana_activa", "booster_ok"]:
                await broadcast_remoto(data)
            elif t == "walkie_talkie":
                texto = limpiar_texto_seguro(data.get("texto", ""))
                if texto:
                    await manager.broadcast({
                        "tipo": "respuesta",
                        "mensaje": f"[Intercomunicador Movil]: {texto}",
                        "voz": texto
                    })
    except WebSocketDisconnect:
        if websocket in REMOTO_CONNECTIONS:
            REMOTO_CONNECTIONS.remove(websocket)
'@

$backendTxt = [regex]::Replace($backendTxt, '@app\.websocket\("/ws/remoto"\)[\s\S]*$', $nuevoWsAislado)
Save-CleanAsciiUtf8 -RelPath "backend/app/main.py" -Text $backendTxt

# ==============================================================================
# 2. AMPLIAR PUENTE WIN32 (EXPLORADOR ARCHIVOS, GAMING BOOSTER, VENTANAS, APPS)
# ==============================================================================
$bridgePath = Join-Path (Get-Location) "pc_remote_bridge.py"
$bridgeTxt = [System.IO.File]::ReadAllText($bridgePath, [System.Text.Encoding]::UTF8)

$extraBridgeFuncs = @'
def activar_gaming_booster() -> str:
    liberar_memoria_ram()
    # Activar plan de energia Alto Rendimiento en Windows
    subprocess.Popen(["powercfg", "/setactive", "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return "Gaming Booster aplicado: RAM purgada y plan Alto Rendimiento activo."

def listar_archivos_carpeta(carpeta_key: str) -> list:
    base_map = {
        "desktop": Path.home() / "Desktop",
        "downloads": Path.home() / "Downloads",
        "documents": Path.home() / "Documents",
    }
    ruta = base_map.get(carpeta_key, Path.home() / "Downloads")
    items = []
    if ruta.exists():
        for entry in sorted(ruta.iterdir(), key=lambda x: (not x.is_dir(), x.name.lower()))[:25]:
            try:
                tam_kb = round(entry.stat().st_size / 1024, 1) if entry.is_file() else 0
                items.append({
                    "nombre": entry.name,
                    "es_dir": entry.is_dir(),
                    "tam_kb": tam_kb,
                    "ruta": str(entry)
                })
            except Exception:
                continue
    return items

def obtener_ventana_activa() -> str:
    try:
        hwnd = user32.GetForegroundWindow()
        length = user32.GetWindowTextLengthW(hwnd)
        buf = ctypes.create_unicode_buffer(length + 1)
        user32.GetWindowTextW(hwnd, buf, length + 1)
        return buf.value or "Escritorio Windows"
    except Exception:
        return "Windows"
'@

if ($bridgeTxt -notmatch "activar_gaming_booster") {
    $bridgeTxt = $bridgeTxt -replace "(async def ejecutar_accion_host)", ($extraBridgeFuncs + "`n`n`$1")
}

$extraAccionesHost = @'
    elif tipo == "gaming_booster":
        msg_ok = await asyncio.to_thread(activar_gaming_booster)
        datos = await asyncio.to_thread(obtener_telemetria_completa)
        await ws.send(json.dumps({"tipo": "telemetria_pc", **datos}))
        await ws.send(json.dumps({"tipo": "booster_ok", "mensaje": msg_ok}))

    elif tipo == "listar_archivos":
        lista = await asyncio.to_thread(listar_archivos_carpeta, accion.get("carpeta", "downloads"))
        await ws.send(json.dumps({"tipo": "lista_archivos", "archivos": lista}))

    elif tipo == "abrir_archivo_pc":
        ruta = accion.get("ruta", "")
        if ruta and os.path.exists(ruta):
            os.startfile(ruta)

    elif tipo == "lanzar_app":
        app_id = accion.get("app", "")
        comandos = {
            "chrome": ["cmd", "/c", "start", "chrome"],
            "vscode": ["cmd", "/c", "start", "code"],
            "spotify": ["cmd", "/c", "start", "spotify:"],
            "discord": ["cmd", "/c", "start", "discord:"],
            "steam": ["cmd", "/c", "start", "steam://open/main"],
            "calc": ["calc.exe"],
            "explorer": ["explorer.exe"],
            "taskmgr": ["taskmgr.exe"],
        }
        if app_id in comandos:
            subprocess.Popen(comandos[app_id], shell=False)

    elif tipo == "control_ventana":
        modo = accion.get("modo", "")
        if modo == "minimizar_todo":
            pulsar_combinacion(["win", "d"])
        elif modo == "maximizar":
            pulsar_combinacion(["win", "up"])
        elif modo == "cerrar_ventana":
            pulsar_combinacion(["alt", "f4"])
        elif modo == "cambiar_app":
            pulsar_combinacion(["alt", "tab"])
        elif modo == "mover_monitor":
            pulsar_combinacion(["win", "shift", "right"])
        titulo = obtener_ventana_activa()
        await ws.send(json.dumps({"tipo": "ventana_activa", "titulo": titulo}))
'@

if ($bridgeTxt -notmatch 'tipo == "gaming_booster"') {
    $bridgeTxt = $bridgeTxt -replace '(elif tipo == "solicitar_telemetria":)', ($extraAccionesHost + "`n`n    `$1")
}
Save-CleanAsciiUtf8 -RelPath "pc_remote_bridge.py" -Text $bridgeTxt

# ==============================================================================
# 3. PWA MANIFEST + BLOQUEO SCROLL BODY EN MODALES (index.html & hud.css)
# ==============================================================================
$manifestJson = @'
{
  "name": "H.A.R.V.I.S. Control Total",
  "short_name": "HARVIS",
  "start_url": "/",
  "display": "standalone",
  "background_color": "#090d16",
  "theme_color": "#090d16",
  "orientation": "any"
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/public/manifest.json" -Text $manifestJson

$indexHtmlPath = Join-Path (Get-Location) "frontend/index.html"
if (Test-Path $indexHtmlPath) {
    $idxHtml = [System.IO.File]::ReadAllText($indexHtmlPath, [System.Text.Encoding]::UTF8)
    if ($idxHtml -notmatch "manifest.json") {
        $idxHtml = $idxHtml -replace "</head>", "  <link rel=`"manifest`" href=`"/manifest.json`" />`n  <meta name=`"theme-color`" content=`"#090d16`" />`n</head>"
        Save-CleanAsciiUtf8 -RelPath "frontend/index.html" -Text $idxHtml
    }
}

# ==============================================================================
# 4. NUEVO MODULO: SuperCommandHub.tsx (20 MEJORAS: APPS, ARCHIVOS, BOOSTER, PIN, PORTAPAPELES)
# ==============================================================================
$superHubCode = @'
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
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/modals/SuperCommandHub.tsx" -Text $superHubCode

# ==============================================================================
# 5. BLOQUEAR SCROLL DEL FONDO EN SystemMonitorModal.tsx Y INTEGRAR SuperCommandHub EN LeftCorePanel.tsx
# ==============================================================================
$sysModalPath = Join-Path (Get-Location) "frontend/src/components/modals/SystemMonitorModal.tsx"
$sysModalTxt = [System.IO.File]::ReadAllText($sysModalPath, [System.Text.Encoding]::UTF8)

if ($sysModalTxt -notmatch "document\.body\.style\.overflow") {
    $sysModalTxt = $sysModalTxt -replace "(useEffect\(\(\) => \{\s*const checkOrientacion)", "useEffect(() => {`n    if (!abierto) return;`n    const prev = document.body.style.overflow;`n    document.body.style.overflow = 'hidden';`n    return () => { document.body.style.overflow = prev; };`n  }, [abierto]);`n`n  `$1"
    Save-CleanAsciiUtf8 -RelPath "frontend/src/components/modals/SystemMonitorModal.tsx" -Text $sysModalTxt
}

$lcpPath = Join-Path (Get-Location) "frontend/src/components/hud/LeftCorePanel.tsx"
$lcpTxt = [System.IO.File]::ReadAllText($lcpPath, [System.Text.Encoding]::UTF8)

if ($lcpTxt -notmatch "SuperCommandHub") {
    $lcpTxt = $lcpTxt -replace "import \{ SystemMonitorModal \} from '\.\./modals/SystemMonitorModal';", "import { SystemMonitorModal } from '../modals/SystemMonitorModal';`nimport { SuperCommandHub } from '../modals/SuperCommandHub';"
    $lcpTxt = $lcpTxt -replace "const \[monitorPcAbierto, setMonitorPcAbierto\] = useState\(false\);", "const [monitorPcAbierto, setMonitorPcAbierto] = useState(false);`n  const [superHubAbierto, setSuperHubAbierto] = useState(false);"
    $lcpTxt = $lcpTxt -replace "(<SystemMonitorModal abierto=\{monitorPcAbierto\} onClose=\{\(\) => setMonitorPcAbierto\(false\)\} />)", "`$1`n      <button type=`"button`" onClick={() => setSuperHubAbierto(true)} style={{ width: '100%', padding: '0.5rem', background: 'rgba(16, 185, 129, 0.14)', border: '1px solid rgba(16, 185, 129, 0.45)', borderRadius: '10px', color: '#10b981', fontSize: '0.72rem', fontWeight: 700, cursor: 'pointer' }}>Apps, Archivos &amp; Gaming Booster</button>`n      <SuperCommandHub abierto={superHubAbierto} onClose={() => setSuperHubAbierto(false)} />"
    Save-CleanAsciiUtf8 -RelPath "frontend/src/components/hud/LeftCorePanel.tsx" -Text $lcpTxt
}

# ==============================================================================
# 6. APLICAR TODO A CONTENEDORES DOCKER Y REINICIAR PUENTE WIN32
# ==============================================================================
docker cp backend/app/main.py harviesdos_backend:/app/app/main.py
docker cp frontend/public/manifest.json harviesdos_frontend:/app/public/manifest.json
docker cp frontend/index.html harviesdos_frontend:/app/index.html
docker cp frontend/src/components/modals/SuperCommandHub.tsx harviesdos_frontend:/app/src/components/modals/SuperCommandHub.tsx
docker cp frontend/src/components/modals/SystemMonitorModal.tsx harviesdos_frontend:/app/src/components/modals/SystemMonitorModal.tsx
docker cp frontend/src/components/hud/LeftCorePanel.tsx harviesdos_frontend:/app/src/components/hud/LeftCorePanel.tsx

docker compose restart backend frontend

Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*pc_remote_bridge.py*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Process python -ArgumentList "pc_remote_bridge.py"

Write-Host "`nSalto de scroll corregido + 20 Mejoras (Gaming Booster, Explorador Archivos, Lanzador Apps, PIN y PWA) instaladas!" -ForegroundColor Green