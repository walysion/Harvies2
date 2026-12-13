import { useState, useEffect } from 'react';
import type { PildoraCategoria, AccionModal, TemaNeon } from '../../types/harvis';
import { CyberIcon } from '../icons/CyberIcon';
import { sfx } from '../../utils/soundEngine';
import { voice } from '../../utils/voiceEngine';

interface HarvisModalProps {
  pildora: PildoraCategoria | null;
  onClose: () => void;
  onEjecutarComando: (cmd: string) => void;
  temaActual: TemaNeon;
  onCambiarTema: (t: TemaNeon) => void;
  conectado: boolean;
  nodos: number;
  clipboardCompartido: string;
  onSyncClipboard: (txt: string) => void;
  notasCompartidas: string[];
  onSyncNota: (txt: string) => void;
}

const TUTORIALES_DATA = [
  {
    titulo: '1. Conectar tu Celular al HUD por Wi-Fi',
    pasos: [
      'Asegúrate de que tu PC y tu celular estén en la misma red Wi-Fi.',
      'Abre PowerShell en Windows y escribe: ipconfig (busca tu Dirección IPv4, ej. 192.168.1.35).',
      'En Chrome/Safari de tu celular entra a: http://TU-IP:5175',
      'Si el firewall bloquea el acceso, ejecuta en PowerShell Admin: New-NetFirewallRule -DisplayName "HARVIS" -Direction Inbound -LocalPort 5175,8005 -Protocol TCP -Action Allow'
    ]
  },
  {
    titulo: '2. Controlar Apps Reales de Windows desde el Celular',
    pasos: [
      'En la raíz HARVIESDOS ya tienes creado el archivo host_agent.py.',
      'Instala websockets en tu Windows: pip install websockets',
      'Ejecútalo en una terminal: python host_agent.py',
      'Ahora cada vez que toques Netflix, Bloquear PC o Apagar desde el móvil, se ejecutará directo en Windows.'
    ]
  },
  {
    titulo: '3. Usar el Micrófono y Voz Futurista de HARVIS',
    pasos: [
      'Haz clic en el círculo central (Núcleo) en la columna izquierda y permite el acceso al micrófono.',
      'Di comandos como: "Hola Harvis", "Qué hora es", "Diagnóstico del sistema" o "Revisar agenda".',
      'Puedes cambiar el timbre vocal entre JARVIS (grave), HOLOGRAMA o NATURAL en el panel izquierdo.'
    ]
  },
  {
    titulo: '4. Conectar un Modelo de IA Real (Gemini / Ollama / OpenAI)',
    pasos: [
      'Abre el archivo backend/app/main.py en VS Code.',
      'Dentro de la función procesar_intencion(), conecta tu API key en backend/.env o tu servidor Ollama local.',
      'Guarda el archivo: uvicorn recargará el backend en tiempo real sin reconstruir Docker.'
    ]
  }
];

export function HarvisModal({
  pildora,
  onClose,
  onEjecutarComando,
  temaActual,
  onCambiarTema,
  conectado,
  nodos,
  clipboardCompartido,
  onSyncClipboard,
  notasCompartidas,
  onSyncNota,
}: HarvisModalProps) {
  const [segundos, setSegundos] = useState(25 * 60);
  const [corriendo, setCorriendo] = useState(false);
  const [textoPuente, setTextoPuente] = useState('');
  const [claveGenerada, setClaveGenerada] = useState('');
  const [notaInput, setNotaInput] = useState('');
  const [tutorialIdx, setTutorialIdx] = useState(0);

  useEffect(() => {
    if (!corriendo) return;
    const id = window.setInterval(() => {
      setSegundos((s) => (s > 0 ? s - 1 : 0));
    }, 1000);
    return () => clearInterval(id);
  }, [corriendo]);

  if (!pildora) return null;

  const manejarAccion = (accion: AccionModal) => {
    if (accion.peligroso) {
      sfx.playAlert();
      const ok = window.confirm(`Confirmar secuencia en PC Host: "${accion.nombre}"?`);
      if (!ok) return;
    }
    if (accion.comandoBackend) {
      onEjecutarComando(accion.comandoBackend);
    }
    if (accion.url) {
      window.open(accion.url, '_blank', 'noopener,noreferrer');
    }
    onClose();
  };

  const generarPassword = () => {
    sfx.playConfirm();
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%&*';
    let pass = '';
    for (let i = 0; i < 18; i++) pass += chars.charAt(Math.floor(Math.random() * chars.length));
    setClaveGenerada(pass);
  };

  const mins = String(Math.floor(segundos / 60)).padStart(2, '0');
  const secs = String(segundos % 60).padStart(2, '0');

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div
        className="hud-panel"
        onClick={(e) => e.stopPropagation()}
        style={{ width: '100%', maxWidth: '640px', padding: '1.4rem', border: '1px solid var(--border-strong)', maxHeight: '88vh', overflowY: 'auto' }}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', borderBottom: '1px solid var(--border-subtle)', paddingBottom: '0.85rem', marginBottom: '1rem' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.75rem' }}>
            <div className="apple-squircle">
              <CyberIcon name={pildora.iconoId} size={20} color="var(--accent)" />
            </div>
            <div>
              <h2 className="hud-title" style={{ margin: 0, fontSize: '1.05rem' }}>
                {pildora.titulo}
              </h2>
              <small style={{ color: 'var(--text-secondary)', fontSize: '0.76rem' }}>{pildora.subtitulo}</small>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            style={{
              background: 'var(--bg-card)',
              border: '1px solid var(--border-subtle)',
              color: 'var(--text-secondary)',
              padding: '0.4rem 0.8rem',
              borderRadius: '8px',
              cursor: 'pointer',
              fontFamily: 'var(--font-sans)',
              fontSize: '0.75rem'
            }}
          >
            Cerrar
          </button>
        </div>

        {pildora.tipoModal === 'links' && pildora.acciones && (
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(175px, 1fr))', gap: '0.75rem' }}>
            {pildora.acciones.map((acc) => (
              <button
                key={acc.id}
                type="button"
                onClick={() => manejarAccion(acc)}
                className="bento-card"
                style={{ borderColor: acc.peligroso ? 'rgba(239, 68, 68, 0.4)' : 'var(--border-subtle)' }}
              >
                <div className="apple-squircle">
                  <CyberIcon name={acc.iconoId} size={18} color={acc.peligroso ? '#ef4444' : 'var(--accent)'} />
                </div>
                <div>
                  <div style={{ fontWeight: 600, color: acc.peligroso ? '#ef4444' : 'var(--text-primary)', fontSize: '0.86rem' }}>
                    {acc.nombre}
                  </div>
                  <div style={{ fontSize: '0.72rem', color: 'var(--text-secondary)', marginTop: '3px' }}>
                    {acc.descripcion}
                  </div>
                </div>
              </button>
            ))}
          </div>
        )}

        {pildora.tipoModal === 'tutoriales' && (
          <div>
            <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap', marginBottom: '0.9rem' }}>
              {TUTORIALES_DATA.map((t, idx) => (
                <button
                  key={idx}
                  type="button"
                  onClick={() => setTutorialIdx(idx)}
                  style={{
                    padding: '0.4rem 0.75rem',
                    borderRadius: '8px',
                    border: `1px solid ${tutorialIdx === idx ? 'var(--accent)' : 'var(--border-subtle)'}`,
                    background: tutorialIdx === idx ? 'var(--accent-soft)' : 'var(--bg-card)',
                    color: tutorialIdx === idx ? 'var(--accent)' : 'var(--text-secondary)',
                    fontSize: '0.72rem',
                    fontWeight: 600,
                    cursor: 'pointer'
                  }}
                >
                  Guía #{idx + 1}
                </button>
              ))}
            </div>

            <div style={{ background: 'var(--bg-card)', padding: '1rem', borderRadius: '12px', border: '1px solid var(--border-subtle)' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '0.75rem' }}>
                <strong style={{ color: 'var(--text-primary)', fontSize: '0.92rem' }}>{TUTORIALES_DATA[tutorialIdx].titulo}</strong>
                <button
                  type="button"
                  onClick={() => voice.hablar(TUTORIALES_DATA[tutorialIdx].pasos.join('. '), true)}
                  style={{
                    background: 'var(--accent-soft)',
                    border: '1px solid var(--accent)',
                    color: 'var(--accent)',
                    borderRadius: '8px',
                    padding: '4px 10px',
                    fontSize: '0.7rem',
                    cursor: 'pointer',
                    fontWeight: 600
                  }}
                >
                  Escuchar Guía
                </button>
              </div>
              <ol style={{ margin: 0, paddingLeft: '1.2rem', display: 'flex', flexDirection: 'column', gap: '0.55rem', color: 'var(--text-secondary)', fontSize: '0.8rem', lineHeight: '1.45' }}>
                {TUTORIALES_DATA[tutorialIdx].pasos.map((paso, i) => (
                  <li key={i}>{paso}</li>
                ))}
              </ol>
            </div>
          </div>
        )}

        {pildora.tipoModal === 'pomodoro' && (
          <div style={{ textAlign: 'center', padding: '1rem 0' }}>
            <div style={{ fontFamily: 'var(--font-mono)', fontSize: '3.2rem', fontWeight: 700, color: 'var(--text-primary)' }}>
              {mins}:{secs}
            </div>
            <div style={{ display: 'flex', justifyContent: 'center', gap: '0.6rem', marginTop: '1rem' }}>
              <button type="button" className="bento-card" style={{ padding: '0.55rem 1rem' }} onClick={() => setCorriendo(!corriendo)}>
                {corriendo ? 'Pausar' : 'Iniciar'}
              </button>
              <button type="button" className="bento-card" style={{ padding: '0.55rem 1rem' }} onClick={() => { setCorriendo(false); setSegundos(25 * 60); }}>
                25 min
              </button>
              <button type="button" className="bento-card" style={{ padding: '0.55rem 1rem' }} onClick={() => { setCorriendo(false); setSegundos(5 * 60); }}>
                Descanso 5m
              </button>
            </div>
          </div>
        )}

        {pildora.tipoModal === 'portapapeles' && (
          <div>
            <div style={{ marginBottom: '0.8rem', padding: '0.75rem', background: 'var(--bg-input)', borderRadius: '10px', border: '1px solid var(--border-subtle)' }}>
              <small style={{ color: 'var(--text-muted)', display: 'block', marginBottom: '4px' }}>Último texto sincronizado en red:</small>
              <div style={{ color: 'var(--accent)', fontSize: '0.85rem', wordBreak: 'break-all' }}>
                {clipboardCompartido || 'Sin datos sincronizados aún.'}
              </div>
            </div>
            <textarea
              rows={2}
              value={textoPuente}
              onChange={(e) => setTextoPuente(e.target.value)}
              placeholder="Pega un enlace o texto para enviarlo a tus dispositivos..."
              style={{ width: '100%', background: 'var(--bg-input)', border: '1px solid var(--border-strong)', borderRadius: '10px', padding: '0.7rem', color: 'var(--text-primary)', fontFamily: 'var(--font-sans)' }}
            />
            <button
              type="button"
              style={{ marginTop: '0.75rem', padding: '0.6rem 1.2rem', background: 'var(--accent)', color: '#fff', border: 'none', borderRadius: '9px', fontWeight: 600, cursor: 'pointer' }}
              onClick={() => {
                if (!textoPuente.trim()) return;
                onSyncClipboard(textoPuente);
                setTextoPuente('');
              }}
            >
              Sincronizar ahora
            </button>
          </div>
        )}

        {pildora.tipoModal === 'telemetria' && (
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.75rem' }}>
            <div style={{ padding: '0.9rem', background: 'var(--bg-card)', borderRadius: '12px', border: '1px solid var(--border-subtle)' }}>
              <small style={{ color: 'var(--text-muted)' }}>Estado del Núcleo</small>
              <div style={{ color: 'var(--accent)', fontSize: '1rem', fontWeight: 600, marginTop: '4px' }}>
                {conectado ? 'Operativo 100%' : 'Desconectado'}
              </div>
            </div>
            <div style={{ padding: '0.9rem', background: 'var(--bg-card)', borderRadius: '12px', border: '1px solid var(--border-subtle)' }}>
              <small style={{ color: 'var(--text-muted)' }}>Dispositivos Conectados</small>
              <div style={{ color: 'var(--text-primary)', fontSize: '1rem', fontWeight: 600, marginTop: '4px' }}>
                {nodos} Nodo(s)
              </div>
            </div>
            <div style={{ padding: '0.9rem', background: 'var(--bg-card)', borderRadius: '12px', border: '1px solid var(--border-subtle)' }}>
              <small style={{ color: 'var(--text-muted)' }}>Host Actual</small>
              <div style={{ color: 'var(--text-primary)', fontSize: '0.9rem', marginTop: '4px' }}>
                {window.location.hostname}
              </div>
            </div>
            <div style={{ padding: '0.9rem', background: 'var(--bg-card)', borderRadius: '12px', border: '1px solid var(--border-subtle)' }}>
              <small style={{ color: 'var(--text-muted)' }}>Hilos Lógicos</small>
              <div style={{ color: 'var(--text-primary)', fontSize: '0.9rem', marginTop: '4px' }}>
                {navigator.hardwareConcurrency || 4} Cores
              </div>
            </div>
          </div>
        )}

        {pildora.tipoModal === 'notas' && (
          <div>
            <div style={{ display: 'flex', gap: '0.5rem', marginBottom: '0.8rem' }}>
              <input
                value={notaInput}
                onChange={(e) => setNotaInput(e.target.value)}
                placeholder="Nueva nota..."
                style={{ flex: 1, background: 'var(--bg-input)', border: '1px solid var(--border-strong)', borderRadius: '9px', padding: '0.6rem', color: 'var(--text-primary)', fontFamily: 'var(--font-sans)' }}
              />
              <button
                type="button"
                style={{ padding: '0.6rem 1rem', background: 'var(--accent)', color: '#fff', border: 'none', borderRadius: '9px', fontWeight: 600, cursor: 'pointer' }}
                onClick={() => {
                  if (!notaInput.trim()) return;
                  onSyncNota(notaInput);
                  setNotaInput('');
                }}
              >
                Guardar
              </button>
              <button
                type="button"
                style={{ padding: '0.6rem 0.9rem', background: 'var(--bg-card)', color: 'var(--accent)', border: '1px solid var(--accent)', borderRadius: '9px', fontWeight: 600, cursor: 'pointer' }}
                onClick={() => voice.hablar(`Tienes ${notasCompartidas.length} notas. ${notasCompartidas.join('. ')}`, true)}
              >
                Leer en voz alta
              </button>
            </div>
            <div style={{ maxHeight: '190px', overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '0.45rem' }}>
              {notasCompartidas.map((n, idx) => (
                <div key={idx} style={{ padding: '0.65rem 0.85rem', background: 'var(--bg-card)', borderRadius: '10px', borderLeft: '3px solid var(--accent)', fontSize: '0.82rem' }}>
                  {n}
                </div>
              ))}
            </div>
          </div>
        )}

        {pildora.tipoModal === 'seguridad_tools' && (
          <div style={{ textAlign: 'center' }}>
            <div style={{ padding: '0.9rem', background: 'var(--bg-input)', border: '1px solid var(--border-strong)', borderRadius: '10px', fontSize: '1.05rem', fontFamily: 'var(--font-mono)', color: 'var(--accent)', marginBottom: '0.8rem', wordBreak: 'break-all' }}>
              {claveGenerada || 'Pulsa generar clave segura'}
            </div>
            <button type="button" style={{ padding: '0.65rem 1.2rem', background: 'var(--accent)', color: '#fff', border: 'none', borderRadius: '9px', fontWeight: 600, cursor: 'pointer' }} onClick={generarPassword}>
              Generar clave de 18 caracteres
            </button>
          </div>
        )}

        {pildora.tipoModal === 'temas' && (
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(180px, 1fr))', gap: '0.75rem' }}>
            {[
              { id: 'obsidian' as TemaNeon, nombre: 'Obsidian & Ice', desc: 'Negro carbón + Azul hielo', dot: '#38bdf8' },
              { id: 'apple' as TemaNeon, nombre: 'Apple Pro Studio', desc: 'Gris espacial + Azul zafiro', dot: '#0a84ff' },
              { id: 'champagne' as TemaNeon, nombre: 'Midnight Champagne', desc: 'Medianoche + Oro sobrio', dot: '#d4af37' },
              { id: 'daylight' as TemaNeon, nombre: 'Arctic Daylight', desc: 'Modo claro limpio de día', dot: '#0284c7' },
            ].map((t) => (
              <button
                key={t.id}
                type="button"
                onClick={() => { sfx.playConfirm(); onCambiarTema(t.id); }}
                style={{
                  padding: '0.9rem',
                  background: 'var(--bg-card)',
                  border: `2px solid ${temaActual === t.id ? t.dot : 'var(--border-subtle)'}`,
                  borderRadius: '12px',
                  textAlign: 'left',
                  cursor: 'pointer',
                  fontFamily: 'var(--font-sans)'
                }}
              >
                <div style={{ display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '4px' }}>
                  <span style={{ width: '12px', height: '12px', borderRadius: '50%', backgroundColor: t.dot, display: 'inline-block' }} />
                  <strong style={{ color: 'var(--text-primary)', fontSize: '0.85rem' }}>{t.nombre}</strong>
                </div>
                <small style={{ color: 'var(--text-secondary)', fontSize: '0.72rem' }}>{t.desc}</small>
              </button>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
