// OUTSIDER: "Compartilhar em outro app" (WhatsApp, e-mail...) com a foto aberta no visualizador. No app Somos Chat quem baixa
// e abre a lista de apps é o próprio app (ponte SomosApp.share, a partir da versão 1.4); no navegador, o compartilhar dele.
export const canShareFile = () => {
  try {
    if (window.SomosApp) return !!window.SomosApp.share;
    const sample = new File([''], 'foto.jpg', { type: 'image/jpeg' });
    return !!navigator.canShare?.({ files: [sample] });
  } catch {
    return false;
  }
};

export const shareFile = async ({ url, name }) => {
  const address = new URL(url, window.location.href).href;
  if (window.SomosApp?.share) {
    window.SomosApp.share(address, name);
    return;
  }
  const response = await fetch(address);
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  const blob = await response.blob();
  const files = [new File([blob], name, { type: blob.type })];
  try {
    await navigator.share({ files });
  } catch (error) {
    // desistiu de compartilhar
    if (error.name !== 'AbortError') throw error;
  }
};
