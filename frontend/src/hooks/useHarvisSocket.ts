import { useEffect, useRef, useState, useCallback } from 'react';
import type { MensajeHarvis, EstadoCore } from '../types/harvis';
import { getBackendUrls } from '../services/config';
import { sfx } from '../utils/soundEngine';
import { voice } from '../utils/voiceEngine';

export function useHarvisSocket() {
  const [conectado, setConectado] = useState(false);
  const [estadoSistema, setEstadoSistema] = useState('SINCRONIZANDO...');
  const [estadoCore, setEstadoCore] = useState<EstadoCore>('offline');
  const [mensajes, setMensajes] = useState<MensajeHarvis[]>([]);
  const [nodosConectados, setNodosConectados] = useState(1);
  const [clipboardCompartido, setClipboardCompartido] = useState('');
  const [notasCompartidas, setNotasCompartidas] = useState<string[]>([]);

  const wsRef = useRef<WebSocket | null>(null);
  const reconnectTimer = useRef<number | null>(null);

  useEffect(() => {
    voice.setCallback((hablando) => {
      setEstadoCore((prev) => (hablando ? 'hablando' : prev === 'hablando' ? 'activo' : prev));
    });
  }, []);

  useEffect(() => {
    let activo = true;
    const { wsUrl } = getBackendUrls();

    const conectar = () => {
      if (!activo) return;
      const ws = new WebSocket(wsUrl);
      wsRef.current = ws;

      ws.onopen = () => {
        if (!activo) return;
        setConectado(true);
        setEstadoSistema('SISTEMAS EN LÍNEA');
        setEstadoCore('activo');
      };

      ws.onclose = () => {
        if (!activo) return;
        setConectado(false);
        setEstadoSistema('RECONECTANDO...');
        setEstadoCore('offline');
        reconnectTimer.current = window.setTimeout(conectar, 3000);
      };

      ws.onerror = () => ws.close();

      ws.onmessage = (event) => {
        const data = JSON.parse(event.data);
        const hora = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' });

        if (data.tipo === 'sync_inicial') {
          setClipboardCompartido(data.clipboard || '');
          setNotasCompartidas(data.notas || []);
          setNodosConectados(data.clientes || 1);
          return;
        }
        if (data.tipo === 'telemetria_live') {
          setNodosConectados(data.nodos || 1);
          return;
        }
        if (data.tipo === 'clipboard_actualizado') {
          setClipboardCompartido(data.texto || '');
          sfx.playConfirm();
          voice.hablar('Nuevo dato recibido en el puente compartido.');
          return;
        }
        if (data.tipo === 'notas_actualizadas') {
          setNotasCompartidas(data.notas || []);
          sfx.playConfirm();
          return;
        }
        if (data.tipo === 'cognitivo') {
          setEstadoCore(data.estado_core);
          return;
        }
        if (data.tipo === 'ejecutar_en_host') {
          return;
        }

        sfx.playConfirm();
        setMensajes((prev) => [...prev, { ...data, hora }]);
        voice.hablar(data.voz || data.mensaje);
      };
    };

    conectar();
    return () => {
      activo = false;
      if (reconnectTimer.current) clearTimeout(reconnectTimer.current);
      wsRef.current?.close();
    };
  }, []);

  const enviarComando = useCallback((texto: string) => {
    if (!texto.trim()) return;
    sfx.playBlip(760, 0.05);
    const hora = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' });
    setMensajes((prev) => [...prev, { tipo: 'usuario', mensaje: texto, hora }]);

    if (wsRef.current?.readyState === WebSocket.OPEN) {
      const esMovil = window.innerWidth < 768;
      wsRef.current.send(JSON.stringify({
        tipo: 'comando',
        comando: texto,
        origen: esMovil ? 'MÓVIL' : 'PC-HOST'
      }));
    } else {
      sfx.playAlert();
      setMensajes((prev) => [...prev, { tipo: 'error', mensaje: 'Enlace con núcleo Python interrumpido.', hora }]);
    }
  }, []);

  const sincronizarClipboard = useCallback((texto: string) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'sync_clipboard', texto }));
    }
  }, []);

  const sincronizarNota = useCallback((texto: string) => {
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ tipo: 'sync_nota', texto }));
    }
  }, []);

  const limpiarConsola = useCallback(() => setMensajes([]), []);

  return {
    conectado,
    estadoSistema,
    estadoCore,
    mensajes,
    nodosConectados,
    clipboardCompartido,
    notasCompartidas,
    enviarComando,
    sincronizarClipboard,
    sincronizarNota,
    limpiarConsola
  };
}
