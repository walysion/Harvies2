interface QuickActionsProps {
  onSelectComando: (cmd: string) => void;
}

const ACCIONES = [
  { label: 'DIAGNÓSTICO', cmd: 'diagnóstico completo del sistema' },
  { label: 'AGENDA', cmd: 'revisar agenda de hoy' },
  { label: 'DOMÓTICA', cmd: 'estado de dispositivos' },
  { label: 'MEMORIA', cmd: 'resumen de memoria' },
  { label: 'ENERGÍA', cmd: 'estado de energía y recursos' },
];

export function QuickActions({ onSelectComando }: QuickActionsProps) {
  return (
    <div style={{ display: 'flex', flexWrap: 'wrap', gap: '0.55rem', marginBottom: '1rem', justifyContent: 'center' }}>
      {ACCIONES.map((a) => (
        <button
          key={a.label}
          type="button"
          className="neon-btn"
          onClick={() => onSelectComando(a.cmd)}
          style={{
            padding: '0.5rem 0.95rem',
            borderRadius: '6px',
            fontFamily: 'monospace',
            fontSize: '0.78rem',
            letterSpacing: '1px'
          }}
        >
          ⚡ {a.label}
        </button>
      ))}
    </div>
  );
}
