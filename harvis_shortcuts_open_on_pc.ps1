Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

function Save-CleanAsciiUtf8 {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path (Get-Location) $RelPath
    $dir = Split-Path $full -Parent
    if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($full, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# ==============================================================================
# 1. BACKEND: AGREGAR ENDPOINT HTTP /remoto/abrir PARA DISPARAR URLS/APPS EN EL PC
# ==============================================================================
$backendMainPath = Join-Path (Get-Location) "backend/app/main.py"
$backendTxt = [System.IO.File]::ReadAllText($backendMainPath, [System.Text.Encoding]::UTF8)

$endpointAbrirPc = @'
@app.post("/remoto/abrir")
async def abrir_acceso_directo_en_pc(payload: Dict[str, Any]):
    url = str(payload.get("url") or "").strip()
    app_id = str(payload.get("app") or "").strip()

    if app_id:
        await broadcast_remoto({
            "tipo": "ejecutar_en_host",
            "accion": {"tipo": "lanzar_app", "app": app_id}
        })
        return {"ok": True, "modo": "app", "destino": app_id}

    if url:
        await broadcast_remoto({
            "tipo": "ejecutar_en_host",
            "accion": {"tipo": "abrir_url_pc", "url": url}
        })
        return {"ok": True, "modo": "url", "destino": url}

    return {"ok": False, "error": "Sin destino"}
'@

if ($backendTxt -notmatch '@app\.post\("/remoto/abrir"\)') {
    $backendTxt = $backendTxt -replace '(@app\.websocket\("/ws/remoto"\))', ($endpointAbrirPc + "`n`n`$1")
    Save-CleanAsciiUtf8 -RelPath "backend/app/main.py" -Text $backendTxt
}

# ==============================================================================
# 2. PUENTE WINDOWS: MEJORAR abrir_url_pc PARA TRAER NAVEGADOR DEL PC AL FRENTE
# ==============================================================================
$bridgePath = Join-Path (Get-Location) "pc_remote_bridge.py"
$bridgeTxt = [System.IO.File]::ReadAllText($bridgePath, [System.Text.Encoding]::UTF8)

$viejoAbrirUrl = @'
    elif tipo == "abrir_url_pc":
        url = accion.get\("url", ""\)\.strip\(\)
        if url:
            if not url\.startswith\("http"\):
                url = "https://www\.google\.com/search\?q=" \+ url
            webbrowser\.open\(url\)
'@

$nuevoAbrirUrl = @'
    elif tipo == "abrir_url_pc":
        url = accion.get("url", "").strip()
        if url:
            # Soportar protocolos de escritorio (spotify:, discord:, steam://) o web
            if url.startswith(("http://", "https://", "spotify:", "discord:", "steam://", "ms-settings:")):
                os.startfile(url)
            else:
                os.startfile("https://www.google.com/search?q=" + url)
'@

$bridgeTxt = [regex]::Replace($bridgeTxt, $viejoAbrirUrl, $nuevoAbrirUrl)
Save-CleanAsciiUtf8 -RelPath "pc_remote_bridge.py" -Text $bridgeTxt

# ==============================================================================
# 3. FRONTEND: INTERCEPTOR GLOBAL DE ACCESOS DIRECTOS (pcRemoteLauncher.ts)
# ==============================================================================
$launcherUtilCode = @'
import { getBackendUrls } from '../services/config';

function mostrarToastRemoto(mensaje: string) {
  const prev = document.getElementById('harvis-pc-launch-toast');
  if (prev) prev.remove();

  const div = document.createElement('div');
  div.id = 'harvis-pc-launch-toast';
  div.textContent = mensaje;
  Object.assign(div.style, {
    position: 'fixed',
    bottom: '22px',
    left: '50%',
    transform: 'translateX(-50%)',
    background: 'linear-gradient(135deg, #0f172a, #1e293b)',
    color: '#38bdf8',
    border: '1px solid #38bdf8',
    borderRadius: '999px',
    padding: '8px 18px',
    fontSize: '0.76rem',
    fontWeight: '800',
    letterSpacing: '0.04em',
    boxShadow: '0 10px 30px rgba(0,0,0,0.75)',
    zIndex: '9999999',
    pointerEvents: 'none',
  });
  document.body.appendChild(div);
  setTimeout(() => {
    div.remove();
  }, 2400);
}

export async function abrirEnPcHost(urlOrProtocol: string) {
  const limpio = (urlOrProtocol || '').trim();
  if (!limpio) return;

  try {
    const { apiUrl } = getBackendUrls();
    await fetch(`${apiUrl}/remoto/abrir`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ url: limpio }),
    });
    let etiqueta = limpio.replace(/^https?:\/\/(www\.)?/, '').split('/')[0];
    if (etiqueta.length > 28) etiqueta = etiqueta.slice(0, 28) + '...';
    mostrarToastRemoto(`Abriendo en tu PC: ${etiqueta}`);
  } catch (err) {
    console.error('Error enviando acceso directo al PC:', err);
  }
}

export function instalarInterceptorAccesosPc() {
  const w = window as unknown as { __harvisPcInterceptorInstalled?: boolean };
  if (w.__harvisPcInterceptorInstalled) return;
  w.__harvisPcInterceptorInstalled = true;

  const originalOpen = window.open.bind(window);

  // 1. Interceptar todos los window.open(...) de accesos directos (YouTube, WhatsApp, Gmail, etc.)
  window.open = function (url?: string | URL, target?: string, features?: string): Window | null {
    const strUrl = url ? String(url) : '';

    // Permitir descargas locales blob: o data: en el propio dispositivo
    if (!strUrl || strUrl.startsWith('blob:') || strUrl.startsWith('data:')) {
      return originalOpen(url, target, features);
    }

    // Si es un enlace externo o protocolo de app, enviarlo siempre al PC Host!
    if (
      strUrl.startsWith('http://') ||
      strUrl.startsWith('https://') ||
      strUrl.startsWith('spotify:') ||
      strUrl.startsWith('discord:') ||
      strUrl.startsWith('steam://') ||
      strUrl.startsWith('ms-settings:')
    ) {
      void abrirEnPcHost(strUrl);
      return null;
    }

    return originalOpen(url, target, features);
  };

  // 2. Interceptar clics en etiquetas <a href="https://..."> de cualquier panel de accesos directos
  document.addEventListener(
    'click',
    (e) => {
      const targetEl = e.target as HTMLElement | null;
      if (!targetEl) return;
      const anchor = targetEl.closest('a');
      if (!anchor) return;

      const href = anchor.getAttribute('href') || '';
      const isDownload = anchor.hasAttribute('download') || href.startsWith('blob:') || href.startsWith('data:');
      if (isDownload) return;

      if (
        href.startsWith('http://') ||
        href.startsWith('https://') ||
        href.startsWith('spotify:') ||
        href.startsWith('discord:') ||
        href.startsWith('steam://')
      ) {
        e.preventDefault();
        e.stopPropagation();
        void abrirEnPcHost(href);
      }
    },
    true
  );
}
'@
Save-CleanAsciiUtf8 -RelPath "frontend/src/utils/pcRemoteLauncher.ts" -Text $launcherUtilCode

# ==============================================================================
# 4. ACTIVAR EL INTERCEPTOR DESDE EL ARRANQUE EN frontend/src/main.tsx
# ==============================================================================
$mainTsxPath = Join-Path (Get-Location) "frontend/src/main.tsx"
if (Test-Path $mainTsxPath) {
    $mainTsx = [System.IO.File]::ReadAllText($mainTsxPath, [System.Text.Encoding]::UTF8)
    if ($mainTsx -notmatch "instalarInterceptorAccesosPc") {
        $mainTsx = "import { instalarInterceptorAccesosPc } from './utils/pcRemoteLauncher';`ninstalarInterceptorAccesosPc();`n" + $mainTsx
        Save-CleanAsciiUtf8 -RelPath "frontend/src/main.tsx" -Text $mainTsx
    }
}

# Reemplazar tambien en App.tsx o paneles si hubiera algun window.location.href directo a URLs externas
Get-ChildItem -Path "frontend/src" -Recurse -Filter "*.tsx" | ForEach-Object {
    $contenido = [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8)
    if ($contenido -match 'window\.location\.href\s*=\s*[''"]https?://') {
        $nuevo = $contenido -replace 'window\.location\.href\s*=\s*([''"]https?://[^''"]+[''"])', 'window.open($1, "_blank")'
        [System.IO.File]::WriteAllText($_.FullName, $nuevo, (New-Object System.Text.UTF8Encoding $false))
    }
}

# ==============================================================================
# 5. COPIAR A CONTENEDORES DOCKER Y REINICIAR PUENTE WINDOWS
# ==============================================================================
docker cp backend/app/main.py harviesdos_backend:/app/app/main.py
docker cp frontend/src/utils/pcRemoteLauncher.ts harviesdos_frontend:/app/src/utils/pcRemoteLauncher.ts
docker cp frontend/src/main.tsx harviesdos_frontend:/app/src/main.tsx
docker cp frontend/src/. harviesdos_frontend:/app/src/

docker compose restart backend frontend
Start-Sleep -Seconds 3

Get-Process python -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
$rutaBridge = Join-Path (Get-Location) "pc_remote_bridge.py"
Start-Process python -ArgumentList "`"$rutaBridge`""

Write-Host "`nListo! Ahora todos los accesos directos tocados en el celular se abriran directamente en tu PC." -ForegroundColor Green