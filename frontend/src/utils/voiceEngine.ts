import { getBackendUrls } from '../services/config';

export interface VozOption {
  id: string;
  nombre: string;
  motor: string;
}

class UltraVoiceEngine {
  public habilitada = true;
  public vozId: string = localStorage.getItem('harvis_voz_id') || 'es-CL-LorenzoNeural';
  public velocidad: string = localStorage.getItem('harvis_voz_vel') || '+2%';
  private audioActual: HTMLAudioElement | null = null;
  private urlActual: string | null = null;
  private ctxMono: AudioContext | null = null;
  private onSpeakingChange?: (hablando: boolean) => void;
  private seqId = 0;
  private ultimoTexto = '';
  private ultimoTs = 0;
  private reproduciendo = false;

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
    this.seqId++;
    this.reproduciendo = false;
    if (this.audioActual) {
      try {
        this.audioActual.onended = null;
        this.audioActual.onerror = null;
        this.audioActual.pause();
        this.audioActual.currentTime = 0;
        this.audioActual.src = '';
      } catch {}
      this.audioActual = null;
    }
    if (this.urlActual) {
      try {
        URL.revokeObjectURL(this.urlActual);
      } catch {}
      this.urlActual = null;
    }
    if (this.ctxMono) {
      try {
        this.ctxMono.close().catch(() => {});
      } catch {}
      this.ctxMono = null;
    }
    this.onSpeakingChange?.(false);
  }

  private reproducirEnMono(audio: HTMLAudioElement): Promise<void> {
    return new Promise<void>((resolve) => {
      let resuelto = false;
      const finalizar = () => {
        if (resuelto) return;
        resuelto = true;
        resolve();
      };

      audio.onended = finalizar;
      audio.onerror = finalizar;

      try {
        const AudioCtx =
          window.AudioContext ||
          (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
        if (AudioCtx) {
          const ctx = new AudioCtx();
          this.ctxMono = ctx;
          const source = ctx.createMediaElementSource(audio);
          const merger = ctx.createChannelMerger(1);
          source.channelCount = 1;
          source.channelCountMode = 'explicit';
          source.channelInterpretation = 'speakers';
          merger.channelCount = 1;
          merger.channelCountMode = 'explicit';
          source.connect(merger);
          merger.connect(ctx.destination);
          if (ctx.state === 'suspended') {
            ctx.resume().catch(() => {});
          }
        }
      } catch {}

      audio.play().catch(finalizar);
    });
  }

  public async hablar(textoRaw: string, forzar = false) {
    if (!this.habilitada && !forzar) return;
    const textoLimpio = (textoRaw || '').trim();
    if (!textoLimpio) return;

    const ahora = Date.now();
    if (
      textoLimpio === this.ultimoTexto &&
      (this.reproduciendo || ahora - this.ultimoTs < 2500)
    ) {
      console.log('[HARVIS-TTS] duplicado evitado:', textoLimpio);
      return;
    }

    this.detener();
    this.ultimoTexto = textoLimpio;
    this.ultimoTs = ahora;
    this.reproduciendo = true;
    const miSeq = this.seqId;

    try {
      const { apiUrl } = getBackendUrls();
      this.onSpeakingChange?.(true);

      const res = await fetch(`${apiUrl}/tts`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          texto: textoLimpio,
          voz: this.vozId,
          rate: this.velocidad,
        }),
      });

      if (!res.ok) throw new Error('Error TTS');
      if (miSeq !== this.seqId) return;

      const blob = await res.blob();
      if (blob.size === 0 || miSeq !== this.seqId) {
        this.detener();
        return;
      }

      const url = URL.createObjectURL(blob);
      const audio = new Audio(url);
      this.audioActual = audio;
      this.urlActual = url;

      const limpiar = () => {
        if (this.urlActual === url) {
          try {
            URL.revokeObjectURL(url);
          } catch {}
          this.urlActual = null;
        }
        if (this.audioActual === audio) {
          this.audioActual = null;
        }
        if (miSeq === this.seqId) {
          this.reproduciendo = false;
          this.onSpeakingChange?.(false);
        }
      };

      if (miSeq !== this.seqId) {
        limpiar();
        return;
      }

      await this.reproducirEnMono(audio);
      limpiar();
    } catch {
      if (miSeq === this.seqId) {
        this.detener();
      }
    }
  }
}

export const voice = new UltraVoiceEngine();
if (typeof window !== 'undefined') {
  (window as unknown as { harvisVoice?: UltraVoiceEngine }).harvisVoice = voice;
}