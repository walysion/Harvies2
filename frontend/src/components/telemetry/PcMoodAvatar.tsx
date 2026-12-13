interface PcMoodAvatarProps {
  hostActivo: boolean;
  cpuPct: number;
  gpuPct: number;
  ramPct: number;
  tempMax: number;
  simularTurbo: boolean;
}

type EstadoAnimo = 'desconectado' | 'acalorado' | 'cansado' | 'concentrado' | 'feliz';

export function PcMoodAvatar({
  hostActivo,
  cpuPct,
  gpuPct,
  ramPct,
  tempMax,
  simularTurbo,
}: PcMoodAvatarProps) {
  let estado: EstadoAnimo = 'feliz';

  if (!hostActivo) {
    estado = 'desconectado';
  } else if (simularTurbo || tempMax >= 76) {
    estado = 'acalorado';
  } else if (ramPct >= 85) {
    estado = 'cansado';
  } else if (cpuPct >= 50 || gpuPct >= 50) {
    estado = 'concentrado';
  } else {
    estado = 'feliz';
  }

  const config: Record<
    EstadoAnimo,
    {
      color: string;
      bg: string;
      titulo: string;
      frase: string;
    }
  > = {
    feliz: {
      color: '#10b981',
      bg: 'rgba(16, 185, 129, 0.12)',
      titulo: 'ESTADO: FELIZ Y FRESCO',
      frase: 'Temperaturas bajas y rendimiento impecable',
    },
    concentrado: {
      color: '#38bdf8',
      bg: 'rgba(56, 189, 248, 0.12)',
      titulo: 'ESTADO: MODO POTENCIA',
      frase: 'Procesando carga grÃ¡fica y multitarea',
    },
    cansado: {
      color: '#f59e0b',
      bg: 'rgba(245, 158, 11, 0.13)',
      titulo: 'ESTADO: RAM EXIGIDA',
      frase: 'Poca memoria libre, considera liberar RAM',
    },
    acalorado: {
      color: '#ef4444',
      bg: 'rgba(239, 68, 68, 0.16)',
      titulo: 'ESTADO: ACALORADO',
      frase: 'Alta temperatura interna, turbinas al mÃ¡ximo',
    },
    desconectado: {
      color: '#94a3b8',
      bg: 'rgba(148, 163, 184, 0.10)',
      titulo: 'ESTADO: TRISTE / SIN SEÃ‘AL',
      frase: 'Esperando conexiÃ³n con el puente Windows',
    },
  };

  const actual = config[estado];

  return (
    <div
      style={{
        display: 'flex',
        alignItems: 'center',
        gap: '0.75rem',
        padding: '0.58rem 0.8rem',
        borderRadius: '13px',
        background: actual.bg,
        border: `1px solid ${actual.color}`,
        transition: 'all 0.45s ease',
      }}
    >
      <style>{`
        @keyframes harvisSweatDrop {
          0% { transform: translateY(0px); opacity: 0.95; }
          80% { opacity: 0.85; }
          100% { transform: translateY(14px); opacity: 0; }
        }
        @keyframes harvisAvatarFloat {
          0%, 100% { transform: translateY(0px); }
          50% { transform: translateY(-2.5px); }
        }
        @keyframes harvisHotShake {
          0%, 100% { transform: translateX(0px); }
          25% { transform: translateX(-1.5px); }
          75% { transform: translateX(1.5px); }
        }
      `}</style>

      {/* Rostro SVG Animado segun estado termico y carga */}
      <div
        style={{
          width: '54px',
          height: '54px',
          flexShrink: 0,
          animation:
            estado === 'acalorado'
              ? 'harvisHotShake 0.35s ease-in-out infinite'
              : 'harvisAvatarFloat 2.8s ease-in-out infinite',
        }}
      >
        <svg viewBox="0 0 80 80" style={{ width: '100%', height: '100%', display: 'block' }}>
          {/* Halo exterior */}
          <circle cx="40" cy="40" r="36" fill="#090e18" stroke={actual.color} strokeWidth="3" />
          <circle cx="40" cy="40" r="31" fill="none" stroke={actual.color} strokeWidth="1" opacity="0.35" strokeDasharray="4 3" />

          {/* Mejillas sonrojadas cuando esta acalorado o feliz */}
          {(estado === 'acalorado' || estado === 'feliz') && (
            <>
              <ellipse
                cx="22"
                cy="45"
                rx="6"
                ry="3.5"
                fill={estado === 'acalorado' ? '#ef4444' : '#10b981'}
                opacity={estado === 'acalorado' ? '0.55' : '0.28'}
              />
              <ellipse
                cx="58"
                cy="45"
                rx="6"
                ry="3.5"
                fill={estado === 'acalorado' ? '#ef4444' : '#10b981'}
                opacity={estado === 'acalorado' ? '0.55' : '0.28'}
              />
            </>
          )}

          {/* EXPRESION 1: FELIZ */}
          {estado === 'feliz' && (
            <>
              {/* Ojos arqueados alegres */}
              <path d="M 22 35 Q 28 27, 34 35" fill="none" stroke="#10b981" strokeWidth="3.2" strokeLinecap="round" />
              <path d="M 46 35 Q 52 27, 58 35" fill="none" stroke="#10b981" strokeWidth="3.2" strokeLinecap="round" />
              {/* Sonrisa amplia */}
              <path d="M 26 48 Q 40 61, 54 48" fill="none" stroke="#10b981" strokeWidth="3.4" strokeLinecap="round" />
            </>
          )}

          {/* EXPRESION 2: CONCENTRADO / POTENCIA */}
          {estado === 'concentrado' && (
            <>
              {/* Visor tactico / ojos enfocados */}
              <rect x="20" y="29" width="15" height="9" rx="4" fill="#38bdf8" />
              <rect x="45" y="29" width="15" height="9" rx="4" fill="#38bdf8" />
              <line x1="20" y1="26" x2="35" y2="28" stroke="#38bdf8" strokeWidth="2.4" strokeLinecap="round" />
              <line x1="60" y1="26" x2="45" y2="28" stroke="#38bdf8" strokeWidth="2.4" strokeLinecap="round" />
              {/* Sonrisa confiada */}
              <path d="M 29 50 Q 40 55, 51 49" fill="none" stroke="#38bdf8" strokeWidth="3" strokeLinecap="round" />
            </>
          )}

          {/* EXPRESION 3: CANSADO / RAM EXIGIDA */}
          {estado === 'cansado' && (
            <>
              {/* Ojos semi cerrados */}
              <line x1="21" y1="33" x2="34" y2="35" stroke="#f59e0b" strokeWidth="3" strokeLinecap="round" />
              <path d="M 22 35 A 5.5 5.5 0 0 0 33 35" fill="#f59e0b" />
              <line x1="59" y1="33" x2="46" y2="35" stroke="#f59e0b" strokeWidth="3" strokeLinecap="round" />
              <path d="M 47 35 A 5.5 5.5 0 0 0 58 35" fill="#f59e0b" />
              {/* Boca ondulada de cansancio */}
              <path d="M 28 52 Q 34 48, 40 52 Q 46 56, 52 52" fill="none" stroke="#f59e0b" strokeWidth="2.8" strokeLinecap="round" />
            </>
          )}

          {/* EXPRESION 4: ACALORADO (CON GOTAS DE SUDOR ANIMADAS) */}
          {estado === 'acalorado' && (
            <>
              {/* Ojos apretados (> <) */}
              <path d="M 22 29 L 33 34 L 22 39" fill="none" stroke="#ef4444" strokeWidth="3.2" strokeLinecap="round" strokeLinejoin="round" />
              <path d="M 58 29 L 47 34 L 58 39" fill="none" stroke="#ef4444" strokeWidth="3.2" strokeLinecap="round" strokeLinejoin="round" />
              {/* Boca abierta jadeando */}
              <ellipse cx="40" cy="52" rx="9" ry="6.5" fill="rgba(239, 68, 68, 0.25)" stroke="#ef4444" strokeWidth="2.8" />
              {/* Gotas de sudor cayendo */}
              <path
                d="M 63 20 C 66 25, 66 29, 63 29 C 60 29, 60 25, 63 20 Z"
                fill="#38bdf8"
                style={{ animation: 'harvisSweatDrop 1.1s ease-in infinite' }}
              />
              <path
                d="M 16 24 C 18.5 28, 18.5 31, 16 31 C 13.5 31, 13.5 28, 16 24 Z"
                fill="#38bdf8"
                style={{ animation: 'harvisSweatDrop 1.4s ease-in 0.4s infinite' }}
              />
            </>
          )}

          {/* EXPRESION 5: TRISTE / DESCONECTADO */}
          {estado === 'desconectado' && (
            <>
              {/* Cejas tristes y ojos apagados */}
              <line x1="21" y1="29" x2="33" y2="25" stroke="#94a3b8" strokeWidth="2.4" strokeLinecap="round" />
              <line x1="59" y1="29" x2="47" y2="25" stroke="#94a3b8" strokeWidth="2.4" strokeLinecap="round" />
              <circle cx="28" cy="35" r="3.5" fill="#94a3b8" />
              <circle cx="52" cy="35" r="3.5" fill="#94a3b8" />
              {/* Boca triste invertida */}
              <path d="M 27 56 Q 40 45, 53 56" fill="none" stroke="#94a3b8" strokeWidth="3.2" strokeLinecap="round" />
            </>
          )}
        </svg>
      </div>

      {/* Texto Descriptivo del Animo */}
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: '0.74rem', fontWeight: 800, color: actual.color, letterSpacing: '0.05em' }}>
          {actual.titulo}
        </div>
        <div style={{ fontSize: '0.68rem', color: '#e2e8f0', marginTop: '2px', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
          {actual.frase}
        </div>
      </div>
    </div>
  );
}