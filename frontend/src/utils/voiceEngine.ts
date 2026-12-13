import { getBackendUrls } from '../services/config';

export interface VozOption {
  id: string;
  nombre: string;
  motor: string;
}

class UltraVoiceEngine {
  public habilitada = true;
  public vozId: string = localStorage.getItem('harvis_voz_id') || 'es-ES-AlvaroNeural';
  public velocidad: string = localStorage.getItem('harvis_voz_vel') || '+2%';
  private audioActual: HTMLAudioElement | null = null;
  private onSpeakingChange?: (hablando: boolean) => void;

  public setCallback(cb: (hablando: boolean) => void) {
    this.onSpeakingChange = cb;
  }

  public setVoz(id: string) {
    this.vozId = id;
    localStorage.setItem('harvis_voz_id', id);
  }

  public setVelocidad(vel: string) {
    this.velocidad = vel;
    localStorage.setItem('harvis_voz_vel', vel);
  }

  public detener() {
    if (this.audioActual) {
      this.audioActual.pause();
      this.audioActual.src = '';
      this.audioActual = null;
    }
    this.onSpeakingChange?.(false);
  }

  public async hablar(textoRaw: string, forzar = false) {
    if (!this.habilitada && !forzar) return;
    if (!textoRaw || !textoRaw.trim()) return;

    this.detener();

    try {
      const { apiUrl } = getBackendUrls();
      this.onSpeakingChange?.(true);

      const res = await fetch(`${apiUrl}/tts`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          texto: textoRaw,
          voz: this.vozId,
          rate: this.velocidad,
        }),
      });

      if (!res.ok) throw new Error('Error TTS');

      const blob = await res.blob();
      if (blob.size === 0) {
        this.onSpeakingChange?.(false);
        return;
      }

      const url = URL.createObjectURL(blob);
      const audio = new Audio(url);
      this.audioActual = audio;

      audio.onended = () => {
        URL.revokeObjectURL(url);
        this.audioActual = null;
        this.onSpeakingChange?.(false);
      };

      audio.onerror = () => {
        URL.revokeObjectURL(url);
        this.audioActual = null;
        this.onSpeakingChange?.(false);
      };

      await audio.play();
    } catch {
      this.onSpeakingChange?.(false);
    }
  }
}

export const voice = new UltraVoiceEngine();
