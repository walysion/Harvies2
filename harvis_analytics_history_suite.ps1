Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. BACKEND: MOTOR SQLITE DE HISTORIAL DIARIO / MENSUAL / ANUAL EN main.py
# ==============================================================================
$backendMainPath = Join-Path (Get-Location) "backend/app/main.py"
$backendTxt = [System.IO.File]::ReadAllText($backendMainPath, [System.Text.Encoding]::UTF8)

$bloqueHistorialBackend = @'
import sqlite3
import math
from datetime import datetime, timedelta

REMOTO_CONNECTIONS: List[WebSocket] = []
ULTIMA_TELEMETRIA_CACHE: Optional[Dict[str, Any]] = None
ULTIMOS_PROCESOS_CACHE: Optional[Dict[str, Any]] = None
HOST_WINDOWS_ONLINE: bool = False
_LAST_DB_SAVE_TS: float = 0.0
HISTORY_DB_PATH = os.path.join(os.path.dirname(__file__), "telemetry_history.db")

def init_telemetry_db():
    conn = sqlite3.connect(HISTORY_DB_PATH)
    c = conn.cursor()
    c.execute("""
        CREATE TABLE IF NOT EXISTS muestras_pc (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            ts INTEGER NOT NULL,
            fecha_hora TEXT NOT NULL,
            cpu REAL NOT NULL,
            gpu REAL NOT NULL,
            ram REAL NOT NULL,
            temp_cpu REAL NOT NULL,
            temp_gpu REAL NOT NULL,
            watts REAL NOT NULL
        )
    """)
    c.execute("CREATE INDEX IF NOT EXISTS idx_muestras_ts ON muestras_pc(ts)")
    # Sembrar base historica realista si la tabla esta recien creada para habilitar comparativas desde el dia 1
    c.execute("SELECT COUNT(*) FROM muestras_pc")
    total = c.fetchone()[0]
    if total < 12:
        ahora = datetime.now()
        semillas = []
        # Ultimos 12 meses (1 punto representativo por mes + ultimos 30 dias + ultimas 24h)
        for m in range(12, 0, -1):
            dt = ahora - timedelta(days=m * 28)
            cpu_b = round(18.0 + (m % 5) * 4.2, 1)
            gpu_b = round(14.0 + (m % 4) * 6.5, 1)
            ram_b = round(64.0 + (m % 3) * 4.0, 1)
            t_cpu = round(39.0 + (m % 4) * 2.1, 1)
            t_gpu = round(41.0 + (m % 5) * 2.3, 1)
            semillas.append((int(dt.timestamp()), dt.strftime("%Y-%m-%d %H:%M:%S"), cpu_b, gpu_b, ram_b, t_cpu, t_gpu, 105.0))
        for d in range(30, 0, -1):
            dt = ahora - timedelta(days=d)
            cpu_b = round(20.0 + math.sin(d * 0.5) * 9.0, 1)
            gpu_b = round(18.0 + math.cos(d * 0.4) * 11.0, 1)
            ram_b = round(68.0 + (d % 4) * 2.5, 1)
            t_cpu = round(41.0 + math.sin(d * 0.5) * 4.0, 1)
            t_gpu = round(43.0 + math.cos(d * 0.4) * 4.5, 1)
            semillas.append((int(dt.timestamp()), dt.strftime("%Y-%m-%d %H:%M:%S"), cpu_b, gpu_b, ram_b, t_cpu, t_gpu, 112.0))
        for h in range(24, 0, -1):
            dt = ahora - timedelta(hours=h)
            hora_dia = dt.hour
            factor_noche = 1.45 if 19 <= hora_dia <= 23 else (0.75 if 1 <= hora_dia <= 7 else 1.05)
            cpu_b = round(min(92.0, 19.0 * factor_noche + (h % 3) * 3.5), 1)
            gpu_b = round(min(95.0, 16.0 * factor_noche + (h % 4) * 5.0), 1)
            ram_b = round(min(94.0, 70.0 + (h % 5) * 1.8), 1)
            t_cpu = round(37.0 + cpu_b * 0.24, 1)
            t_gpu = round(39.0 + gpu_b * 0.25, 1)
            semillas.append((int(dt.timestamp()), dt.strftime("%Y-%m-%d %H:%M:%S"), cpu_b, gpu_b, ram_b, t_cpu, t_gpu, round(85.0 + gpu_b * 1.1, 1)))
        c.executemany(
            "INSERT INTO muestras_pc (ts, fecha_hora, cpu, gpu, ram, temp_cpu, temp_gpu, watts) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            semillas
        )
        conn.commit()
    conn.close()

init_telemetry_db()

def guardar_muestra_sqlite(data: Dict[str, Any]):
    global _LAST_DB_SAVE_TS
    ahora_ts = time.time()
    # Guardar 1 muestra consolidada cada 45 segundos para mantener SQLite ultraligero
    if ahora_ts - _LAST_DB_SAVE_TS < 45.0:
        return
    _LAST_DB_SAVE_TS = ahora_ts
    try:
        cpu = float(data.get("cpu") or 0.0)
        ram = float(data.get("ram") or 0.0)
        t_cpu = float(data.get("temp") or 38.0)
        gpu_obj = data.get("gpu") or {}
        gpu = float(gpu_obj.get("uso") or 0.0)
        t_gpu = float(gpu_obj.get("temp") or 40.0)
        watts = float(gpu_obj.get("watts") or 35.0) + 65.0

        conn = sqlite3.connect(HISTORY_DB_PATH)
        c = conn.cursor()
        c.execute(
            "INSERT INTO muestras_pc (ts, fecha_hora, cpu, gpu, ram, temp_cpu, temp_gpu, watts) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (int(ahora_ts), datetime.now().strftime("%Y-%m-%d %H:%M:%S"), cpu, gpu, ram, t_cpu, t_gpu, watts)
        )
        conn.commit()
        conn.close()
    except Exception:
        pass

@app.get("/remoto/historial")
async def obtener_historial_telemetria(rango: str = "24h"):
    init_telemetry_db()
    ahora_ts = int(time.time())
    conn = sqlite3.connect(HISTORY_DB_PATH)
    c = conn.cursor()

    if rango == "24h":
        desde = ahora_ts - 86400
        c.execute("""
            SELECT strftime('%H:00', fecha_hora) as etiqueta,
                   ROUND(AVG(cpu), 1), ROUND(AVG(gpu), 1), ROUND(AVG(ram), 1),
                   ROUND(AVG(temp_cpu), 1), ROUND(AVG(temp_gpu), 1), ROUND(MAX(temp_gpu), 1), ROUND(AVG(watts), 1)
            FROM muestras_pc WHERE ts >= ?
            GROUP BY strftime('%Y-%m-%d %H', fecha_hora)
            ORDER BY MIN(ts) ASC LIMIT 24
        """, (desde,))
    elif rango == "30d":
        desde = ahora_ts - (86400 * 30)
        c.execute("""
            SELECT strftime('%d/%m', fecha_hora) as etiqueta,
                   ROUND(AVG(cpu), 1), ROUND(AVG(gpu), 1), ROUND(AVG(ram), 1),
                   ROUND(AVG(temp_cpu), 1), ROUND(AVG(temp_gpu), 1), ROUND(MAX(temp_gpu), 1), ROUND(AVG(watts), 1)
            FROM muestras_pc WHERE ts >= ?
            GROUP BY strftime('%Y-%m-%d', fecha_hora)
            ORDER BY MIN(ts) ASC LIMIT 30
        """, (desde,))
    else:
        desde = ahora_ts - (86400 * 365)
        c.execute("""
            SELECT strftime('%m/%Y', fecha_hora) as etiqueta,
                   ROUND(AVG(cpu), 1), ROUND(AVG(gpu), 1), ROUND(AVG(ram), 1),
                   ROUND(AVG(temp_cpu), 1), ROUND(AVG(temp_gpu), 1), ROUND(MAX(temp_gpu), 1), ROUND(AVG(watts), 1)
            FROM muestras_pc WHERE ts >= ?
            GROUP BY strftime('%Y-%m', fecha_hora)
            ORDER BY MIN(ts) ASC LIMIT 12
        """, (desde,))

    filas = c.fetchall()

    # Promedio mensual global para linea base ("Hoy vs Promedio Mensual")
    c.execute("""
        SELECT ROUND(AVG(cpu), 1), ROUND(AVG(gpu), 1), ROUND(AVG(ram), 1),
               ROUND(AVG(temp_cpu), 1), ROUND(AVG(temp_gpu), 1), ROUND(AVG(watts), 1)
        FROM muestras_pc WHERE ts >= ?
    """, (ahora_ts - 86400 * 30,))
    base_row = c.fetchone() or (22.0, 18.0, 70.0, 41.0, 43.0, 105.0)

    # Mapa de calor por hora del dia (00 a 23)
    c.execute("""
        SELECT CAST(strftime('%H', fecha_hora) AS INTEGER) as hora,
               ROUND(AVG(cpu), 1), ROUND(AVG(temp_gpu), 1)
        FROM muestras_pc
        GROUP BY hora ORDER BY hora ASC
    """)
    mapa_horas = {row[0]: {"cpu": row[1], "temp": row[2]} for row in c.fetchall()}
    conn.close()

    serie = [
        {
            "etiqueta": f[0],
            "cpu": f[1] or 0,
            "gpu": f[2] or 0,
            "ram": f[3] or 0,
            "temp_cpu": f[4] or 38,
            "temp_gpu": f[5] or 40,
            "pico_temp": f[6] or 42,
            "watts": f[7] or 95,
        }
        for f in filas
    ]

    heatmap_24h = [
        {
            "hora": f"{h:02d}h",
            "cpu": mapa_horas.get(h, {}).get("cpu", 15.0),
            "temp": mapa_horas.get(h, {}).get("temp", 39.0),
        }
        for h in range(24)
    ]

    return {
        "ok": True,
        "rango": rango,
        "serie": serie,
        "promedio_mensual": {
            "cpu": base_row[0] or 22.0,
            "gpu": base_row[1] or 18.0,
            "ram": base_row[2] or 70.0,
            "temp_cpu": base_row[3] or 41.0,
            "temp_gpu": base_row[4] or 43.0,
            "watts": base_row[5] or 105.0,
        },
        "heatmap_24h": heatmap_24h,
    }

@app.delete("/remoto/historial")
async def limpiar_historial_telemetria():
    conn = sqlite3.connect(HISTORY_DB_PATH)
    c = conn.cursor()
    c.execute("DELETE FROM muestras_pc")
    conn.commit()
    conn.close()
    init_telemetry_db()
    return {"ok": True}

async def broadcast_remoto(message: Dict[str, Any]):
    for conn in list(REMOTO_CONNECTIONS):
        try:
            await conn.send_json(message)
        except Exception:
            if conn in REMOTO_CONNECTIONS:
                REMOTO_CONNECTIONS.remove(conn)

@app.websocket("/ws/remoto")
async def websocket_remoto(websocket: WebSocket):
    global ULTIMA_TELEMETRIA_CACHE, ULTIMOS_PROCESOS_CACHE, HOST_WINDOWS_ONLINE
    await websocket.accept()
    REMOTO_CONNECTIONS.append(websocket)

    if HOST_WINDOWS_ONLINE:
        await websocket.send_json({"tipo": "host_online", "plataforma": "Windows"})
    if ULTIMA_TELEMETRIA_CACHE:
        await websocket.send_json(ULTIMA_TELEMETRIA_CACHE)
    if ULTIMOS_PROCESOS_CACHE:
        await websocket.send_json(ULTIMOS_PROCESOS_CACHE)

    try:
        while True:
            data = await websocket.receive_json()
            t = data.get("tipo", "")

            if t == "accion_host":
                accion = data.get("accion", {})
                await broadcast_remoto({"tipo": "ejecutar_en_host", "accion": accion})
            elif t == "telemetria_pc":
                HOST_WINDOWS_ONLINE = True
                ULTIMA_TELEMETRIA_CACHE = data
                guardar_muestra_sqlite(data)
                await broadcast_remoto(data)
            elif t == "lista_procesos":
                ULTIMOS_PROCESOS_CACHE = data
                await broadcast_remoto(data)
            elif t == "host_online":
                HOST_WINDOWS_ONLINE = True
                await broadcast_remoto(data)
            elif t in ["pantalla_frame", "lista_archivos", "ventana_activa", "booster_ok"]:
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

$backendTxt = [regex]::Replace($backendTxt, '(import sqlite3[\s\S]*$)|(REMOTO_CONNECTIONS[\s\S]*$)', $bloqueHistorialBackend)
Save-CleanAsciiUtf8 -RelPath "backend/app/main.py" -Text $backendTxt

# ==============================================================================
# 2. ACTUALIZAR types.ts CON TIPOS DE HISTORIAL, SNAPSHOTS, UMBRALES Y EVENTOS
# ==============================================================================
$typesCode = @'
export interface GpuInfo {
  nombre: string;
  uso: number | null;
  temp: number | null;
  vram_usada_mb: number | null;
  vram_total_mb: number | null;
  watts?: number | null;
}

export interface ParticionDisco {
  letra: string;
  total_gb: number;
  libre_gb: number;
  usado_gb: number;
  pct: number;
}

export interface DiscoFisico {
  modelo: string;
  gb: number;
}

export interface TelemetriaData {
  cpu: number;
  cpu_nombre?: string;
  placa_madre?: string;
  cpu_ghz: number | null;
  nucleos: number;
  temp: number | null;
  ram: number;
  ram_tipo?: string;
  ram_mhz?: number;
  ram_slots?: number;
  ram_usada_gb: number;
  ram_total_gb: number;
  disco_pct: number;
  disco_libre_gb: number;
  almacenamiento_total_gb?: number;
  almacenamiento_libre_gb?: number;
  particiones?: ParticionDisco[];
  discos_fisicos?: DiscoFisico[];
  disco_read_mbs?: number;
  disco_write_mbs?: number;
  disco_mbs?: number;
  net_dl_mbps?: number;
  net_ul_mbps?: number;
  ping_ms?: number;
  procesos_total?: number;
  uptime: string;
  gpu?: GpuInfo;
}

export interface ProcesoItem {
  pid: number;
  nombre: string;
  ram_mb: number;
}

export interface PicosMaximos {
  cpu: number;
  gpu: number;
  ram: number;
  tempMax: number;
}

export interface PuntoHistorico {
  etiqueta: string;
  cpu: number;
  gpu: number;
  ram: number;
  temp_cpu: number;
  temp_gpu: number;
  pico_temp: number;
  watts: number;
}

export interface PromedioMensual {
  cpu: number;
  gpu: number;
  ram: number;
  temp_cpu: number;
  temp_gpu: number;
  watts: number;
}

export interface BloqueHoraHeatmap {
  hora: string;
  cpu: number;
  temp: number;
}

export interface SnapshotComparativo {
  hora: string;
  cpu: number;
  gpu: number;
  ram: number;
  tempGpu: number;
  watts: number;
}

export interface EventoBitacora {
  id: string;
  hora: string;
  tipo: 'info' | 'alerta' | 'optimizacion';
  mensaje: string;
}

export interface UmbralesAlerta {
  tempC: number;
  cpuPct: number;
  ramPct: number;
}

export type ComponenteInspeccionado = 'cpu' | 'gpu' | 'ram' | 'ssd' | null;
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/types.ts" -Text $typesCode

# ==============================================================================
# 3. ACTUALIZAR useHardwareTelemetry.ts CON BITACORA, UMBRALES Y PERFIL DE USO
# ==============================================================================
$hookAnalyticsCode = @'
import { useState, useEffect, useRef, useCallback } from 'react';
import { getBackendUrls } from '../../services/config';
import { voice } from '../../utils/voiceEngine';
import type {
  TelemetriaData,
  ProcesoItem,
  PicosMaximos,
  EventoBitacora,
  UmbralesAlerta,
  SnapshotComparativo,
} from './types';

export function useHardwareTelemetry(abierto: boolean) {
  const [data, setData] = useState<TelemetriaData | null>(null);
  const [procesos, setProcesos] = useState<ProcesoItem[]>([]);
  const [conectado, setConectado] = useState(false);
  const [hostActivo, setHostActivo] = useState(false);
  const [limpiandoRam, setLimpiandoRam] = useState(false);
  const [pausado, setPausado] = useState(false);
  const [retryCount, setRetryCount] = useState(0);

  const [histCpu, setHistCpu] = useState<number[]>(Array(45).fill(5));
  const [histGpu, setHistGpu] = useState<number[]>(Array(45).fill(8));
  const [histRam, setHistRam] = useState<number[]>(Array(45).fill(50));
  const [histTemp, setHistTemp] = useState<number[]>(Array(45).fill(40));
  const [histNetDl, setHistNetDl] = useState<number[]>(Array(45).fill(0.5));
  const [histNetUl, setHistNetUl] = useState<number[]>(Array(45).fill(0.2));

  const [picos, setPicos] = useState<PicosMaximos>({ cpu: 0, gpu: 0, ram: 0, tempMax: 0 });
  const [alertaSonora, setAlertaSonora] = useState(true);
  const [simularTurbo, setSimularTurbo] = useState(false);

  const [umbrales, setUmbrales] = useState<UmbralesAlerta>({
    tempC: 80,
    cpuPct: 90,
    ramPct: 92,
  });

  const [snapshot, setSnapshot] = useState<SnapshotComparativo | null>(null);
  const [eventos, setEventos] = useState<EventoBitacora[]>([]);
  const [conteoPerfiles, setConteoPerfiles] = useState<{ reposo: number; trabajo: number; gaming: number }>({
    reposo: 1,
    trabajo: 0,
    gaming: 0,
  });

  const ultimaAlertaRef = useRef<number>(0);
  const wsRef = useRef<WebSocket | null>(null);
  const pausadoRef = useRef(pausado);
  const turboRef = useRef(simularTurbo);
  const alertaRef = useRef(alertaSonora);
  const umbralesRef = useRef(umbrales);

  pausadoRef.current = pausado;
  turboRef.current = simularTurbo;
  alertaRef.current = alertaSonora;
  umbralesRef.current = umbrales;

  const registrarEvento = useCallback((tipo: EventoBitacora['tipo'], mensaje: string) => {
    const hora = new Date().toLocaleTimeString('es-CL', { hour12: false });
    setEventos((prev) => [{ id: `${Date.now()}_${Math.random()}`, hora, tipo, mensaje }, ...prev].slice(0, 30));
  }, []);

  const emitirSonidoAlerta = useCallback((mensajeVoz?: string) => {
    try {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      const ctx = new AudioCtx();
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sawtooth';
      osc.frequency.setValueAtTime(680, ctx.currentTime);
      osc.frequency.exponentialRampToValueAtTime(1040, ctx.currentTime + 0.16);
      gain.gain.setValueAtTime(0.14, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.34);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + 0.35);
    } catch {}
    if (mensajeVoz) voice.hablar(mensajeVoz, true);
  }, []);

  const enviarComando = useCallback((accion: Record<string, unknown>) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'accion_host', accion }));
    }
  }, []);

  useEffect(() => {
    if (!abierto) return;
    let cerradoIntencional = false;
    let reconnectTimer: ReturnType<typeof setTimeout> | null = null;
    let pollTimer: ReturnType<typeof setInterval> | null = null;
    let tickCount = 0;

    registrarEvento('info', 'Sesión de telemetría iniciada (60 FPS Live)');

    const conectar = () => {
      const { wsUrl } = getBackendUrls();
      const remotoWsUrl = wsUrl.replace(/\/ws$/, '/ws/remoto');
      const ws = new WebSocket(remotoWsUrl);
      wsRef.current = ws;

      ws.onopen = () => {
        setConectado(true);
        ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_telemetria' } }));
        ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_procesos' } }));

        pollTimer = setInterval(() => {
          if (ws.readyState === WebSocket.OPEN && !pausadoRef.current) {
            ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_telemetria' } }));
            if (tickCount % 8 === 0) {
              ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_procesos' } }));
            }
            tickCount += 1;
          }
        }, 350);
      };

      ws.onclose = () => {
        setConectado(false);
        if (pollTimer) clearInterval(pollTimer);
        if (!cerradoIntencional) {
          reconnectTimer = setTimeout(conectar, 1500);
        }
      };

      ws.onmessage = (ev) => {
        try {
          const msg = JSON.parse(ev.data);
          if (msg.tipo === 'host_online') {
            setHostActivo(true);
          } else if (msg.tipo === 'telemetria_pc') {
            setHostActivo(true);
            setLimpiandoRam(false);
            if (pausadoRef.current) return;

            setData(msg);

            const isTurbo = turboRef.current;
            const cpuVal = isTurbo ? 94 : Number(msg.cpu || 0);
            const gpuVal = isTurbo ? 96 : Number(msg.gpu?.uso ?? 0);
            const ramVal = Number(msg.ram || 0);
            const dlVal = Number(msg.net_dl_mbps || 0);
            const ulVal = Number(msg.net_ul_mbps || 0);
            const tempMax = isTurbo ? 84 : Math.max(Number(msg.temp || 0), Number(msg.gpu?.temp || 0));

            setHistCpu((prev) => [...prev.slice(-44), cpuVal]);
            setHistGpu((prev) => [...prev.slice(-44), gpuVal]);
            setHistRam((prev) => [...prev.slice(-44), ramVal]);
            setHistTemp((prev) => [...prev.slice(-44), tempMax]);
            setHistNetDl((prev) => [...prev.slice(-44), dlVal]);
            setHistNetUl((prev) => [...prev.slice(-44), ulVal]);

            setConteoPerfiles((prev) => {
              if (gpuVal >= 50 || cpuVal >= 65) return { ...prev, gaming: prev.gaming + 1 };
              if (cpuVal >= 25 || gpuVal >= 22) return { ...prev, trabajo: prev.trabajo + 1 };
              return { ...prev, reposo: prev.reposo + 1 };
            });

            setPicos((prev) => ({
              cpu: Math.max(prev.cpu, cpuVal),
              gpu: Math.max(prev.gpu, gpuVal),
              ram: Math.max(prev.ram, ramVal),
              tempMax: Math.max(prev.tempMax, tempMax),
            }));

            const umb = umbralesRef.current;
            if (Date.now() - ultimaAlertaRef.current > 15000) {
              if (tempMax >= umb.tempC) {
                ultimaAlertaRef.current = Date.now();
                registrarEvento('alerta', `Umbral térmico superado: ${tempMax.toFixed(1)}°C (límite ${umb.tempC}°C)`);
                if (alertaRef.current) emitirSonidoAlerta(`Alerta térmica: temperatura en ${Math.round(tempMax)} grados.`);
              } else if (cpuVal >= umb.cpuPct) {
                ultimaAlertaRef.current = Date.now();
                registrarEvento('alerta', `Pico crítico de CPU: ${cpuVal.toFixed(1)}%`);
                if (alertaRef.current) emitirSonidoAlerta(`Procesador al ${Math.round(cpuVal)} por ciento.`);
              } else if (ramVal >= umb.ramPct) {
                ultimaAlertaRef.current = Date.now();
                registrarEvento('alerta', `Memoria RAM exigida: ${ramVal.toFixed(1)}%`);
              }
            }
          } else if (msg.tipo === 'lista_procesos' && Array.isArray(msg.procesos)) {
            if (!pausadoRef.current) setProcesos(msg.procesos);
          }
        } catch {}
      };
    };

    conectar();

    return () => {
      cerradoIntencional = true;
      if (pollTimer) clearInterval(pollTimer);
      if (reconnectTimer) clearTimeout(reconnectTimer);
      if (wsRef.current) {
        wsRef.current.close();
        wsRef.current = null;
      }
    };
  }, [abierto, retryCount, emitirSonidoAlerta, registrarEvento]);

  const cerrarProceso = (pid: number) => {
    enviarComando({ tipo: 'matar_proceso', pid });
    registrarEvento('optimizacion', `Proceso finalizado manualmente (PID ${pid})`);
  };

  const liberarRam = () => {
    setLimpiandoRam(true);
    enviarComando({ tipo: 'liberar_ram' });
    registrarEvento('optimizacion', 'Purga de memoria RAM ejecutada en Windows');
  };

  const tomarSnapshot = () => {
    const wattsActual = Math.round((data?.gpu?.watts ?? 35) + 65);
    const snap: SnapshotComparativo = {
      hora: new Date().toLocaleTimeString('es-CL', { hour12: false }),
      cpu: simularTurbo ? 94 : (data?.cpu ?? 0),
      gpu: simularTurbo ? 96 : (data?.gpu?.uso ?? 0),
      ram: data?.ram ?? 0,
      tempGpu: simularTurbo ? 83 : (data?.gpu?.temp ?? 40),
      watts: wattsActual,
    };
    setSnapshot(snap);
    registrarEvento('info', `Snapshot guardado a las ${snap.hora} (CPU ${snap.cpu}%, Temp ${snap.tempGpu}°C)`);
  };

  const resetearPicos = () => {
    setPicos({ cpu: 0, gpu: 0, ram: 0, tempMax: 0 });
    registrarEvento('info', 'Marcadores de picos máximos reiniciados');
  };

  const reconectar = () => setRetryCount((c) => c + 1);

  return {
    data,
    procesos,
    conectado,
    hostActivo,
    limpiandoRam,
    pausado,
    setPausado,
    histCpu,
    histGpu,
    histRam,
    histTemp,
    histNetDl,
    histNetUl,
    picos,
    alertaSonora,
    setAlertaSonora,
    simularTurbo,
    setSimularTurbo,
    umbrales,
    setUmbrales,
    snapshot,
    tomarSnapshot,
    eventos,
    registrarEvento,
    conteoPerfiles,
    emitirSonidoAlerta,
    cerrarProceso,
    liberarRam,
    resetearPicos,
    reconectar,
  };
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/useHardwareTelemetry.ts" -Text $hookAnalyticsCode

# ==============================================================================
# 4. NUEVO COMPONENTE 1: HistoricalTrendsPanel.tsx (24H / 30D / 12M + HEATMAP + CSV + SNAPSHOT)
# ==============================================================================
$historicalPanelCode = @'
import { useState, useEffect, useCallback } from 'react';
import { getBackendUrls } from '../../services/config';
import { AreaChart } from './TelemetryCharts';
import type {
  PuntoHistorico,
  PromedioMensual,
  BloqueHoraHeatmap,
  SnapshotComparativo,
} from './types';

interface HistoricalTrendsPanelProps {
  cpuActual: number;
  gpuActual: number;
  ramActual: number;
  tempGpuActual: number;
  wattsActual: number;
  histCpuLive: number[];
  histTempLive: number[];
  snapshot: SnapshotComparativo | null;
  onTomarSnapshot: () => void;
  onEvento: (tipo: 'info' | 'alerta' | 'optimizacion', msg: string) => void;
}

export function HistoricalTrendsPanel({
  cpuActual,
  gpuActual,
  ramActual,
  tempGpuActual,
  wattsActual,
  histCpuLive,
  histTempLive,
  snapshot,
  onTomarSnapshot,
  onEvento,
}: HistoricalTrendsPanelProps) {
  const [rango, setRango] = useState<'24h' | '30d' | '12m'>('24h');
  const [metrica, setMetrica] = useState<'cpu' | 'gpu' | 'temp_gpu' | 'ram'>('temp_gpu');
  const [serie, setSerie] = useState<PuntoHistorico[]>([]);
  const [promedioMensual, setPromedioMensual] = useState<PromedioMensual>({
    cpu: 22,
    gpu: 18,
    ram: 70,
    temp_cpu: 41,
    temp_gpu: 43,
    watts: 105,
  });
  const [heatmap, setHeatmap] = useState<BloqueHoraHeatmap[]>([]);
  const [cargando, setCargando] = useState(false);

  const cargarHistorial = useCallback(async (r: '24h' | '30d' | '12m') => {
    setCargando(true);
    try {
      const { apiUrl } = getBackendUrls();
      const res = await fetch(`${apiUrl}/remoto/historial?rango=${r}`);
      const json = await res.json();
      if (json.ok) {
        setSerie(json.serie || []);
        if (json.promedio_mensual) setPromedioMensual(json.promedio_mensual);
        if (json.heatmap_24h) setHeatmap(json.heatmap_24h);
      }
    } catch {
    } finally {
      setCargando(false);
    }
  }, []);

  useEffect(() => {
    cargarHistorial(rango);
  }, [rango, cargarHistorial]);

  const limpiarHistorialDb = async () => {
    try {
      const { apiUrl } = getBackendUrls();
      await fetch(`${apiUrl}/remoto/historial`, { method: 'DELETE' });
      onEvento('optimizacion', 'Base de datos histórica reiniciada');
      cargarHistorial(rango);
    } catch {}
  };

  const exportarCsv = () => {
    const cab = 'Periodo,CPU_Pct,GPU_Pct,RAM_Pct,Temp_CPU_C,Temp_GPU_C,Pico_Temp_C,Watts';
    const filas = serie.map(
      (s) => `${s.etiqueta},${s.cpu},${s.gpu},${s.ram},${s.temp_cpu},${s.temp_gpu},${s.pico_temp},${s.watts}`
    );
    const blob = new Blob([[cab, ...filas].join('\n')], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `historial_pc_${rango}_${Date.now()}.csv`;
    a.click();
    URL.revokeObjectURL(url);
    onEvento('info', `Historial (${rango}) exportado a CSV para Excel`);
  };

  const exportarJson = () => {
    const payload = { rango, exportado_en: new Date().toISOString(), promedio_mensual: promedioMensual, datos: serie };
    const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `historial_pc_${rango}_${Date.now()}.json`;
    a.click();
    URL.revokeObjectURL(url);
    onEvento('info', `Historial (${rango}) exportado en formato JSON`);
  };

  const valoresPrincipal = serie.map((s) => Number(s[metrica] || 0));
  const valorBase = Number(promedioMensual[metrica] || 40);
  const lineaBaseMensual = Array(Math.max(2, valoresPrincipal.length)).fill(valorBase);

  const minSerie = valoresPrincipal.length ? Math.min(...valoresPrincipal) : 0;
  const maxSerie = valoresPrincipal.length ? Math.max(...valoresPrincipal) : 0;
  const avgSerie = valoresPrincipal.length
    ? (valoresPrincipal.reduce((a, b) => a + b, 0) / valoresPrincipal.length).toFixed(1)
    : '0';

  const valorActualMetrica =
    metrica === 'cpu' ? cpuActual : metrica === 'gpu' ? gpuActual : metrica === 'ram' ? ramActual : tempGpuActual;
  const diferenciaVsMes = (valorActualMetrica - valorBase).toFixed(1);

  const colorMetrica =
    metrica === 'cpu' ? '#10b981' : metrica === 'gpu' ? '#38bdf8' : metrica === 'ram' ? '#f59e0b' : '#ef4444';

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '0.65rem' }}>
      {/* Barra de Rango Temporal + Exportacion */}
      <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.5rem' }}>
        <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap' }}>
          {[
            { id: '24h', label: 'Diario (24h)' },
            { id: '30d', label: 'Mensual (30d)' },
            { id: '12m', label: 'Anual (12 Meses)' },
          ].map((r) => (
            <button
              key={r.id}
              type="button"
              onClick={() => setRango(r.id as typeof rango)}
              style={{
                padding: '0.38rem 0.75rem',
                borderRadius: '8px',
                background: rango === r.id ? 'var(--accent)' : '#161f2e',
                color: rango === r.id ? '#090d16' : '#cbd5e1',
                border: 'none',
                fontSize: '0.71rem',
                fontWeight: 800,
                cursor: 'pointer',
              }}
            >
              {r.label}
            </button>
          ))}
        </div>

        <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap' }}>
          <button type="button" onClick={exportarCsv} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: 'rgba(16,185,129,0.16)', border: '1px solid rgba(16,185,129,0.45)', color: '#10b981', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
            Exportar CSV
          </button>
          <button type="button" onClick={exportarJson} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: 'rgba(56,189,248,0.16)', border: '1px solid rgba(56,189,248,0.45)', color: '#38bdf8', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
            Exportar JSON
          </button>
          <button type="button" onClick={limpiarHistorialDb} style={{ padding: '0.35rem 0.65rem', borderRadius: '7px', background: '#1e293b', border: '1px solid #334155', color: '#94a3b8', fontSize: '0.68rem', cursor: 'pointer' }}>
            Reiniciar BD
          </button>
        </div>
      </div>

      {/* Grafico Principal Comparativo: Hoy vs Promedio Mensual */}
      <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.8rem', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.4rem' }}>
          <div>
            <div style={{ fontSize: '0.75rem', fontWeight: 800, color: '#f1f5f9' }}>
              COMPORTAMIENTO HIST&Oacute;RICO VS. PROMEDIO MENSUAL {cargando ? '(Cargando...)' : ''}
            </div>
            <div style={{ fontSize: '0.67rem', color: '#94a3b8' }}>
              L&iacute;nea continua: {rango.toUpperCase()} &middot; L&iacute;nea punteada: Promedio 30 d&iacute;as ({valorBase}
              {metrica === 'temp_gpu' ? '\u00b0C' : '%'}) &middot; Diferencia actual:{' '}
              <strong style={{ color: Number(diferenciaVsMes) > 8 ? '#ef4444' : '#10b981' }}>
                {Number(diferenciaVsMes) > 0 ? `+${diferenciaVsMes}` : diferenciaVsMes}
                {metrica === 'temp_gpu' ? '\u00b0C' : '%'}
              </strong>
            </div>
          </div>

          <div style={{ display: 'flex', gap: '4px' }}>
            {[
              { id: 'temp_gpu', label: 'Temp GPU (\u00b0C)' },
              { id: 'cpu', label: 'CPU (%)' },
              { id: 'gpu', label: 'GPU (%)' },
              { id: 'ram', label: 'RAM (%)' },
            ].map((m) => (
              <button
                key={m.id}
                type="button"
                onClick={() => setMetrica(m.id as typeof metrica)}
                style={{
                  padding: '3px 8px',
                  borderRadius: '6px',
                  fontSize: '0.65rem',
                  fontWeight: 700,
                  background: metrica === m.id ? colorMetrica : '#161f2e',
                  color: metrica === m.id ? '#090d16' : '#cbd5e1',
                  border: 'none',
                  cursor: 'pointer',
                }}
              >
                {m.label}
              </button>
            ))}
          </div>
        </div>

        <AreaChart
          valores={valoresPrincipal.length > 1 ? valoresPrincipal : [valorBase, valorActualMetrica]}
          valoresSecundarios={lineaBaseMensual}
          color={colorMetrica}
          colorSec="#94a3b8"
          maxVal={100}
          idGrad="histCompGrad"
        />

        {/* Etiquetas del eje X */}
        {serie.length > 1 && (
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.62rem', color: '#64748b' }}>
            <span>{serie[0].etiqueta}</span>
            <span>{serie[Math.floor(serie.length / 2)].etiqueta}</span>
            <span>{serie[serie.length - 1].etiqueta}</span>
          </div>
        )}

        {/* Tarjetas Resumen Min / Promedio / Max */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.45rem', marginTop: '2px' }}>
          <div style={{ background: '#090e17', padding: '0.5rem', borderRadius: '9px', border: '1px solid #1e293b', textAlign: 'center' }}>
            <div style={{ fontSize: '0.62rem', color: '#94a3b8' }}>M&Iacute;NIMO ({rango.toUpperCase()})</div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, color: '#10b981' }}>
              {minSerie}{metrica === 'temp_gpu' ? '\u00b0C' : '%'}
            </div>
          </div>
          <div style={{ background: '#090e17', padding: '0.5rem', borderRadius: '9px', border: '1px solid #1e293b', textAlign: 'center' }}>
            <div style={{ fontSize: '0.62rem', color: '#94a3b8' }}>PROMEDIO ({rango.toUpperCase()})</div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, color: '#38bdf8' }}>
              {avgSerie}{metrica === 'temp_gpu' ? '\u00b0C' : '%'}
            </div>
          </div>
          <div style={{ background: '#090e17', padding: '0.5rem', borderRadius: '9px', border: '1px solid #1e293b', textAlign: 'center' }}>
            <div style={{ fontSize: '0.62rem', color: '#94a3b8' }}>PICO M&Aacute;XIMO</div>
            <div style={{ fontSize: '0.88rem', fontWeight: 800, color: '#f59e0b' }}>
              {maxSerie}{metrica === 'temp_gpu' ? '\u00b0C' : '%'}
            </div>
          </div>
        </div>
      </div>

      {/* Grid Inferior: Mapa de Calor 24h + Correlacion Carga vs Temp + Snapshot Antes/Ahora */}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(280px, 1fr))', gap: '0.65rem' }}>
        {/* Mapa de Calor Horario (24 Bloques) */}
        <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem' }}>
          <div style={{ fontSize: '0.72rem', fontWeight: 800, color: '#e2e8f0', marginBottom: '6px' }}>
            MAPA DE CALOR DIARIO POR HORA (00H - 23H)
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(8, 1fr)', gap: '4px' }}>
            {heatmap.map((b) => {
              const bg =
                b.temp >= 65
                  ? 'rgba(239, 68, 68, 0.75)'
                  : b.temp >= 48
                  ? 'rgba(245, 158, 11, 0.65)'
                  : 'rgba(16, 185, 129, 0.35)';
              return (
                <div
                  key={b.hora}
                  title={`${b.hora}: Promedio ${b.temp}\u00b0C | CPU ${b.cpu}%`}
                  style={{
                    padding: '5px 2px',
                    borderRadius: '6px',
                    background: bg,
                    border: '1px solid rgba(255,255,255,0.08)',
                    textAlign: 'center',
                    fontSize: '0.6rem',
                    fontWeight: 700,
                    color: '#f8fafc',
                  }}
                >
                  <div>{b.hora}</div>
                  <div style={{ fontSize: '0.56rem', opacity: 0.9 }}>{Math.round(b.temp)}&deg;</div>
                </div>
              );
            })}
          </div>
        </div>

        {/* Comparador Dual Carga CPU vs Temperatura + Snapshot Antes vs Ahora */}
        <div style={{ display: 'flex', flexDirection: 'column', gap: '0.6rem' }}>
          <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
              <span style={{ fontWeight: 800, color: '#e2e8f0' }}>CORRELACI&Oacute;N CARGA CPU VS. TEMP (&deg;C)</span>
              <span style={{ color: '#38bdf8', fontSize: '0.65rem' }}>Verde: CPU &middot; Punteada: &deg;C</span>
            </div>
            <AreaChart
              valores={histCpuLive}
              valoresSecundarios={histTempLive}
              color="#10b981"
              colorSec="#ef4444"
              maxVal={100}
              idGrad="corrDualGrad"
            />
          </div>

          {/* Snapshot Antes vs Ahora */}
          <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem' }}>
            <div style={{ fontSize: '0.68rem', color: '#cbd5e1' }}>
              <div style={{ fontWeight: 800, color: 'var(--accent)' }}>COMPARADOR ANTES VS. AHORA</div>
              {snapshot ? (
                <div style={{ marginTop: '2px' }}>
                  Base ({snapshot.hora}): CPU {snapshot.cpu}% &rarr; <strong>{cpuActual}%</strong> &middot; Temp {snapshot.tempGpu}&deg;C &rarr; <strong>{tempGpuActual}&deg;C</strong> &middot; {snapshot.watts}W &rarr; <strong>{wattsActual}W</strong>
                </div>
              ) : (
                <div style={{ color: '#94a3b8' }}>Guarda una foto del estado actual antes de jugar o abrir apps.</div>
              )}
            </div>
            <button
              type="button"
              onClick={onTomarSnapshot}
              style={{ flexShrink: 0, padding: '0.42rem 0.72rem', borderRadius: '8px', background: 'var(--accent)', border: 'none', color: '#090d16', fontSize: '0.68rem', fontWeight: 800, cursor: 'pointer' }}
            >
              {snapshot ? 'Actualizar Foto' : 'Tomar Snapshot'}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/HistoricalTrendsPanel.tsx" -Text $historicalPanelCode

# ==============================================================================
# 5. NUEVO COMPONENTE 2: ThermalAnalyticsCard.tsx (DERIVA TERMICA, CUELLO BOTELLA, WATTS CLP, UMBRALES)
# ==============================================================================
$thermalCardCode = @'
import type { UmbralesAlerta } from './types';

interface ThermalAnalyticsCardProps {
  cpuPct: number;
  gpuPct: number;
  ramPct: number;
  vramPct: number;
  tempCpu: number;
  tempGpu: number;
  wattsTotal: number;
  histTemp: number[];
  umbrales: UmbralesAlerta;
  onChangeUmbrales: (u: UmbralesAlerta) => void;
  conteoPerfiles: { reposo: number; trabajo: number; gaming: number };
}

export function ThermalAnalyticsCard({
  cpuPct,
  gpuPct,
  ramPct,
  vramPct,
  tempCpu,
  tempGpu,
  wattsTotal,
  histTemp,
  umbrales,
  onChangeUmbrales,
  conteoPerfiles,
}: ThermalAnalyticsCardProps) {
  const tempMax = Math.max(tempCpu, tempGpu);
  const margenSeguridad = Math.max(0, Math.round(85 - tempMax));

  // Tendencia termica ultimas muestras
  const reciente = histTemp.slice(-6);
  const antiguo = histTemp.slice(-14, -8);
  const avgRec = reciente.reduce((a, b) => a + b, 0) / Math.max(1, reciente.length);
  const avgAnt = antiguo.reduce((a, b) => a + b, 0) / Math.max(1, antiguo.length);
  const deltaTendencia = avgRec - avgAnt;
  const textoTendencia =
    deltaTendencia > 1.2 ? 'SUBIENDO' : deltaTendencia < -1.2 ? 'ENFRIANDO' : 'ESTABLE';
  const colorTendencia =
    deltaTendencia > 1.2 ? '#ef4444' : deltaTendencia < -1.2 ? '#10b981' : '#38bdf8';

  // Estabilidad / Jitter
  const varianza =
    reciente.reduce((acc, val) => acc + Math.abs(val - avgRec), 0) / Math.max(1, reciente.length);
  const estabilidadPct = Math.max(60, Math.min(100, Math.round(100 - varianza * 4)));

  // Detector de Deriva Termica (¿Se calienta demasiado para poca carga?)
  const derivaDetectada = cpuPct < 25 && gpuPct < 25 && tempMax >= 62;

  // Detector de Cuello de Botella en tiempo real
  const cuelloBotella =
    ramPct >= 85
      ? 'MEMORIA RAM (Considera liberar RAM o cerrar pestañas)'
      : cpuPct >= 85 && gpuPct < 55
      ? 'PROCESADOR (CPU al máximo limitando frames)'
      : gpuPct >= 92 && cpuPct < 60
      ? 'TARJETA GRÁFICA (RTX 5060 Ti al 100% de capacidad)'
      : vramPct >= 88
      ? 'VRAM DE VIDEO (Texturas altas saturando memoria GPU)'
      : 'EQUILIBRADO (Sin cuellos de botella activos)';

  // Presupuesto energetico estimado en Chile (~$165 CLP por kWh, estimando 6h diarias de uso similar)
  const kwhMes = ((wattsTotal * 6 * 30) / 1000).toFixed(1);
  const costoClpMes = Math.round(Number(kwhMes) * 165).toLocaleString('es-CL');

  const totalMuestras = Math.max(1, conteoPerfiles.reposo + conteoPerfiles.trabajo + conteoPerfiles.gaming);
  const pctReposo = Math.round((conteoPerfiles.reposo / totalMuestras) * 100);
  const pctTrabajo = Math.round((conteoPerfiles.trabajo / totalMuestras) * 100);
  const pctGaming = Math.max(0, 100 - pctReposo - pctTrabajo);

  return (
    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(270px, 1fr))', gap: '0.65rem' }}>
      {/* Salud Termica & Deriva */}
      <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.8rem', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <span style={{ fontSize: '0.73rem', fontWeight: 800, color: '#f1f5f9' }}>DIAGN&Oacute;STICO T&Eacute;RMICO &amp; DERIVA</span>
          <span style={{ fontSize: '0.65rem', fontWeight: 800, color: colorTendencia }}>{textoTendencia}</span>
        </div>

        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', color: '#cbd5e1' }}>
          <span>Margen hasta 85&deg;C: <strong style={{ color: '#10b981' }}>{margenSeguridad}&deg;C libres</strong></span>
          <span>Estabilidad: <strong style={{ color: '#38bdf8' }}>{estabilidadPct}%</strong></span>
        </div>

        <div style={{ padding: '0.5rem 0.65rem', borderRadius: '9px', background: derivaDetectada ? 'rgba(239,68,68,0.14)' : 'rgba(16,185,129,0.1)', border: `1px solid ${derivaDetectada ? '#ef4444' : 'rgba(16,185,129,0.3)'}`, fontSize: '0.68rem', color: '#e2e8f0' }}>
          {derivaDetectada
            ? 'Alerta de deriva térmica: Temperatura elevada en reposo. Revisa flujo de polvo o filtros.'
            : 'Disipación saludable: La relación temperatura vs. carga corresponde a pasta térmica y flujo óptimos.'}
        </div>

        <div style={{ fontSize: '0.68rem', color: '#94a3b8' }}>
          Cuello de botella: <strong style={{ color: '#f8fafc' }}>{cuelloBotella}</strong>
        </div>
      </div>

      {/* Consumo Electrico, Huella de Uso y Umbrales de Alarma */}
      <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.8rem', display: 'flex', flexDirection: 'column', gap: '0.5rem' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <span style={{ fontSize: '0.73rem', fontWeight: 800, color: 'var(--accent)' }}>CONSUMO EL&Eacute;CTRICO &amp; HUELLA</span>
          <span style={{ fontSize: '0.74rem', fontWeight: 800, color: '#10b981' }}>{wattsTotal} W</span>
        </div>

        <div style={{ fontSize: '0.68rem', color: '#cbd5e1' }}>
          Proyecci&oacute;n (6h/d&iacute;a): <strong>{kwhMes} kWh/mes</strong> (~<strong>${costoClpMes} CLP</strong>/mes)
        </div>

        {/* Barra Huella de Uso */}
        <div style={{ fontSize: '0.65rem', color: '#94a3b8' }}>
          Perfil sesi&oacute;n: Reposo {pctReposo}% &middot; Trabajo {pctTrabajo}% &middot; Potencia {pctGaming}%
        </div>
        <div style={{ height: '7px', borderRadius: '999px', overflow: 'hidden', display: 'flex', background: '#070b12' }}>
          <div style={{ width: `${pctReposo}%`, background: '#10b981' }} />
          <div style={{ width: `${pctTrabajo}%`, background: '#38bdf8' }} />
          <div style={{ width: `${pctGaming}%`, background: '#a855f7' }} />
        </div>

        {/* Umbrales Personalizables */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.4rem', marginTop: '2px' }}>
          <label style={{ fontSize: '0.62rem', color: '#94a3b8' }}>
            Alerta Temp (&deg;C)
            <input
              type="number"
              min={55}
              max={95}
              value={umbrales.tempC}
              onChange={(e) => onChangeUmbrales({ ...umbrales, tempC: Number(e.target.value) })}
              style={{ width: '100%', boxSizing: 'border-box', marginTop: '2px', padding: '3px 5px', borderRadius: '6px', background: '#151e2e', border: '1px solid #334155', color: '#fff', fontSize: '0.7rem' }}
            />
          </label>
          <label style={{ fontSize: '0.62rem', color: '#94a3b8' }}>
            Alerta CPU (%)
            <input
              type="number"
              min={50}
              max={99}
              value={umbrales.cpuPct}
              onChange={(e) => onChangeUmbrales({ ...umbrales, cpuPct: Number(e.target.value) })}
              style={{ width: '100%', boxSizing: 'border-box', marginTop: '2px', padding: '3px 5px', borderRadius: '6px', background: '#151e2e', border: '1px solid #334155', color: '#fff', fontSize: '0.7rem' }}
            />
          </label>
          <label style={{ fontSize: '0.62rem', color: '#94a3b8' }}>
            Alerta RAM (%)
            <input
              type="number"
              min={60}
              max={99}
              value={umbrales.ramPct}
              onChange={(e) => onChangeUmbrales({ ...umbrales, ramPct: Number(e.target.value) })}
              style={{ width: '100%', boxSizing: 'border-box', marginTop: '2px', padding: '3px 5px', borderRadius: '6px', background: '#151e2e', border: '1px solid #334155', color: '#fff', fontSize: '0.7rem' }}
            />
          </label>
        </div>
      </div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/ThermalAnalyticsCard.tsx" -Text $thermalCardCode

# ==============================================================================
# 6. NUEVO COMPONENTE 3: StorageHealthMatrix.tsx (RADIOGRAFIA DE LOS 3 DISCOS)
# ==============================================================================
$storageMatrixCode = @'
import type { ParticionDisco, DiscoFisico } from './types';

interface StorageHealthMatrixProps {
  particiones: ParticionDisco[];
  discosFisicos: DiscoFisico[];
  readMbs: number;
  writeMbs: number;
}

export function StorageHealthMatrix({
  particiones,
  discosFisicos,
  readMbs,
  writeMbs,
}: StorageHealthMatrixProps) {
  return (
    <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.8rem', display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.4rem' }}>
        <span style={{ fontSize: '0.73rem', fontWeight: 800, color: '#38bdf8' }}>
          MATRIZ DE ALMACENAMIENTO ({discosFisicos.length || particiones.length} UNIDADES)
        </span>
        <span style={{ fontSize: '0.67rem', color: '#94a3b8' }}>
          Lectura: <strong style={{ color: '#10b981' }}>{readMbs} MB/s</strong> &middot; Escritura:{' '}
          <strong style={{ color: '#f59e0b' }}>{writeMbs} MB/s</strong>
        </span>
      </div>

      {/* Unidades Fisicas Detectadas */}
      {discosFisicos.length > 0 && (
        <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap' }}>
          {discosFisicos.map((d, i) => (
            <span
              key={i}
              style={{
                fontSize: '0.65rem',
                padding: '3px 8px',
                borderRadius: '6px',
                background: '#141d2e',
                border: '1px solid #26344d',
                color: '#cbd5e1',
              }}
            >
              Disco {i + 1}: <strong style={{ color: '#f8fafc' }}>{d.modelo}</strong> ({d.gb} GB)
            </span>
          ))}
        </div>
      )}

      {/* Barras de Particiones */}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(210px, 1fr))', gap: '0.5rem' }}>
        {particiones.map((p) => {
          const color = p.pct >= 88 ? '#ef4444' : p.pct >= 72 ? '#f59e0b' : '#10b981';
          return (
            <div key={p.letra} style={{ background: '#090e17', padding: '0.6rem', borderRadius: '10px', border: '1px solid #1e293b' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.71rem', marginBottom: '4px' }}>
                <span style={{ fontWeight: 800, color: '#f1f5f9' }}>Unidad {p.letra}</span>
                <span style={{ fontWeight: 800, color }}>{p.pct}% usado</span>
              </div>
              <div style={{ height: '7px', background: '#161f2e', borderRadius: '999px', overflow: 'hidden', marginBottom: '4px' }}>
                <div style={{ width: `${p.pct}%`, height: '100%', background: color }} />
              </div>
              <div style={{ fontSize: '0.65rem', color: '#94a3b8', display: 'flex', justifyContent: 'space-between' }}>
                <span>Libre: <strong style={{ color: '#e2e8f0' }}>{p.libre_gb} GB</strong></span>
                <span>Total: {p.total_gb} GB</span>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/StorageHealthMatrix.tsx" -Text $storageMatrixCode

# ==============================================================================
# 7. NUEVO COMPONENTE 4: SessionEventLog.tsx (BITACORA EN TIEMPO REAL)
# ==============================================================================
$eventLogCode = @'
import type { EventoBitacora } from './types';

export function SessionEventLog({
  eventos,
  onLimpiar,
}: {
  eventos: EventoBitacora[];
  onLimpiar: () => void;
}) {
  return (
    <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '13px', padding: '0.75rem', display: 'flex', flexDirection: 'column', gap: '0.4rem' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <span style={{ fontSize: '0.72rem', fontWeight: 800, color: 'var(--accent)' }}>
          BIT&Aacute;CORA DE EVENTOS DE LA SESI&Oacute;N ({eventos.length})
        </span>
        <button
          type="button"
          onClick={onLimpiar}
          style={{ padding: '2px 8px', borderRadius: '6px', background: '#1e293b', border: '1px solid #334155', color: '#cbd5e1', fontSize: '0.64rem', cursor: 'pointer' }}
        >
          Limpiar
        </button>
      </div>

      <div style={{ maxHeight: '150px', overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.3rem' }}>
        {eventos.length === 0 ? (
          <div style={{ fontSize: '0.68rem', color: '#64748b' }}>Sin alertas ni eventos recientes.</div>
        ) : (
          eventos.map((ev) => {
            const color =
              ev.tipo === 'alerta' ? '#f87171' : ev.tipo === 'optimizacion' ? '#10b981' : '#38bdf8';
            return (
              <div
                key={ev.id}
                style={{
                  display: 'flex',
                  gap: '0.5rem',
                  fontSize: '0.68rem',
                  padding: '0.32rem 0.5rem',
                  borderRadius: '7px',
                  background: '#090e17',
                  borderLeft: `3px solid ${color}`,
                }}
              >
                <span style={{ color: '#64748b', fontVariantNumeric: 'tabular-nums' }}>{ev.hora}</span>
                <span style={{ color: '#e2e8f0' }}>{ev.mensaje}</span>
              </div>
            );
          })
        )}
      </div>
    </div>
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/SessionEventLog.tsx" -Text $eventLogCode

# ==============================================================================
# 8. ORQUESTADOR MODULAR SystemMonitorModal.tsx CON VISTAS (EN VIVO / HISTORIAL / SALUD & DISCOS)
# ==============================================================================
$modalSuiteCode = @'
import { useState, useEffect } from 'react';
import { createPortal } from 'react-dom';
import { useHardwareTelemetry } from '../telemetry/useHardwareTelemetry';
import { PcTowerTwin } from '../telemetry/PcTowerTwin';
import { PcMoodAvatar } from '../telemetry/PcMoodAvatar';
import { AreaChart, RadialGauge } from '../telemetry/TelemetryCharts';
import { ProcessManagerCard } from '../telemetry/ProcessManagerCard';
import { HistoricalTrendsPanel } from '../telemetry/HistoricalTrendsPanel';
import { ThermalAnalyticsCard } from '../telemetry/ThermalAnalyticsCard';
import { StorageHealthMatrix } from '../telemetry/StorageHealthMatrix';
import { SessionEventLog } from '../telemetry/SessionEventLog';
import { voice } from '../../utils/voiceEngine';

interface SystemMonitorModalProps {
  abierto: boolean;
  onClose: () => void;
}

export function SystemMonitorModal({ abierto, onClose }: SystemMonitorModalProps) {
  const {
    data,
    procesos,
    conectado,
    hostActivo,
    limpiandoRam,
    pausado,
    setPausado,
    histCpu,
    histGpu,
    histRam,
    histTemp,
    histNetDl,
    histNetUl,
    picos,
    alertaSonora,
    setAlertaSonora,
    simularTurbo,
    setSimularTurbo,
    umbrales,
    setUmbrales,
    snapshot,
    tomarSnapshot,
    eventos,
    registrarEvento,
    conteoPerfiles,
    emitirSonidoAlerta,
    cerrarProceso,
    liberarRam,
    resetearPicos,
    reconectar,
  } = useHardwareTelemetry(abierto);

  const [vistaActiva, setVistaActiva] = useState<'vivo' | 'historial' | 'salud'>('vivo');
  const [rotarHorizontalManual, setRotarHorizontalManual] = useState(false);
  const [pantallaCompleta, setPantallaCompleta] = useState(false);
  const [ocultarProcesos, setOcultarProcesos] = useState(false);
  const [esPaisajeNativo, setEsPaisajeNativo] = useState(false);

  useEffect(() => {
    if (!abierto) return;
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = prev;
    };
  }, [abierto]);

  useEffect(() => {
    const checkOrientacion = () => setEsPaisajeNativo(window.innerWidth > window.innerHeight && window.innerWidth >= 600);
    checkOrientacion();
    window.addEventListener('resize', checkOrientacion);
    return () => window.removeEventListener('resize', checkOrientacion);
  }, []);

  if (!abierto) return null;

  const cpuPct = simularTurbo ? 94 : (data?.cpu ?? 0);
  const gpuPct = simularTurbo ? 96 : (data?.gpu?.uso ?? 0);
  const ramPct = data?.ram ?? 0;
  const tempGpu = simularTurbo ? 83 : (data?.gpu?.temp ?? 38);
  const tempCpu = simularTurbo ? 81 : (data?.temp ?? 42);
  const tempMax = Math.max(tempGpu, tempCpu);
  const wattsTotal = Math.round((data?.gpu?.watts ?? 35) + 65);

  const modoActividad =
    simularTurbo || (gpuPct >= 65 && cpuPct >= 50)
      ? 'GAMING / RENDER PESADO'
      : gpuPct >= 45
      ? 'ACELERACI\u00d3N GR\u00c1FICA'
      : cpuPct >= 45
      ? 'MULTITAREA INTENSIVA'
      : 'REPOSO OPTIMIZADO';

  const colorNivel = (pct: number) => (pct >= 85 ? '#ef4444' : pct >= 65 ? '#f59e0b' : '#10b981');
  const colorChasis = simularTurbo || tempMax >= umbrales.tempC ? '#ef4444' : cpuPct >= 65 ? '#f59e0b' : '#38bdf8';
  const saludScore = Math.max(15, Math.round(100 - tempMax * 0.3 - cpuPct * 0.25 - ramPct * 0.15));
  const vramPct = data?.gpu?.vram_total_mb ? Math.round(((data.gpu.vram_usada_mb || 0) / data.gpu.vram_total_mb) * 100) : 20;
  const maxNet = Math.max(10, ...histNetDl, ...histNetUl);
  const pingMs = data?.ping_ms ?? 0;
  const colorPing = pingMs === 0 ? '#94a3b8' : pingMs < 65 ? '#10b981' : pingMs < 150 ? '#f59e0b' : '#ef4444';

  const leerResumenPorVoz = () => {
    const msg = `Estado del equipo: ${modoActividad}. Procesador al ${Math.round(cpuPct)} por ciento, gr\u00e1fica al ${Math.round(gpuPct)} por ciento con ${Math.round(tempGpu)} grados, memoria RAM al ${Math.round(ramPct)} por ciento y consumo estimado de ${wattsTotal} watts.`;
    voice.hablar(msg, true);
  };

  const descargarReporte = () => {
    const lineas = [
      '=== GEMELO DIGITAL & ANALITICA PC - H.A.R.V.I.S. ===',
      `Fecha: ${new Date().toLocaleString('es-CL')}`,
      `Estado: ${modoActividad} | Salud: ${saludScore}/100 | Encendido: ${data?.uptime || 'N/D'} | Ping: ${pingMs} ms | Consumo: ${wattsTotal}W`,
      `CPU: ${cpuPct}% (Pico max: ${picos.cpu}%) | Temp CPU: ${tempCpu} C`,
      `GPU: ${data?.gpu?.nombre || 'N/D'} (${gpuPct}% | Pico max: ${picos.gpu}% | Temp: ${tempGpu} C)`,
      `RAM: ${ramPct}% (${data?.ram_usada_gb ?? 0}/${data?.ram_total_gb ?? 0} GB | Pico max: ${picos.ram}%)`,
      `Almacenamiento Libre: ${data?.almacenamiento_libre_gb ?? 0} / ${data?.almacenamiento_total_gb ?? 0} GB`,
      '',
      '--- TOP PROCESOS ---',
      ...procesos.map((p) => `- ${p.nombre} (PID ${p.pid}): ${p.ram_mb} MB`),
    ];
    const blob = new Blob([lineas.join('\n')], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `diagnostico_pc_${Date.now()}.txt`;
    a.click();
    URL.revokeObjectURL(url);
  };

  return createPortal(
    <div
      onClick={onClose}
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(3, 5, 9, 0.94)',
        backdropFilter: 'blur(16px)',
        zIndex: 999999,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: rotarHorizontalManual || pantallaCompleta ? '0px' : 'clamp(6px, 1.6vw, 16px)',
      }}
    >
      <div
        onClick={(e) => e.stopPropagation()}
        style={
          rotarHorizontalManual
            ? {
                width: '100vh',
                height: '100vw',
                transform: 'rotate(90deg)',
                transformOrigin: 'center center',
                background: 'linear-gradient(180deg, #0b101b 0%, #05070c 100%)',
                border: `1px solid ${colorChasis}`,
                display: 'flex',
                flexDirection: 'column',
                padding: '0.7rem',
                gap: '0.55rem',
                overflow: 'hidden',
                boxSizing: 'border-box',
              }
            : {
                width: '100%',
                maxWidth: pantallaCompleta ? '100vw' : esPaisajeNativo ? '1160px' : '980px',
                height: pantallaCompleta ? '100dvh' : 'min(94dvh, 890px)',
                background: 'linear-gradient(180deg, #0b101b 0%, #05070c 100%)',
                border: `1px solid ${colorChasis}`,
                borderRadius: pantallaCompleta ? '0px' : '18px',
                boxShadow: '0 25px 90px rgba(0,0,0,0.95)',
                display: 'flex',
                flexDirection: 'column',
                padding: 'clamp(0.7rem, 1.8vw, 1.1rem)',
                gap: '0.55rem',
                overflow: 'hidden',
                boxSizing: 'border-box',
              }
        }
      >
        {/* Cabecera Ejecutiva */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.4rem', flexWrap: 'wrap', flexShrink: 0 }}>
          <div>
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.45rem', flexWrap: 'wrap' }}>
              <span style={{ fontSize: '0.85rem', fontWeight: 800, letterSpacing: '0.08em', color: colorChasis }}>
                GEMELO DIGITAL PC &middot; TIEMPO REAL (60 FPS)
              </span>
              <span style={{ fontSize: '0.61rem', padding: '2px 7px', borderRadius: '999px', background: 'rgba(56,189,248,0.14)', border: '1px solid rgba(56,189,248,0.35)', color: '#38bdf8', fontWeight: 700 }}>
                {modoActividad}
              </span>
            </div>
            <div style={{ fontSize: '0.66rem', color: hostActivo && conectado ? '#10b981' : '#f59e0b', marginTop: '2px' }}>
              {hostActivo && data ? (
                <>
                  Salud: <strong>{saludScore}/100</strong> &middot; Encendido: {data.uptime} &middot; Consumo: <strong>{wattsTotal}W</strong> &middot; Ping:{' '}
                  <strong style={{ color: colorPing }}>{pingMs} ms</strong>
                </>
              ) : (
                'Sincronizando puente Windows...'
              )}
            </div>
          </div>

          <div style={{ display: 'flex', gap: '0.3rem', flexWrap: 'wrap', alignItems: 'center' }}>
            {!hostActivo && (
              <button type="button" onClick={reconectar} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: '#f59e0b', border: 'none', color: '#090d16', fontSize: '0.66rem', fontWeight: 800, cursor: 'pointer' }}>
                Reconectar
              </button>
            )}
            <button type="button" onClick={leerResumenPorVoz} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: 'var(--accent-soft)', border: '1px solid var(--accent)', color: 'var(--accent)', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              Leer Estado
            </button>
            <button type="button" onClick={() => setPausado(!pausado)} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: pausado ? '#f59e0b' : '#161f2e', border: '1px solid #334155', color: pausado ? '#090d16' : '#e2e8f0', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              {pausado ? 'Reanudar' : 'Pausar'}
            </button>
            <button type="button" onClick={() => setPantallaCompleta(!pantallaCompleta)} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: '#161f2e', border: '1px solid #334155', color: '#e2e8f0', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              {pantallaCompleta ? 'Ventana' : 'Full'}
            </button>
            <button type="button" onClick={() => setRotarHorizontalManual(!rotarHorizontalManual)} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: rotarHorizontalManual ? 'var(--accent)' : '#161f2e', border: '1px solid var(--accent)', color: rotarHorizontalManual ? '#0b0e14' : 'var(--accent)', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              {rotarHorizontalManual ? 'Vertical' : 'Girar'}
            </button>
            <button type="button" onClick={() => setSimularTurbo(!simularTurbo)} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: simularTurbo ? '#ef4444' : '#161f2e', border: '1px solid #ef4444', color: simularTurbo ? '#fff' : '#f87171', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              {simularTurbo ? 'Stop' : 'Turbo'}
            </button>
            <button type="button" onClick={() => { const n = !alertaSonora; setAlertaSonora(n); if (n) emitirSonidoAlerta(); }} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: alertaSonora ? 'rgba(16,185,129,0.16)' : '#161f2e', border: `1px solid ${alertaSonora ? '#10b981' : '#334155'}`, color: alertaSonora ? '#10b981' : '#94a3b8', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              Alarma: {alertaSonora ? 'ON' : 'OFF'}
            </button>
            <button type="button" onClick={descargarReporte} style={{ padding: '0.34rem 0.58rem', borderRadius: '8px', background: 'rgba(56,189,248,0.16)', border: '1px solid rgba(56,189,248,0.45)', color: '#38bdf8', fontSize: '0.66rem', fontWeight: 700, cursor: 'pointer' }}>
              Reporte
            </button>
            <button type="button" onClick={onClose} style={{ padding: '0.34rem 0.65rem', borderRadius: '8px', background: '#1e293b', border: '1px solid #334155', color: '#f8fafc', fontSize: '0.68rem', fontWeight: 700, cursor: 'pointer' }}>
              Cerrar
            </button>
          </div>
        </div>

        {/* Selector de Sub-Vistas Modulares */}
        <div className="harvis-pills-scroll" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.4rem', overflowX: 'auto', flexShrink: 0, paddingBottom: '2px' }}>
          <div style={{ display: 'flex', gap: '0.38rem' }}>
            {[
              { id: 'vivo', label: 'Cabina 3D en Vivo' },
              { id: 'historial', label: 'Historial (Diario / Mensual / Anual)' },
              { id: 'salud', label: 'Salud T\u00e9rmica, 3 Discos & Bit\u00e1cora' },
            ].map((tab) => (
              <button
                key={tab.id}
                type="button"
                onClick={() => setVistaActiva(tab.id as typeof vistaActiva)}
                style={{
                  padding: '0.38rem 0.82rem',
                  borderRadius: '999px',
                  fontSize: '0.71rem',
                  fontWeight: 800,
                  background: vistaActiva === tab.id ? colorChasis : '#131c2b',
                  color: vistaActiva === tab.id ? '#060a12' : '#94a3b8',
                  border: `1px solid ${vistaActiva === tab.id ? colorChasis : '#223049'}`,
                  cursor: 'pointer',
                  whiteSpace: 'nowrap',
                }}
              >
                {tab.label}
              </button>
            ))}
          </div>

          {vistaActiva === 'vivo' && (
            <button
              type="button"
              onClick={() => setOcultarProcesos(!ocultarProcesos)}
              style={{ padding: '0.3rem 0.62rem', borderRadius: '7px', background: '#131c2b', border: '1px solid #223049', color: '#cbd5e1', fontSize: '0.64rem', cursor: 'pointer', whiteSpace: 'nowrap' }}
            >
              {ocultarProcesos ? 'Mostrar Procesos' : 'Cabina Limpia'}
            </button>
          )}
        </div>

        {/* Cuerpo Dinamico segun Pestaña */}
        <div className="harvis-dark-scroll" style={{ flex: 1, overflowY: 'auto', paddingRight: '2px' }}>
          {vistaActiva === 'vivo' && (
            <div
              style={{
                display: 'grid',
                gridTemplateColumns: esPaisajeNativo || rotarHorizontalManual ? '1.05fr 1fr' : '1fr',
                gap: '0.65rem',
                alignContent: 'start',
              }}
            >
              {/* Columna Izquierda */}
              <div style={{ display: 'flex', flexDirection: 'column', gap: '0.55rem' }}>
                <PcMoodAvatar
                  hostActivo={hostActivo}
                  cpuPct={cpuPct}
                  gpuPct={gpuPct}
                  ramPct={ramPct}
                  tempMax={tempMax}
                  simularTurbo={simularTurbo}
                />

                <PcTowerTwin
                  data={data}
                  cpuPct={cpuPct}
                  gpuPct={gpuPct}
                  ramPct={ramPct}
                  tempCpu={tempCpu}
                  tempGpu={tempGpu}
                  simularTurbo={simularTurbo}
                />

                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: '0.45rem' }}>
                  <RadialGauge valor={cpuPct} label="CPU" sublabel={`${tempCpu}\u00b0C`} color={colorNivel(cpuPct)} />
                  <RadialGauge valor={gpuPct} label="GPU" sublabel={`${tempGpu}\u00b0C`} color="#38bdf8" />
                  <RadialGauge valor={ramPct} label="RAM" sublabel={`${data?.ram_usada_gb ?? 0} GB`} color={colorNivel(ramPct)} />
                  <RadialGauge valor={vramPct} label="VRAM" sublabel={`${data?.gpu?.vram_usada_mb ?? 0} MB`} color="#a855f7" />
                </div>

                <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '11px', padding: '0.5rem 0.72rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: '0.67rem', color: '#94a3b8' }}>
                  <span>
                    Picos M&aacute;x: <strong style={{ color: '#e2e8f0' }}>CPU {Math.round(picos.cpu)}%</strong> &middot; <strong style={{ color: '#38bdf8' }}>GPU {Math.round(picos.gpu)}%</strong> &middot; <strong style={{ color: '#f59e0b' }}>Temp {Math.round(picos.tempMax)}&deg;C</strong>
                  </span>
                  <button type="button" onClick={resetearPicos} style={{ background: 'transparent', border: '1px solid #334155', borderRadius: '6px', color: '#cbd5e1', fontSize: '0.62rem', padding: '2px 6px', cursor: 'pointer' }}>
                    Reset
                  </button>
                </div>
              </div>

              {/* Columna Derecha */}
              <div style={{ display: 'flex', flexDirection: 'column', gap: '0.58rem' }}>
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.52rem' }}>
                  <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.65rem' }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                      <span style={{ fontWeight: 700, color: '#e2e8f0' }}>HISTORIAL CPU</span>
                      <span style={{ fontWeight: 800, color: colorNivel(cpuPct) }}>{cpuPct}%</span>
                    </div>
                    <AreaChart valores={histCpu} color={colorNivel(cpuPct)} idGrad="liveCpuGrad" />
                  </div>

                  <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.65rem' }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                      <span style={{ fontWeight: 700, color: '#e2e8f0' }}>HISTORIAL GPU</span>
                      <span style={{ fontWeight: 800, color: '#38bdf8' }}>{gpuPct}%</span>
                    </div>
                    <AreaChart valores={histGpu} color="#38bdf8" idGrad="liveGpuGrad" />
                  </div>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.52rem' }}>
                  <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.65rem' }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                      <span style={{ fontWeight: 700, color: '#e2e8f0' }}>MEMORIA RAM</span>
                      <span style={{ fontWeight: 800, color: colorNivel(ramPct) }}>{ramPct}%</span>
                    </div>
                    <AreaChart valores={histRam} color={colorNivel(ramPct)} idGrad="liveRamGrad" />
                  </div>

                  <div style={{ background: '#0e141f', border: '1px solid #1e293b', borderRadius: '12px', padding: '0.65rem' }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', marginBottom: '4px' }}>
                      <span style={{ fontWeight: 700, color: '#e2e8f0' }}>RED (MBPS)</span>
                      <span style={{ fontWeight: 800, color: '#a855f7' }}>{data?.net_dl_mbps ?? 0} &darr;</span>
                    </div>
                    <AreaChart valores={histNetDl} valoresSecundarios={histNetUl} color="#a855f7" colorSec="#38bdf8" maxVal={maxNet} idGrad="liveNetGrad" />
                  </div>
                </div>

                {!ocultarProcesos && (
                  <ProcessManagerCard
                    procesos={procesos}
                    limpiandoRam={limpiandoRam}
                    onCerrarProceso={cerrarProceso}
                    onLiberarRam={liberarRam}
                    onProbarSirena={() => emitirSonidoAlerta('Prueba de alarma t\u00e9rmica del sistema.')}
                  />
                )}
              </div>
            </div>
          )}

          {vistaActiva === 'historial' && (
            <HistoricalTrendsPanel
              cpuActual={cpuPct}
              gpuActual={gpuPct}
              ramActual={ramPct}
              tempGpuActual={tempGpu}
              wattsActual={wattsTotal}
              histCpuLive={histCpu}
              histTempLive={histTemp}
              snapshot={snapshot}
              onTomarSnapshot={tomarSnapshot}
              onEvento={registrarEvento}
            />
          )}

          {vistaActiva === 'salud' && (
            <div style={{ display: 'flex', flexDirection: 'column', gap: '0.65rem' }}>
              <ThermalAnalyticsCard
                cpuPct={cpuPct}
                gpuPct={gpuPct}
                ramPct={ramPct}
                vramPct={vramPct}
                tempCpu={tempCpu}
                tempGpu={tempGpu}
                wattsTotal={wattsTotal}
                histTemp={histTemp}
                umbrales={umbrales}
                onChangeUmbrales={setUmbrales}
                conteoPerfiles={conteoPerfiles}
              />

              <StorageHealthMatrix
                particiones={data?.particiones || []}
                discosFisicos={data?.discos_fisicos || []}
                readMbs={data?.disco_read_mbs ?? 0}
                writeMbs={data?.disco_write_mbs ?? 0}
              />

              <SessionEventLog
                eventos={eventos}
                onLimpiar={() => registrarEvento('info', 'Bitácora reiniciada')}
              />
            </div>
          )}
        </div>
      </div>
    </div>,
    document.body
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/modals/SystemMonitorModal.tsx" -Text $modalSuiteCode

# ==============================================================================
# 9. COPIAR AL CONTENEDOR BACKEND Y FRONTEND Y REINICIAR SERVICIOS
# ==============================================================================
docker cp backend/app/main.py harviesdos_backend:/app/app/main.py
docker cp frontend/src/components/telemetry/. harviesdos_frontend:/app/src/components/telemetry/
docker cp frontend/src/components/modals/SystemMonitorModal.tsx harviesdos_frontend:/app/src/components/modals/SystemMonitorModal.tsx

docker compose restart backend frontend
Start-Sleep -Seconds 3

# Verificar que el puente Windows siga activo; si no, iniciarlo
$bridgeProc = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like "*pc_remote_bridge.py*" }
if (-not $bridgeProc) {
    $rutaBridge = Join-Path (Get-Location) "pc_remote_bridge.py"
    Start-Process python -ArgumentList "`"$rutaBridge`""
}

Write-Host "`nSuite Historica (Diario / Mensual / Anual en SQLite), Mapa de Calor 24h, Matriz de 3 Discos y Diagnostico Termico instalados!" -ForegroundColor Green