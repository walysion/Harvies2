export interface GpuInfo {
  nombre: string;
  uso: number | null;
  temp: number | null;
  vram_usada_mb: number | null;
  vram_total_mb: number | null;
  watts?: number | null;
}

export interface ParticionDisco {
  letra: string;
  total_gb: number;
  libre_gb: number;
  usado_gb: number;
  pct: number;
}

export interface DiscoFisico {
  modelo: string;
  gb: number;
}

export interface TelemetriaData {
  cpu: number;
  cpu_nombre?: string;
  placa_madre?: string;
  cpu_ghz: number | null;
  nucleos: number;
  temp: number | null;
  ram: number;
  ram_tipo?: string;
  ram_mhz?: number;
  ram_slots?: number;
  ram_usada_gb: number;
  ram_total_gb: number;
  disco_pct: number;
  disco_libre_gb: number;
  almacenamiento_total_gb?: number;
  almacenamiento_libre_gb?: number;
  particiones?: ParticionDisco[];
  discos_fisicos?: DiscoFisico[];
  disco_read_mbs?: number;
  disco_write_mbs?: number;
  disco_mbs?: number;
  net_dl_mbps?: number;
  net_ul_mbps?: number;
  ping_ms?: number;
  procesos_total?: number;
  uptime: string;
  gpu?: GpuInfo;
}

export interface ProcesoItem {
  pid: number;
  nombre: string;
  ram_mb: number;
}

export interface PicosMaximos {
  cpu: number;
  gpu: number;
  ram: number;
  tempMax: number;
}

export interface PuntoHistorico {
  etiqueta: string;
  cpu: number;
  gpu: number;
  ram: number;
  temp_cpu: number;
  temp_gpu: number;
  pico_temp: number;
  watts: number;
}

export interface PromedioMensual {
  cpu: number;
  gpu: number;
  ram: number;
  temp_cpu: number;
  temp_gpu: number;
  watts: number;
}

export interface BloqueHoraHeatmap {
  hora: string;
  cpu: number;
  temp: number;
}

export interface SnapshotComparativo {
  hora: string;
  cpu: number;
  gpu: number;
  ram: number;
  tempGpu: number;
  watts: number;
}

export interface EventoBitacora {
  id: string;
  hora: string;
  tipo: 'info' | 'alerta' | 'optimizacion';
  mensaje: string;
}

export interface UmbralesAlerta {
  tempC: number;
  cpuPct: number;
  ramPct: number;
}

export type ComponenteInspeccionado = 'cpu' | 'gpu' | 'ram' | 'ssd' | null;