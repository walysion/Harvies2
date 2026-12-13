export function getBackendUrls() {
  const host =
    typeof window !== 'undefined' && window.location && window.location.hostname
      ? window.location.hostname
      : 'localhost';
  const proto =
    typeof window !== 'undefined' && window.location && window.location.protocol === 'https:'
      ? 'https:'
      : 'http:';
  const wsProto = proto === 'https:' ? 'wss:' : 'ws:';

  const baseUrl = `${proto}//${host}:8005`;
  const apiUrl = baseUrl;
  const wsUrl = `${wsProto}//${host}:8005/ws`;
  const remoteWsUrl = `${wsProto}//${host}:8005/ws/remoto`;

  return { baseUrl, apiUrl, wsUrl, remoteWsUrl, host };
}