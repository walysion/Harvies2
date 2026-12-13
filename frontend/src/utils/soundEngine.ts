class SoundEngine {
  private ctx: AudioContext | null = null;
  public habilitado = true;

  private getContext() {
    if (!this.ctx && typeof window !== 'undefined') {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      this.ctx = new AudioCtx();
    }
    return this.ctx;
  }

  public playBlip(freq = 880, duration = 0.06, type: OscillatorType = 'sine') {
    if (!this.habilitado) return;
    try {
      const ctx = this.getContext();
      if (!ctx) return;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = type;
      osc.frequency.setValueAtTime(freq, ctx.currentTime);
      osc.frequency.exponentialRampToValueAtTime(freq * 1.35, ctx.currentTime + duration);

      gain.gain.setValueAtTime(0.06, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + duration);

      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start();
      osc.stop(ctx.currentTime + duration);
    } catch {
      // Ignorar si el navegador bloquea audio antes de interacción
    }
  }

  public playConfirm() {
    this.playBlip(540, 0.07, 'triangle');
    setTimeout(() => this.playBlip(1080, 0.09, 'sine'), 65);
  }

  public playAlert() {
    this.playBlip(260, 0.14, 'sawtooth');
  }
}

export const sfx = new SoundEngine();
