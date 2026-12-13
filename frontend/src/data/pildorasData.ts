import type { PildoraCategoria, CategoriaId } from '../types/harvis';

export interface InfoCategoria {
  id: CategoriaId;
  nombre: string;
  iconoId: string;
  color: string;
}

export const CATEGORIAS_HUD: InfoCategoria[] = [
  { id: 'favoritos', nombre: 'FIJADOS', iconoId: 'star', color: '#38bdf8' },
  { id: 'entretenimiento', nombre: 'MEDIA & OCIO', iconoId: 'cine', color: '#d946ef' },
  { id: 'productividad', nombre: 'DEV & FINANZAS', iconoId: 'dev', color: '#10b981' },
  { id: 'sistema', nombre: 'HOST & RED', iconoId: 'seguridad', color: '#f59e0b' },
  { id: 'hogar', nombre: 'HOGAR & MÓVIL', iconoId: 'domotica', color: '#0ea5e9' },
  { id: 'utilidades', nombre: 'NÚCLEO & GUÍAS', iconoId: 'temas', color: '#a855f7' },
];

export const PILDORAS_HARVIS: PildoraCategoria[] = [
  // ENTRETENIMIENTO
  {
    id: 'cine',
    categoria: 'entretenimiento',
    titulo: 'CINE & STREAMING',
    iconoId: 'cine',
    subtitulo: 'Netflix, Prime, Max, Disney+ y YouTube',
    badgeVivo: '4K HDR',
    tipoModal: 'links',
    acciones: [
      { id: 'netflix', nombre: 'Netflix', iconoId: 'cine', descripcion: 'Lanzar catálogo Netflix', url: 'https://www.netflix.com', comandoBackend: 'abrir_web:https://www.netflix.com' },
      { id: 'prime', nombre: 'Prime Video', iconoId: 'cine', descripcion: 'Amazon Prime Video', url: 'https://www.primevideo.com', comandoBackend: 'abrir_web:https://www.primevideo.com' },
      { id: 'max', nombre: 'Max (HBO)', iconoId: 'cine', descripcion: 'Series y estrenos Max', url: 'https://play.max.com', comandoBackend: 'abrir_web:https://play.max.com' },
      { id: 'disney', nombre: 'Disney+', iconoId: 'cine', descripcion: 'Marvel, Star Wars y Pixar', url: 'https://www.disneyplus.com', comandoBackend: 'abrir_web:https://www.disneyplus.com' },
      { id: 'crunchy', nombre: 'Crunchyroll', iconoId: 'cine', descripcion: 'Anime simulcast', url: 'https://www.crunchyroll.com', comandoBackend: 'abrir_web:https://www.crunchyroll.com' },
      { id: 'youtube', nombre: 'YouTube', iconoId: 'cine', descripcion: 'Videos y transmisiones', url: 'https://www.youtube.com', comandoBackend: 'abrir_web:https://www.youtube.com' },
    ],
  },
  {
    id: 'musica',
    categoria: 'entretenimiento',
    titulo: 'AUDIO & MÚSICA',
    iconoId: 'musica',
    subtitulo: 'Spotify, YT Music, Lo-Fi y control HID',
    badgeVivo: 'HID SYNC',
    tipoModal: 'links',
    acciones: [
      { id: 'spotify', nombre: 'Spotify', iconoId: 'musica', descripcion: 'Reproductor Spotify Web', url: 'https://open.spotify.com', comandoBackend: 'abrir_web:https://open.spotify.com' },
      { id: 'ytmusic', nombre: 'YouTube Music', iconoId: 'musica', descripcion: 'Streaming musical', url: 'https://music.youtube.com', comandoBackend: 'abrir_web:https://music.youtube.com' },
      { id: 'lofi', nombre: 'Frecuencia Lo-Fi', iconoId: 'musica', descripcion: 'Canal de concentración', url: 'https://www.youtube.com/watch?v=jfKfPfyJRdk', comandoBackend: 'abrir_web:https://www.youtube.com/watch?v=jfKfPfyJRdk' },
      { id: 'playpause', nombre: 'Play / Pausa', iconoId: 'musica', descripcion: 'Alternar pista en PC', comandoBackend: 'media:play_pause' },
      { id: 'next', nombre: 'Siguiente Pista', iconoId: 'musica', descripcion: 'Avanzar canción', comandoBackend: 'media:next' },
      { id: 'mute', nombre: 'Silenciar Host', iconoId: 'volume', descripcion: 'Mute maestro Windows', comandoBackend: 'media:mute' },
    ],
  },
  {
    id: 'gaming',
    categoria: 'entretenimiento',
    titulo: 'GAMING HUB',
    iconoId: 'gaming',
    subtitulo: 'Steam, Epic, Discord y Modo Turbo GPU',
    tipoModal: 'links',
    acciones: [
      { id: 'steam', nombre: 'Steam', iconoId: 'gaming', descripcion: 'Biblioteca Steam', url: 'https://store.steampowered.com', comandoBackend: 'app:steam' },
      { id: 'epic', nombre: 'Epic Games', iconoId: 'gaming', descripcion: 'Epic Launcher', url: 'https://store.epicgames.com', comandoBackend: 'app:epic' },
      { id: 'discord', nombre: 'Discord', iconoId: 'redes', descripcion: 'Comunicaciones de voz', url: 'https://discord.com/app', comandoBackend: 'abrir_web:https://discord.com/app' },
      { id: 'boost', nombre: 'Modo Turbo', iconoId: 'energia', descripcion: 'Liberar memoria en segundo plano', comandoBackend: 'sistema:modo_turbo' },
    ],
  },
  {
    id: 'redes',
    categoria: 'entretenimiento',
    titulo: 'COMUNICACIONES',
    iconoId: 'redes',
    subtitulo: 'WhatsApp Web, Telegram, Instagram y X',
    tipoModal: 'links',
    acciones: [
      { id: 'wa', nombre: 'WhatsApp Web', iconoId: 'redes', descripcion: 'Enlace móvil activo', url: 'https://web.whatsapp.com', comandoBackend: 'abrir_web:https://web.whatsapp.com' },
      { id: 'tg', nombre: 'Telegram', iconoId: 'redes', descripcion: 'Canal encriptado', url: 'https://web.telegram.org', comandoBackend: 'abrir_web:https://web.telegram.org' },
      { id: 'ig', nombre: 'Instagram', iconoId: 'redes', descripcion: 'Feed social', url: 'https://www.instagram.com', comandoBackend: 'abrir_web:https://www.instagram.com' },
      { id: 'x', nombre: 'X / Red Global', iconoId: 'redes', descripcion: 'Noticias en tiempo real', url: 'https://x.com', comandoBackend: 'abrir_web:https://x.com' },
    ],
  },

  // PRODUCTIVIDAD & DEV
  {
    id: 'dev',
    categoria: 'productividad',
    titulo: 'WORKSPACE DEV',
    iconoId: 'dev',
    subtitulo: 'GitHub, Gemini, ChatGPT, VS Code y Docker',
    badgeVivo: 'DOCKER ON',
    tipoModal: 'links',
    acciones: [
      { id: 'github', nombre: 'GitHub', iconoId: 'dev', descripcion: 'Repositorios y despliegues', url: 'https://github.com', comandoBackend: 'abrir_web:https://github.com' },
      { id: 'gemini', nombre: 'Gemini AI', iconoId: 'dev', descripcion: 'Núcleo cognitivo Google', url: 'https://gemini.google.com', comandoBackend: 'abrir_web:https://gemini.google.com' },
      { id: 'chatgpt', nombre: 'ChatGPT', iconoId: 'dev', descripcion: 'Terminal OpenAI', url: 'https://chatgpt.com', comandoBackend: 'abrir_web:https://chatgpt.com' },
      { id: 'vscode', nombre: 'VS Code', iconoId: 'dev', descripcion: 'Abrir IDE en host', comandoBackend: 'app:vscode' },
      { id: 'docker', nombre: 'Contenedores', iconoId: 'telemetria', descripcion: 'Auditar estado Docker', comandoBackend: 'sistema:docker_ps' },
    ],
  },
  {
    id: 'estudio',
    categoria: 'productividad',
    titulo: 'ENFOQUE POMODORO',
    iconoId: 'estudio',
    subtitulo: 'Temporizador táctico de alta concentración',
    badgeVivo: '25:00',
    tipoModal: 'pomodoro',
  },
  {
    id: 'finanzas',
    categoria: 'productividad',
    titulo: 'MERCADOS & UF',
    iconoId: 'finanzas',
    subtitulo: 'Banco Central Chile, TradingView y Cripto',
    tipoModal: 'links',
    acciones: [
      { id: 'bc', nombre: 'Banco Central', iconoId: 'finanzas', descripcion: 'UF, UTM y Dólar observado', url: 'https://si3.bcentral.cl/Indicadoressiete/secure/Indicadoresdiarios.aspx', comandoBackend: 'abrir_web:https://si3.bcentral.cl/Indicadoressiete/secure/Indicadoresdiarios.aspx' },
      { id: 'tv', nombre: 'TradingView', iconoId: 'finanzas', descripcion: 'Gráficos técnicos', url: 'https://es.tradingview.com', comandoBackend: 'abrir_web:https://es.tradingview.com' },
      { id: 'cripto', nombre: 'Cripto Mercado', iconoId: 'finanzas', descripcion: 'Cotización en vivo', url: 'https://www.binance.com/es/markets', comandoBackend: 'abrir_web:https://www.binance.com/es/markets' },
    ],
  },
  {
    id: 'noticias',
    categoria: 'productividad',
    titulo: 'RADAR NOTICIAS',
    iconoId: 'noticias',
    subtitulo: 'BioBioChile, Xataka Tech y Hacker News',
    tipoModal: 'links',
    acciones: [
      { id: 'biobio', nombre: 'BioBioChile', iconoId: 'noticias', descripcion: 'Cobertura nacional', url: 'https://www.biobiochile.cl', comandoBackend: 'abrir_web:https://www.biobiochile.cl' },
      { id: 'xataka', nombre: 'Xataka Tech', iconoId: 'noticias', descripcion: 'Innovación y ciencia', url: 'https://www.xataka.com', comandoBackend: 'abrir_web:https://www.xataka.com' },
      { id: 'hn', nombre: 'Hacker News', iconoId: 'dev', descripcion: 'Ingeniería y software', url: 'https://news.ycombinator.com', comandoBackend: 'abrir_web:https://news.ycombinator.com' },
    ],
  },

  // SISTEMA & RED
  {
    id: 'telemetria',
    categoria: 'sistema',
    titulo: 'TELEMETRÍA CORE',
    iconoId: 'telemetria',
    subtitulo: 'Diagnóstico en vivo de nodos, CPU y latencia',
    badgeVivo: '12ms',
    tipoModal: 'telemetria',
  },
  {
    id: 'energia',
    categoria: 'sistema',
    titulo: 'ENERGÍA HOST',
    iconoId: 'energia',
    subtitulo: 'Bloquear PC, suspender o apagar en 60m',
    tipoModal: 'links',
    acciones: [
      { id: 'lock', nombre: 'Bloquear PC', iconoId: 'seguridad', descripcion: 'Bloquear sesión Windows', comandoBackend: 'energia:bloquear', peligroso: true },
      { id: 'sleep', nombre: 'Suspender', iconoId: 'ambiente', descripcion: 'Modo reposo energético', comandoBackend: 'energia:suspender', peligroso: true },
      { id: 'timer60', nombre: 'Apagar en 60m', iconoId: 'estudio', descripcion: 'Temporizador de apagado', comandoBackend: 'energia:apagar_60', peligroso: true },
      { id: 'cancel', nombre: 'Abortar Apagado', iconoId: 'seguridad', descripcion: 'Cancelar temporizador', comandoBackend: 'energia:cancelar' },
    ],
  },
  {
    id: 'pantalla',
    categoria: 'sistema',
    titulo: 'CONTROL DISPLAY',
    iconoId: 'pantalla',
    subtitulo: 'Mostrar escritorio, captura y pantalla completa',
    tipoModal: 'links',
    acciones: [
      { id: 'min', nombre: 'Mostrar Escritorio', iconoId: 'pantalla', descripcion: 'Minimizar ventanas abiertas', comandoBackend: 'pantalla:minimizar_todo' },
      { id: 'cap', nombre: 'Captura Remota', iconoId: 'pantalla', descripcion: 'Snapshot de pantalla PC', comandoBackend: 'pantalla:captura' },
      { id: 'f11', nombre: 'Pantalla Completa', iconoId: 'pantalla', descripcion: 'Alternar modo inmersivo', comandoBackend: 'pantalla:f11' },
    ],
  },
  {
    id: 'seguridad',
    categoria: 'sistema',
    titulo: 'CIBERSEGURIDAD',
    iconoId: 'seguridad',
    subtitulo: 'Test velocidad fibra, escaneo LAN y firewall',
    tipoModal: 'links',
    acciones: [
      { id: 'fast', nombre: 'Test Fibra / Ping', iconoId: 'telemetria', descripcion: 'Medir ancho de banda', url: 'https://fast.com', comandoBackend: 'abrir_web:https://fast.com' },
      { id: 'lan', nombre: 'Auditoría Red LAN', iconoId: 'seguridad', descripcion: 'Detectar equipos conectados', comandoBackend: 'red:escanear_lan' },
      { id: 'fw', nombre: 'Estado Firewall', iconoId: 'seguridad', descripcion: 'Verificar puertos activos', comandoBackend: 'seguridad:firewall' },
    ],
  },

  // HOGAR & MÓVIL
  {
    id: 'puente',
    categoria: 'hogar',
    titulo: 'PUENTE PC ↔ MÓVIL',
    iconoId: 'puente',
    subtitulo: 'Portapapeles sincronizado entre dispositivos',
    badgeVivo: 'LIVE SYNC',
    tipoModal: 'portapapeles',
  },
  {
    id: 'domotica',
    categoria: 'hogar',
    titulo: 'DOMÓTICA HOGAR',
    iconoId: 'domotica',
    subtitulo: 'Iluminación, Smart TV y climatización IoT',
    tipoModal: 'links',
    acciones: [
      { id: 'lon', nombre: 'Activar Luces', iconoId: 'energia', descripcion: 'Encender iluminación', comandoBackend: 'domotica:luces_on' },
      { id: 'loff', nombre: 'Apagar Luces', iconoId: 'ambiente', descripcion: 'Modo oscuridad total', comandoBackend: 'domotica:luces_off' },
      { id: 'tv', nombre: 'Smart TV', iconoId: 'pantalla', descripcion: 'Vincular pantalla sala', comandoBackend: 'domotica:tv_on' },
    ],
  },
  {
    id: 'ambiente',
    categoria: 'hogar',
    titulo: 'ESCENAS AMBIENTE',
    iconoId: 'ambiente',
    subtitulo: 'Protocolos Cine, Trabajo y Limpieza',
    tipoModal: 'links',
    acciones: [
      { id: 'esc_cine', nombre: 'Protocolo Cine', iconoId: 'cine', descripcion: 'Abrir Netflix + Modo oscuro', url: 'https://www.netflix.com', comandoBackend: 'macro:modo_cine' },
      { id: 'esc_work', nombre: 'Protocolo Trabajo', iconoId: 'dev', descripcion: 'GitHub + Audio Lo-Fi', comandoBackend: 'macro:modo_trabajo' },
      { id: 'esc_clean', nombre: 'Purga Temporal', iconoId: 'macros', descripcion: 'Limpiar caché del sistema', comandoBackend: 'macro:limpiar_temp' },
    ],
  },
  {
    id: 'clima',
    categoria: 'hogar',
    titulo: 'SATÉLITE CLIMA',
    iconoId: 'clima',
    subtitulo: 'Radar Windy y pronóstico MeteoChile',
    tipoModal: 'links',
    acciones: [
      { id: 'windy', nombre: 'Radar Windy', iconoId: 'clima', descripcion: 'Mapa atmosférico global', url: 'https://www.windy.com', comandoBackend: 'abrir_web:https://www.windy.com' },
      { id: 'meteo', nombre: 'MeteoChile', iconoId: 'clima', descripcion: 'Pronóstico oficial', url: 'https://www.meteochile.gob.cl', comandoBackend: 'abrir_web:https://www.meteochile.gob.cl' },
    ],
  },

  // UTILIDADES & GUÍAS
  {
    id: 'tutoriales',
    categoria: 'utilidades',
    titulo: 'TUTORIALES & GUÍAS',
    iconoId: 'noticias',
    subtitulo: 'Guías paso a paso: Móvil IP, Agente PC, Voz e IA',
    badgeVivo: 'GUÍAS',
    tipoModal: 'tutoriales',
  },
  {
    id: 'notas',
    categoria: 'utilidades',
    titulo: 'BÓVEDA DE NOTAS',
    iconoId: 'notas',
    subtitulo: 'Apuntes compartidos con lectura en voz alta',
    badgeVivo: 'SQLITE',
    tipoModal: 'notas',
  },
  {
    id: 'utilidades',
    categoria: 'utilidades',
    titulo: 'GENERADOR CLAVES',
    iconoId: 'utilidades',
    subtitulo: 'Contraseñas criptográficas de 18 caracteres',
    tipoModal: 'seguridad_tools',
  },
  {
    id: 'temas',
    categoria: 'utilidades',
    titulo: 'TEMAS VISUALES',
    iconoId: 'temas',
    subtitulo: 'Obsidian, Apple Pro, Champagne y Daylight',
    tipoModal: 'temas',
  },
];
