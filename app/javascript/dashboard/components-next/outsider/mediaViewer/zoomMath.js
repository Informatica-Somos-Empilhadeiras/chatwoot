// OUTSIDER (visualizador no celular): as contas da foto ampliada. Pontos e deslocamentos são medidos a partir do centro da
// tela; view = { zoom, x, y } é como a foto está agora.
export const DOUBLE_TAP_ZOOM = 2.5;
const MAX_ZOOM = 4;
const TOP_ZOOM = 10;
// quanto a foto ainda acompanha o dedo depois da borda
const STRETCH = 0.35;

// tamanho da foto inteira na tela (zoom 1). turned: girada de lado
export const fitSize = (stage, natural, turned = false) => {
  const width = turned ? natural.height : natural.width;
  const height = turned ? natural.width : natural.height;
  if (!width || !height) return { width: stage.width, height: stage.height };
  const scale = Math.min(stage.width / width, stage.height / height);
  return { width: width * scale, height: height * scale };
};

// foto grande aproxima até mostrar cada ponto dela duas vezes maior; as pequenas, até 4 vezes
export const maxZoom = (fit, natural, turned = false) => {
  const width = turned ? natural.height : natural.width;
  return Math.min(TOP_ZOOM, Math.max(MAX_ZOOM, (2 * width) / fit.width || 0));
};

// até onde dá para arrastar sem passar da borda da foto
export const panLimits = (stage, fit, zoom) => ({
  x: Math.max(0, (fit.width * zoom - stage.width) / 2),
  y: Math.max(0, (fit.height * zoom - stage.height) / 2),
});

const clamp = (value, limit) => Math.min(limit, Math.max(-limit, value)) || 0;
export const clampView = (view, limits) => ({
  ...view,
  x: clamp(view.x, limits.x),
  y: clamp(view.y, limits.y),
});

const stretch = (value, limit) => {
  const over = Math.abs(value) - limit;
  return over > 0 ? Math.sign(value) * (limit + over * STRETCH) : value;
};
export const stretchView = (view, limits) => ({
  ...view,
  x: stretch(view.x, limits.x),
  y: stretch(view.y, limits.y),
});

// muda o zoom deixando no lugar o pedaço da foto que está embaixo do ponto
export const zoomAround = (view, point, zoom) => {
  const ratio = zoom / view.zoom;
  return {
    zoom,
    x: point.x - (point.x - view.x) * ratio,
    y: point.y - (point.y - view.y) * ratio,
  };
};

// a pinça vai um pouco além dos limites e volta quando solta
export const softZoom = (zoom, max) => {
  if (zoom < 1) return 1 - (1 - zoom) * 0.5;
  return zoom > max ? max + (zoom - max) * 0.3 : zoom;
};

// soltou o dedo passando para o lado: -1 anterior, 1 próxima, 0 fica. speed em px por ms
export const swipeTarget = ({ moved, speed, width, hasPrevious, hasNext }) => {
  const fast = Math.abs(speed) > 0.25 && Math.sign(speed) === Math.sign(moved);
  if (!fast && Math.abs(moved) < width * 0.3) return 0;
  if (moved < 0) return hasNext ? 1 : 0;
  return hasPrevious ? -1 : 0;
};
