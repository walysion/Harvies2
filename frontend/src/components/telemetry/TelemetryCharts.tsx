import { useState, useEffect, useRef } from 'react';

export function useSmoothNumber(target: number, durationMs = 310): number {
  const [current, setCurrent] = useState(target);
  const currentRef = useRef(target);

  useEffect(() => {
    const startVal = currentRef.current;
    const diff = target - startVal;
    if (Math.abs(diff) < 0.05) {
      currentRef.current = target;
      setCurrent(target);
      return;
    }

    let rafId: number;
    const startTime = performance.now();

    const step = (now: number) => {
      const elapsed = now - startTime;
      const t = Math.min(1, elapsed / durationMs);
      // Ease-out cubic para frenado organico y fluido
      const eased = 1 - Math.pow(1 - t, 3);
      const nextVal = startVal + diff * eased;
      currentRef.current = nextVal;
      setCurrent(nextVal);
      if (t < 1) {
        rafId = requestAnimationFrame(step);
      }
    };

    rafId = requestAnimationFrame(step);
    return () => cancelAnimationFrame(rafId);
  }, [target, durationMs]);

  return current;
}

function buildSmoothBezierPath(coords: { x: number; y: number }[]): string {
  if (coords.length === 0) return '';
  if (coords.length === 1) return `M ${coords[0].x} ${coords[0].y}`;

  let d = `M ${coords[0].x} ${coords[0].y}`;
  for (let i = 0; i < coords.length - 1; i++) {
    const p0 = coords[i];
    const p1 = coords[i + 1];
    const cpx1 = (p0.x + (p1.x - p0.x) * 0.45).toFixed(1);
    const cpx2 = (p0.x + (p1.x - p0.x) * 0.55).toFixed(1);
    d += ` C ${cpx1} ${p0.y}, ${cpx2} ${p1.y}, ${p1.x} ${p1.y}`;
  }
  return d;
}

export function AreaChart({
  valores,
  valoresSecundarios,
  color,
  colorSec,
  maxVal = 100,
  idGrad,
}: {
  valores: number[];
  valoresSecundarios?: number[];
  color: string;
  colorSec?: string;
  maxVal?: number;
  idGrad: string;
}) {
  const ancho = 280;
  const alto = 62;
  const pts = valores.length > 1 ? valores : [0, 0];
  const stepX = ancho / Math.max(1, pts.length - 1);

  const coords = pts.map((v, i) => {
    const ratio = Math.max(0, Math.min(1, v / Math.max(1, maxVal)));
    return {
      x: Number((i * stepX).toFixed(1)),
      y: Number((alto - ratio * (alto - 14) - 7).toFixed(1)),
    };
  });

  const pathLinea = buildSmoothBezierPath(coords);
  const pathArea = `${pathLinea} L ${ancho} ${alto} L 0 ${alto} Z`;
  const ultimo = coords[coords.length - 1] || { x: ancho, y: alto / 2 };

  const pathLinea2 =
    valoresSecundarios && valoresSecundarios.length > 1
      ? buildSmoothBezierPath(
          valoresSecundarios.map((v, i) => {
            const ratio = Math.max(0, Math.min(1, v / Math.max(1, maxVal)));
            return {
              x: Number((i * stepX).toFixed(1)),
              y: Number((alto - ratio * (alto - 14) - 7).toFixed(1)),
            };
          })
        )
      : null;

  return (
    <svg viewBox={`0 0 ${ancho} ${alto}`} preserveAspectRatio="none" style={{ width: '100%', height: '62px', display: 'block', overflow: 'visible' }}>
      <defs>
        <linearGradient id={idGrad} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor={color} stopOpacity="0.42" />
          <stop offset="100%" stopColor={color} stopOpacity="0.01" />
        </linearGradient>
      </defs>

      <line x1="0" y1={alto * 0.25} x2={ancho} y2={alto * 0.25} stroke="rgba(255,255,255,0.05)" strokeWidth="1" />
      <line x1="0" y1={alto * 0.5} x2={ancho} y2={alto * 0.5} stroke="rgba(255,255,255,0.05)" strokeWidth="1" />
      <line x1="0" y1={alto * 0.75} x2={ancho} y2={alto * 0.75} stroke="rgba(255,255,255,0.05)" strokeWidth="1" />

      <path d={pathArea} fill={`url(#${idGrad})`} />
      <path
        d={pathLinea}
        fill="none"
        stroke={color}
        strokeWidth="2.4"
        strokeLinecap="round"
        style={{ transition: 'stroke 0.6s ease' }}
      />
      {pathLinea2 && colorSec && (
        <path
          d={pathLinea2}
          fill="none"
          stroke={colorSec}
          strokeWidth="1.7"
          strokeDasharray="3 3"
          strokeLinecap="round"
        />
      )}

      {/* Punto vivo con transicion suave de posicion */}
      <g style={{ transform: `translate(${ultimo.x}px, ${ultimo.y}px)`, transition: 'transform 0.31s linear(0.22, 1, 0.36, 1)' }}>
        <circle cx="0" cy="0" r="5" fill={color} opacity="0.28" />
        <circle cx="0" cy="0" r="2.7" fill="#ffffff" stroke={color} strokeWidth="1.6" />
      </g>
    </svg>
  );
}

export function RadialGauge({
  valor,
  label,
  sublabel,
  color,
}: {
  valor: number;
  label: string;
  sublabel: string;
  color: string;
}) {
  const smoothVal = useSmoothNumber(valor, 310);
  const pct = Math.max(0, Math.min(100, smoothVal));
  const r = 32;
  const circ = 2 * Math.PI * r;
  const offset = circ - (pct / 100) * circ;
  const ticks = [0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330];

  return (
    <div
      style={{
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        justifyContent: 'center',
        background: 'linear-gradient(180deg, #101725 0%, #0b101b 100%)',
        border: '1px solid #1e293b',
        borderRadius: '12px',
        padding: '0.52rem',
        fontVariantNumeric: 'tabular-nums',
      }}
    >
      <div style={{ position: 'relative', width: '78px', height: '78px', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        <svg width="78" height="78" viewBox="0 0 78 78">
          {ticks.map((deg) => (
            <line
              key={deg}
              x1="39"
              y1="3"
              x2="39"
              y2="6.5"
              stroke="#334155"
              strokeWidth="1.2"
              transform={`rotate(${deg} 39 39)`}
            />
          ))}
          <g style={{ transform: 'rotate(-90deg)', transformOrigin: '39px 39px' }}>
            <circle cx="39" cy="39" r={r} fill="none" stroke="#1e293b" strokeWidth="6" />
            <circle
              cx="39"
              cy="39"
              r={r}
              fill="none"
              stroke={color}
              strokeWidth="6"
              strokeDasharray={circ}
              strokeDashoffset={offset}
              strokeLinecap="round"
              style={{ transition: 'stroke 0.6s ease' }}
            />
          </g>
        </svg>
        <div style={{ position: 'absolute', fontSize: '0.88rem', fontWeight: 800, color: '#f8fafc' }}>
          {Math.round(pct)}%
        </div>
      </div>
      <div style={{ fontSize: '0.68rem', fontWeight: 700, color: '#e2e8f0', marginTop: '2px' }}>{label}</div>
      <div style={{ fontSize: '0.61rem', color: '#94a3b8' }}>{sublabel}</div>
    </div>
  );
}