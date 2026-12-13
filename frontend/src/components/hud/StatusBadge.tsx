interface StatusBadgeProps {
  estado: string;
  conectado: boolean;
}

export function StatusBadge({ estado, conectado }: StatusBadgeProps) {
  return (
    <div style={{
      border: '1px solid #00f0ff',
      padding: '10px 20px',
      color: conectado ? '#00f0ff' : '#ff4d4d',
      fontFamily: 'monospace',
      letterSpacing: '2px',
      backgroundColor: 'rgba(0, 240, 255, 0.05)',
      display: 'inline-block'
    }}>
      ● {estado}
    </div>
  );
}
