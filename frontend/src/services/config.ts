export function getBackendUrls() {
  const host = typeof window !== 'undefined' ? window.location.hostname : 'localhost';
  const isHttps = typeof window !== 'undefined' && window.location.protocol === 'https:';
  const apiProtocol = isHttps ? 'https:' : 'http:';
  const wsProtocol = isHttps ? 'wss:' : 'ws:';
  return {
    apiUrl: `${apiProtocol}//${host}:8005/api`,
    wsUrl: `${wsProtocol}//${host}:8005/ws`,
  };
}