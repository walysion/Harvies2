interface CyberIconProps {
  name: string;
  size?: number;
  color?: string;
  filled?: boolean;
}

export function CyberIcon({ name, size = 20, color = '#ffffff', filled = false }: CyberIconProps) {
  const props = {
    width: size,
    height: size,
    viewBox: '0 0 24 24',
    fill: filled ? color : 'none',
    stroke: color,
    strokeWidth: 2,
    strokeLinecap: 'round' as const,
    strokeLinejoin: 'round' as const,
    style: { flexShrink: 0 }
  };

  switch (name) {
    case 'star':
      return <svg {...props}><path d="M12 2.5l2.9 5.9 6.5.9-4.7 4.6 1.1 6.5L12 17.3l-5.8 3.1 1.1-6.5-4.7-4.6 6.5-.9L12 2.5z"/></svg>;
    case 'cine':
      return <svg {...props}><rect x="2.5" y="4.5" width="19" height="15" rx="4"/><polygon points="10 9.5 15.5 12 10 14.5 10 9.5" fill={color}/></svg>;
    case 'musica':
      return <svg {...props}><path d="M9 17.5V6.5a2 2 0 0 1 1.6-1.96l7-1.4A2 2 0 0 1 20 5.1V15.5"/><circle cx="6.5" cy="17.5" r="2.5" fill={color}/><circle cx="17.5" cy="15.5" r="2.5" fill={color}/></svg>;
    case 'gaming':
      return <svg {...props}><rect x="2" y="6" width="20" height="12" rx="6"/><path d="M7 12h4M9 10v4"/><circle cx="15.5" cy="11" r="1" fill={color}/><circle cx="17.5" cy="13" r="1" fill={color}/></svg>;
    case 'dev':
      return <svg {...props}><rect x="3" y="3" width="18" height="18" rx="5"/><polyline points="9 9 6.5 12 9 15"/><polyline points="15 9 17.5 12 15 15"/><line x1="13" y1="8.5" x2="11" y2="15.5"/></svg>;
    case 'energia':
      return <svg {...props}><path d="M13 2L4 14h7l-1 8 9-12h-7l1-8z" fill={color}/></svg>;
    case 'redes':
      return <svg {...props}><path d="M21 11.5a8.38 8.38 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.38 8.38 0 0 1-3.8-.9L3 21l1.9-5.7a8.38 8.38 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.38 8.38 0 0 1 3.8-.9h.5a8.48 8.48 0 0 1 8 8v.5z"/></svg>;
    case 'estudio':
      return <svg {...props}><circle cx="12" cy="13" r="8"/><path d="M12 9v4l2.5 2.5"/><path d="M9.5 2.5h5"/></svg>;
    case 'ambiente':
      return <svg {...props}><path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z" fill={color}/></svg>;
    case 'noticias':
      return <svg {...props}><rect x="3" y="4" width="18" height="16" rx="4"/><line x1="7" y1="9" x2="17" y2="9"/><line x1="7" y1="13" x2="13" y2="13"/><line x1="7" y1="17" x2="11" y2="17"/></svg>;
    case 'finanzas':
      return <svg {...props}><rect x="3" y="3" width="18" height="18" rx="5"/><path d="M7 15l3.5-3.5 3 2.5L17 9"/><polyline points="14 9 17 9 17 12"/></svg>;
    case 'clima':
      return <svg {...props}><path d="M17.5 19H9a6.5 6.5 0 1 1 6.2-8.4A4.5 4.5 0 1 1 17.5 19Z" fill={color}/></svg>;
    case 'pantalla':
      return <svg {...props}><rect x="2.5" y="3.5" width="19" height="13" rx="3.5"/><line x1="8" y1="20.5" x2="16" y2="20.5"/><line x1="12" y1="16.5" x2="12" y2="20.5"/></svg>;
    case 'seguridad':
      return <svg {...props}><path d="M12 2.5l7.5 3.2v5.8c0 5.1-3.2 9.4-7.5 10.5-4.3-1.1-7.5-5.4-7.5-10.5V5.7L12 2.5z"/><polyline points="9 12 11 14 15.5 9.5"/></svg>;
    case 'puente':
      return <svg {...props}><rect x="6" y="2.5" width="12" height="19" rx="3.5"/><line x1="10.5" y1="18" x2="13.5" y2="18"/><path d="M9.5 10l2.5-2.5L14.5 10M12 7.5v6"/></svg>;
    case 'macros':
      return <svg {...props}><rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><rect x="14" y="14" width="7" height="7" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/></svg>;
    case 'telemetria':
      return <svg {...props}><rect x="3" y="3" width="18" height="18" rx="5"/><polyline points="6.5 12 9.5 12 11 8.5 13 15.5 14.5 12 17.5 12"/></svg>;
    case 'domotica':
      return <svg {...props}><path d="M3 10.5L12 3l9 7.5V19a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 19v-8.5z"/><path d="M9.5 21.5v-6a2.5 2.5 0 0 1 5 0v6"/></svg>;
    case 'notas':
      return <svg {...props}><rect x="4" y="2.5" width="16" height="19" rx="4"/><line x1="8" y1="8" x2="16" y2="8"/><line x1="8" y1="12" x2="16" y2="12"/><line x1="8" y1="16" x2="12.5" y2="16"/></svg>;
    case 'utilidades':
      return <svg {...props}><rect x="4" y="10.5" width="16" height="11" rx="3.5"/><path d="M8 10.5V7a4 4 0 0 1 8 0v3.5"/><circle cx="12" cy="16" r="1.3" fill={color}/></svg>;
    case 'temas':
      return <svg {...props}><circle cx="12" cy="12" r="9"/><circle cx="12" cy="8.5" r="1.4" fill={color}/><circle cx="15.5" cy="12" r="1.4" fill={color}/><circle cx="12" cy="15.5" r="1.4" fill={color}/><circle cx="8.5" cy="12" r="1.4" fill={color}/></svg>;
    case 'mic':
      return <svg {...props}><rect x="9" y="2.5" width="6" height="11" rx="3" fill={color}/><path d="M5.5 10.5a6.5 6.5 0 0 0 13 0"/><line x1="12" y1="17" x2="12" y2="21.5"/></svg>;
    case 'search':
      return <svg {...props}><circle cx="11" cy="11" r="7.5"/><line x1="20.5" y1="20.5" x2="16.3" y2="16.3"/></svg>;
    case 'volume':
      return <svg {...props}><path d="M11 5L6 9H3v6h3l5 4V5z" fill={color}/><path d="M16 9.5a4 4 0 0 1 0 5"/><path d="M18.8 6.8a8 8 0 0 1 0 10.4"/></svg>;
    default:
      return <svg {...props}><rect x="3" y="3" width="18" height="18" rx="5"/><circle cx="12" cy="12" r="3.5"/></svg>;
  }
}
