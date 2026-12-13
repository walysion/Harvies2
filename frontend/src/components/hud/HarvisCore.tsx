import type { EstadoCore } from '../../types/harvis';
import { CyberIcon } from '../icons/CyberIcon';

interface HarvisCoreProps {
  conectado: boolean;
  estadoCore: EstadoCore;
  escuchandoVoz: boolean;
  onToggleVoz: () => void;
}

export function HarvisCore({ conectado, estadoCore, escuchandoVoz, onToggleVoz }: HarvisCoreProps) {
  const colorEstado =
    !conectado ? '#ff2a5f' :
    escuchandoVoz ? '#00ff66' :
    estadoCore === 'pensando' ? '#d946ef' :
    'var(--neon-primary)';

  const etiqueta =
    !conectado ? 'OFFLINE' :
    escuchandoVoz ? 'ESCUCHANDO...' :
    estadoCore === 'pensando' ? 'PROCESANDO...' :
    'NÚCLEO ACTIVO';

  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', margin: '1.25rem 0' }}>
      <div
        onClick={onToggleVoz}
        title="Haz clic para hablar con H.A.R.V.I.S."
        style={{
          position: 'relative',
          width: '154px',
          height: '154px',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          cursor: 'pointer'
        }}
      >
        <div
          className="ring-outer"
          style={{
            position: 'absolute',
            width: '150px',
            height: '150px',
            borderRadius: '50%',
            border: `2px dashed ${colorEstado}`,
            opacity: 0.75
          }}
        />
        <div
          className="ring-inner"
          style={{
            position: 'absolute',
            width: '122px',
            height: '122px',
            borderRadius: '50%',
            borderTop: `3px solid ${colorEstado}`,
            borderBottom: `3px solid ${colorEstado}`,
            borderLeft: '3px solid transparent',
            borderRight: '3px solid transparent'
          }}
        />
        <div
          className={conectado ? 'core-pulse' : ''}
          style={{
            width: '90px',
            height: '90px',
            borderRadius: '50%',
            border: `2px solid ${colorEstado}`,
            boxShadow: `0 0 28px ${colorEstado}66, inset 0 0 18px ${colorEstado}44`,
            display: 'flex',
            flexDirection: 'column',
            alignItems: 'center',
            justifyContent: 'center',
            backgroundColor: 'rgba(2, 6, 14, 0.94)',
            gap: '4px'
          }}
        >
          {escuchandoVoz ? (
            <div style={{ display: 'flex', alignItems: 'center', gap: '3px', height: '24px' }}>
              {[0.1, 0.3, 0.15, 0.4, 0.2].map((delay, i) => (
                <span
                  key={i}
                  style={{
                    width: '3px',
                    backgroundColor: colorEstado,
                    borderRadius: '2px',
                    animation: `eqBar 0.6s ease-in-out ${delay}s infinite`
                  }}
                />
              ))}
            </div>
          ) : (
            <CyberIcon name="mic" size={22} color={colorEstado} />
          )}
          <span style={{ color: colorEstado, fontSize: '0.58rem', fontWeight: 'bold', letterSpacing: '1.5px' }}>
            {escuchandoVoz ? 'VOZ ON' : 'HABLAR'}
          </span>
        </div>
      </div>

      <div style={{ marginTop: '0.65rem', fontSize: '0.72rem', letterSpacing: '2px', color: colorEstado, fontWeight: 'bold' }}>
        {etiqueta}
      </div>
    </div>
  );
}
