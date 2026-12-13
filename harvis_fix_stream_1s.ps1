Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. HOOK CON RECONEXION AUTOMATICA + POLLING ACTIVO CADA 1.0 SEGUNDO
# ==============================================================================
$hookRealtimeCode = @'
import { useState, useEffect, useRef, useCallback } from 'react';
import { getBackendUrls } from '../../services/config';
import { voice } from '../../utils/voiceEngine';
import type { TelemetriaData, ProcesoItem, PicosMaximos } from './types';

export function useHardwareTelemetry(abierto: boolean) {
  const [data, setData] = useState<TelemetriaData | null>(null);
  const [procesos, setProcesos] = useState<ProcesoItem[]>([]);
  const [conectado, setConectado] = useState(false);
  const [hostActivo, setHostActivo] = useState(false);
  const [limpiandoRam, setLimpiandoRam] = useState(false);
  const [pausado, setPausado] = useState(false);
  const [tickPulso, setTickPulso] = useState(false);
  const [retryCount, setRetryCount] = useState(0);

  const [histCpu, setHistCpu] = useState<number[]>(Array(24).fill(5));
  const [histGpu, setHistGpu] = useState<number[]>(Array(24).fill(8));
  const [histRam, setHistRam] = useState<number[]>(Array(24).fill(50));
  const [histNetDl, setHistNetDl] = useState<number[]>(Array(24).fill(0.5));
  const [histNetUl, setHistNetUl] = useState<number[]>(Array(24).fill(0.2));

  const [picos, setPicos] = useState<PicosMaximos>({ cpu: 0, gpu: 0, ram: 0, tempMax: 0 });
  const [alertaSonora, setAlertaSonora] = useState(true);
  const [simularTurbo, setSimularTurbo] = useState(false);

  const ultimaAlertaRef = useRef<number>(0);
  const wsRef = useRef<WebSocket | null>(null);
  const pausadoRef = useRef(pausado);
  const turboRef = useRef(simularTurbo);
  const alertaRef = useRef(alertaSonora);

  pausadoRef.current = pausado;
  turboRef.current = simularTurbo;
  alertaRef.current = alertaSonora;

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

    const conectar = () => {
      const { wsUrl } = getBackendUrls();
      const remotoWsUrl = wsUrl.replace(/\/ws$/, '/ws/remoto');
      const ws = new WebSocket(remotoWsUrl);
      wsRef.current = ws;

      ws.onopen = () => {
        setConectado(true);
        ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_telemetria' } }));
        ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_procesos' } }));

        // Solicitar activamente cada 1.0 segundo para garantizar flujo continuo
        pollTimer = setInterval(() => {
          if (ws.readyState === WebSocket.OPEN && !pausadoRef.current) {
            ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_telemetria' } }));
            if (tickCount % 3 === 0) {
              ws.send(JSON.stringify({ tipo: 'accion_host', accion: { tipo: 'solicitar_procesos' } }));
            }
            tickCount += 1;
          }
        }, 1000);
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

            setTickPulso((p) => !p);
            setData(msg);

            const isTurbo = turboRef.current;
            const cpuVal = isTurbo ? 94 : Number(msg.cpu || 0);
            const gpuVal = isTurbo ? 96 : Number(msg.gpu?.uso ?? 0);
            const ramVal = Number(msg.ram || 0);
            const dlVal = Number(msg.net_dl_mbps || 0);
            const ulVal = Number(msg.net_ul_mbps || 0);
            const tempMax = isTurbo ? 84 : Math.max(Number(msg.temp || 0), Number(msg.gpu?.temp || 0));

            setHistCpu((prev) => [...prev.slice(-23), cpuVal]);
            setHistGpu((prev) => [...prev.slice(-23), gpuVal]);
            setHistRam((prev) => [...prev.slice(-23), ramVal]);
            setHistNetDl((prev) => [...prev.slice(-23), dlVal]);
            setHistNetUl((prev) => [...prev.slice(-23), ulVal]);

            setPicos((prev) => ({
              cpu: Math.max(prev.cpu, cpuVal),
              gpu: Math.max(prev.gpu, gpuVal),
              ram: Math.max(prev.ram, ramVal),
              tempMax: Math.max(prev.tempMax, tempMax),
            }));

            if (alertaRef.current && Date.now() - ultimaAlertaRef.current > 15000) {
              if (tempMax >= 82) {
                ultimaAlertaRef.current = Date.now();
                emitirSonidoAlerta(`Alerta t\u00e9rmica: temperatura en ${tempMax} grados.`);
              } else if (cpuVal >= 90) {
                ultimaAlertaRef.current = Date.now();
                emitirSonidoAlerta(`Procesador al ${cpuVal} por ciento.`);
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
  }, [abierto, retryCount, emitirSonidoAlerta]);

  const cerrarProceso = (pid: number) => enviarComando({ tipo: 'matar_proceso', pid });

  const liberarRam = () => {
    setLimpiandoRam(true);
    enviarComando({ tipo: 'liberar_ram' });
  };

  const resetearPicos = () => setPicos({ cpu: 0, gpu: 0, ram: 0, tempMax: 0 });
  const reconectar = () => setRetryCount((c) => c + 1);

  return {
    data,
    procesos,
    conectado,
    hostActivo,
    limpiandoRam,
    pausado,
    setPausado,
    tickPulso,
    histCpu,
    histGpu,
    histRam,
    histNetDl,
    histNetUl,
    picos,
    alertaSonora,
    setAlertaSonora,
    simularTurbo,
    setSimularTurbo,
    emitirSonidoAlerta,
    cerrarProceso,
    liberarRam,
    resetearPicos,
    reconectar,
  };
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/components/telemetry/useHardwareTelemetry.ts" -Text $hookRealtimeCode

# ==============================================================================
# 2. COPIAR AL CONTENEDOR FRONTEND Y REINICIAR
# ==============================================================================
docker cp frontend/src/components/telemetry/useHardwareTelemetry.ts harviesdos_frontend:/app/src/components/telemetry/useHardwareTelemetry.ts
docker compose restart frontend

# ==============================================================================
# 3. REINICIAR DE FORMA LIMPIA EL PUENTE NATIVO DE WINDOWS (pc_remote_bridge.py)
# ==============================================================================
Get-Process python -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
$rutaBridge = Join-Path (Get-Location) "pc_remote_bridge.py"
Start-Process python -ArgumentList "`"$rutaBridge`""

Write-Host "`nStream en tiempo real 1.0s con reconexion automatica activado y puente Windows reiniciado!" -ForegroundColor Green