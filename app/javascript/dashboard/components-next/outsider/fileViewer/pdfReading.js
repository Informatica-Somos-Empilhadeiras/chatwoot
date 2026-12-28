// OUTSIDER: as contas do leitor de PDF no celular (PdfReader.vue, usePdfZoom.js) e quando ele entra no lugar do leitor do
// navegador. Pontos em px da área visível; view = { zoom, left, top } é o zoom e a rolagem.
export const MAX_ZOOM = 5;
export const DOUBLE_TAP_ZOOM = 2.5;
// desenho de uma página: até uns 5 milhões de pontos (20 MB de memória), nítido até umas 4 vezes de zoom no celular
const MAX_POINTS = 5e6;

// o app Somos Chat e os navegadores de celular não mostram PDF dentro da página
export const needsPdfReader = () => {
  if (typeof window === 'undefined') return false;
  const phone =
    !!window.matchMedia?.('(pointer: coarse)').matches &&
    window.innerWidth < 1024;
  return phone || window.navigator?.pdfViewerEnabled === false;
};

export const clampZoom = zoom => Math.min(MAX_ZOOM, Math.max(1, zoom));

// a pinça passa um pouco dos limites e volta quando solta
export const softZoom = zoom => {
  if (zoom < 1) return 1 - (1 - zoom) * 0.4;
  return zoom > MAX_ZOOM ? MAX_ZOOM + (zoom - MAX_ZOOM) * 0.2 : zoom;
};

// muda o zoom com o pedaço do papel que estava embaixo de `from` parando embaixo de `to`
export const zoomAt = (view, from, to, zoom) => {
  const ratio = zoom / view.zoom;
  return {
    zoom,
    left: Math.max(0, (view.left + from.x) * ratio - to.x),
    top: Math.max(0, (view.top + from.y) * ratio - to.y),
  };
};

// quantos pontos do desenho por ponto do PDF
export const drawScale = ({ width, height }, shownWidth, density) => {
  const wanted = (shownWidth / width) * density;
  return Math.min(wanted, Math.sqrt(MAX_POINTS / (width * height)));
};

// a página que está no meio da tela; tops em ordem, na mesma medida de middle
export const pageAt = (tops, middle) => {
  let page = 1;
  for (let index = 1; index < tops.length; index += 1) {
    if (tops[index] > middle) break;
    page = index + 1;
  }
  return page;
};
