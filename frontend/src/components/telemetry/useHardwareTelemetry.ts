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

    registrarEvento('info', 'SesiÃ³n de telemetrÃ­a iniciada (60 FPS Live)');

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
                registrarEvento('alerta', `Umbral tÃ©rmico superado: ${tempMax.toFixed(1)}Â°C (lÃ­mite ${umb.tempC}Â°C)`);
                if (alertaRef.current) emitirSonidoAlerta(`Alerta tÃ©rmica: temperatura en ${Math.round(tempMax)} grados.`);
              } else if (cpuVal >= umb.cpuPct) {
                ultimaAlertaRef.current = Date.now();
                registrarEvento('alerta', `Pico crÃ­tico de CPU: ${cpuVal.toFixed(1)}%`);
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
    registrarEvento('info', `Snapshot guardado a las ${snap.hora} (CPU ${snap.cpu}%, Temp ${snap.tempGpu}Â°C)`);
  };

  const resetearPicos = () => {
    setPicos({ cpu: 0, gpu: 0, ram: 0, tempMax: 0 });
    registrarEvento('info', 'Marcadores de picos mÃ¡ximos reiniciados');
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