export function getBackendUrls() {
  const host = typeof window !== 'undefined' && window.location.hostname
    ? window.location.hostname
    : 'localhost';
  const isSecure = typeof window !== 'undefined' && window.location.protocol === 'https:';
  const httpProto = isSecure ? 'https' : 'http';
  const wsProto = isSecure ? 'wss' : 'ws';
  const port = '8005';

  return {
    host,
    baseUrl: `${httpProto}://${host}:${port}`,
    apiUrl: `${httpProto}://${host}:${port}/api`,
    wsUrl: `${wsProto}://${host}:${port}/ws`,
    remotoWsUrl: `${wsProto}://${host}:${port}/ws/remoto`,
  };
}