export const getBackendUrls = () => {
  const host = window.location.hostname;
  return {
    host,
    apiUrl: `http://${host}:8005/api`,
    wsUrl: `ws://${host}:8005/ws`,
  };
};
