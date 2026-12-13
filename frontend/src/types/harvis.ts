export type EstadoCore = 'activo' | 'escuchando' | 'pensando' | 'hablando' | 'offline';
export type TemaNeon = 'obsidian' | 'apple' | 'champagne' | 'daylight';
export type CategoriaId = 'favoritos' | 'entretenimiento' | 'productividad' | 'sistema' | 'hogar' | 'utilidades';

export interface MensajeHarvis {
  tipo: 'estado' | 'respuesta' | 'tarjeta' | 'error' | 'usuario';
  titulo?: string;
  mensaje: string;
  voz?: string;
  badge?: string;
  hora?: string;
}

export interface AccionModal {
  id: string;
  nombre: string;
  iconoId: string;
  descripcion: string;
  url?: string;
  comandoBackend?: string;
  peligroso?: boolean;
}

export interface PildoraCategoria {
  id: string;
  categoria: Exclude<CategoriaId, 'favoritos'>;
  titulo: string;
  iconoId: string;
  subtitulo: string;
  badgeVivo?: string;
  destacado?: boolean;
  tipoModal: 'links' | 'pomodoro' | 'seguridad_tools' | 'portapapeles' | 'telemetria' | 'temas' | 'notas' | 'tutoriales';
  acciones?: AccionModal[];
}

export interface ToastHud {
  id: number;
  titulo: string;
  detalle: string;
  color: string;
}
