import { getBackendUrls } from '../services/config';

export function abrirModalPantallaViva(etiqueta?: string) {
  window.dispatchEvent(
    new CustomEvent('harvis:open-live-screen', {
      detail: { etiqueta: etiqueta || '' },
    })
  );
}

function mostrarBannerAccesoConTouch(etiqueta: string) {
  const prev = document.getElementById('harvis-pc-launch-toast');
  if (prev) prev.remove();

  const autoVer = localStorage.getItem('harvis_auto_live_screen') === '1';
  if (autoVer) {
    setTimeout(() => abrirModalPantallaViva(etiqueta), 550);
  }

  const wrap = document.createElement('div');
  wrap.id = 'harvis-pc-launch-toast';
  Object.assign(wrap.style, {
    position: 'fixed',
    bottom: '18px',
    left: '50%',
    transform: 'translateX(-50%)',
    background: 'linear-gradient(135deg, #0b111e, #152238)',
    color: '#f8fafc',
    border: '1px solid #38bdf8',
    borderRadius: '14px',
    padding: '10px 14px',
    display: 'flex',
    alignItems: 'center',
    gap: '10px',
    boxShadow: '0 14px 40px rgba(0,0,0,0.85)',
    zIndex: '9999998',
    maxWidth: '94vw',
    flexWrap: 'wrap',
  });

  const txt = document.createElement('span');
  txt.textContent = `Abierto en PC: ${etiqueta}`;
  Object.assign(txt.style, {
    fontSize: '0.75rem',
    fontWeight: '700',
    color: '#e2e8f0',
  });

  const btnVer = document.createElement('button');
  btnVer.type = 'button';
  btnVer.textContent = 'Ver Pantalla Touch en Vivo';
  Object.assign(btnVer.style, {
    padding: '6px 12px',
    borderRadius: '8px',
    background: '#38bdf8',
    color: '#06101a',
    border: 'none',
    fontSize: '0.73rem',
    fontWeight: '800',
    cursor: 'pointer',
  });
  btnVer.onclick = () => {
    wrap.remove();
    abrirModalPantallaViva(etiqueta);
  };

  const btnAuto = document.createElement('button');
  btnAuto.type = 'button';
  btnAuto.textContent = autoVer ? 'Auto: ON' : 'Auto: OFF';
  Object.assign(btnAuto.style, {
    padding: '5px 9px',
    borderRadius: '8px',
    background: autoVer ? 'rgba(16,185,129,0.2)' : '#1e293b',
    color: autoVer ? '#10b981' : '#94a3b8',
    border: '1px solid #334155',
    fontSize: '0.68rem',
    fontWeight: '700',
    cursor: 'pointer',
  });
  btnAuto.onclick = () => {
    const next = localStorage.getItem('harvis_auto_live_screen') !== '1';
    localStorage.setItem('harvis_auto_live_screen', next ? '1' : '0');
    btnAuto.textContent = next ? 'Auto: ON' : 'Auto: OFF';
    btnAuto.style.color = next ? '#10b981' : '#94a3b8';
    if (next) {
      wrap.remove();
      abrirModalPantallaViva(etiqueta);
    }
  };

  wrap.appendChild(txt);
  const btnCategoria = document.createElement('button');
  btnCategoria.type = 'button';
  const esDescActual = etiqueta.includes('[Escritorio]') || etiqueta.toLowerCase().includes('spotify');
  btnCategoria.textContent = esDescActual ? 'Abrir Web' : 'Abrir Escritorio';
  Object.assign(btnCategoria.style, {
    padding: '5px 9px',
    borderRadius: '8px',
    background: '#161f2e',
    color: '#f59e0b',
    border: '1px solid #f59e0b',
    fontSize: '0.68rem',
    fontWeight: '700',
    cursor: 'pointer',
  });
  btnCategoria.onclick = () => {
    wrap.remove();
    const destinoAlterno = esDescActual ? 'https://open.spotify.com' : 'spotify';
    const catAlterna = esDescActual ? 'web' : 'desktop';
    void abrirEnPcHost(destinoAlterno, catAlterna);
  };
  wrap.appendChild(btnCategoria);
  wrap.appendChild(btnVer);
  wrap.appendChild(btnAuto);
  document.body.appendChild(wrap);

  setTimeout(() => {
    if (document.body.contains(wrap)) wrap.remove();
  }, 6500);
}

export async function abrirEnPcHost(urlOrProtocol: string, categoria: 'auto' | 'web' | 'desktop' = 'auto') {
  const limpio = (urlOrProtocol || '').trim();
  if (!limpio) return;

  const baja = limpio.toLowerCase();
  const categoriaEfectiva: 'auto' | 'web' | 'desktop' =
    categoria !== 'auto'
      ? categoria
      : baja.includes('spotify') || baja.includes('discord') || baja.includes('steam')
      ? 'desktop'
      : 'web';

  let etiqueta = limpio.replace(/^https?:\/\/(www\.)?/, '').split('/')[0];
  if (etiqueta.length > 24) etiqueta = etiqueta.slice(0, 24) + '...';
  const sufijoCat = categoriaEfectiva === 'desktop' ? '[Escritorio]' : '[Web]';
  mostrarBannerAccesoConTouch(`${etiqueta} ${sufijoCat}`);

  const { baseUrl } = getBackendUrls();

  fetch(`${baseUrl}/remoto/abrir`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ url: limpio, categoria: categoriaEfectiva }),
  }).catch(() => {});
}

export function instalarInterceptorAccesosPc() {
  const w = window as unknown as { __harvisPcInterceptorInstalled?: boolean };
  if (w.__harvisPcInterceptorInstalled) return;
  w.__harvisPcInterceptorInstalled = true;

  const originalOpen = window.open.bind(window);

  window.open = function (url?: string | URL, target?: string, features?: string): Window | null {
    const strUrl = url ? String(url) : '';
    if (!strUrl || strUrl.startsWith('blob:') || strUrl.startsWith('data:')) {
      return originalOpen(url, target, features);
    }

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
        e.stopImmediatePropagation();
        void abrirEnPcHost(href);
      }
    },
    true
  );
}