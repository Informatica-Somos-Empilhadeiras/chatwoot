// OUTSIDER (visualizador no celular): os gestos da galeria. Um dedo para o lado passa a foto e para baixo fecha; com a foto
// ampliada, arrasta. Dois dedos aproximam; dois toques aproximam ali e voltam; um toque esconde e mostra os botões.
// Mexe direto no estilo dos elementos, sem passar pelo Vue a cada quadro, para ficar liso também em celular simples.
import { onBeforeUnmount, onMounted } from 'vue';
import {
  DOUBLE_TAP_ZOOM,
  clampView,
  fitSize,
  maxZoom,
  panLimits,
  softZoom,
  stretchView,
  swipeTarget,
  zoomAround,
} from './zoomMath';

// espaço entre uma foto e a outra (o mesmo do estilo .pv__slide)
export const SLIDE_GAP = 16;
// movimento que ainda conta como toque
const SLOP = 8;
const DOUBLE_TAP = 280;
const SETTLE = 240;
// a barra de tempo do vídeo e do áudio é deles
const MEDIA_CONTROLS = 80;
const REST = { zoom: 1, x: 0, y: 0 };

const easeOut = part => 1 - (1 - part) ** 3;
const between = (from, to, part) => from + (to - from) * part;
const distance = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const middle = (a, b) => ({ x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 });

// stage: onde os dedos tocam; track: a faixa com a foto anterior, a atual e a próxima; backdrop: o fundo preto.
// photo(): o elemento da foto atual (null se for vídeo ou áudio); turned(): girada de lado
export const usePhotoGestures = ({
  stage,
  track,
  backdrop,
  photo,
  turned,
  hasPrevious,
  hasNext,
  onGo,
  onClose,
  onTap,
  onZoom,
}) => {
  let view = REST;
  let trackX = 0;
  let gesture = null;
  let motion = null;
  let lastTap = null;
  let tapTimer = null;
  let isZoomed = false;

  // ---------- medidas ----------
  const size = () => ({
    width: stage.value.clientWidth,
    height: stage.value.clientHeight,
  });
  const natural = () => {
    const image = photo()?.querySelector('img');
    return {
      width: image?.naturalWidth || 0,
      height: image?.naturalHeight || 0,
    };
  };
  const fit = () => fitSize(size(), natural(), turned());
  const biggest = () => maxZoom(fit(), natural(), turned());
  const limits = zoom => panLimits(size(), fit(), zoom);
  const pointOf = touch => {
    const box = stage.value.getBoundingClientRect();
    return {
      x: touch.clientX - box.left - box.width / 2,
      y: touch.clientY - box.top - box.height / 2,
    };
  };

  // ---------- desenho ----------
  const drawPhoto = next => {
    view = next;
    const element = photo();
    if (element)
      element.style.transform = `translate3d(${view.x}px, ${view.y}px, 0) scale(${view.zoom})`;
    const zoomed = view.zoom > 1.01;
    if (zoomed !== isZoomed) {
      isZoomed = zoomed;
      onZoom(zoomed);
    }
  };
  const drawTrack = x => {
    trackX = x;
    track.value.style.transform = `translate3d(${x}px, 0, 0)`;
  };
  // a foto acompanha o dedo, diminui e o fundo clareia
  const drawClosing = (x, y) => {
    const far = Math.min(1, y / (size().height * 0.7));
    track.value.style.transform = `translate3d(${x}px, ${y}px, 0) scale(${1 - far * 0.35})`;
    backdrop.value.style.opacity = 1 - far * 0.9;
  };
  // só durante o movimento: parada, a foto ampliada é desenhada de novo com todos os detalhes
  const setMoving = moving => {
    const value = moving ? 'transform' : '';
    track.value.style.willChange = value;
    if (photo()) photo().style.willChange = value;
  };

  // ---------- movimento sozinho, depois que solta ----------
  const animate = (draw, { duration = SETTLE, done, jump = false } = {}) => {
    const start = performance.now();
    const step = now => {
      const part = Math.min(1, Math.max(0, (now - start) / duration));
      draw(easeOut(part));
      if (part < 1) {
        motion.frame = requestAnimationFrame(step);
        return;
      }
      motion = null;
      setMoving(false);
      done?.();
    };
    motion = { draw, done, jump, frame: requestAnimationFrame(step) };
  };
  // tocou no meio do movimento: a troca de foto termina na hora; a foto ampliada para onde está
  const interrupt = () => {
    if (!motion) return;
    const { draw, done, jump, frame } = motion;
    cancelAnimationFrame(frame);
    motion = null;
    if (!jump) return;
    draw(1);
    done?.();
  };
  const moveTo = (target, duration) => {
    const from = view;
    setMoving(true);
    animate(
      part =>
        drawPhoto({
          zoom: between(from.zoom, target.zoom, part),
          x: between(from.x, target.x, part),
          y: between(from.y, target.y, part),
        }),
      { duration }
    );
  };

  const reset = () => {
    interrupt();
    drawTrack(0);
    drawPhoto(REST);
    if (photo()) photo().style.transform = '';
    backdrop.value.style.opacity = '';
    setMoving(false);
  };

  // volta para dentro dos limites; com o dedo solto em movimento, desliza mais um pouco
  const settle = (around, speed = { x: 0, y: 0 }) => {
    const zoom = Math.min(biggest(), Math.max(1, view.zoom));
    const inside = zoomAround(view, around, zoom);
    const pushed = {
      zoom,
      x: inside.x + speed.x * 200,
      y: inside.y + speed.y * 200,
    };
    const fast = Math.hypot(speed.x, speed.y) > 0.2;
    moveTo(clampView(pushed, limits(zoom)), fast ? 420 : SETTLE);
  };
  const toggleZoom = point => {
    if (view.zoom > 1.01) {
      moveTo(REST);
      return;
    }
    const zoom = Math.min(DOUBLE_TAP_ZOOM, biggest());
    moveTo(clampView(zoomAround(view, point, zoom), limits(zoom)));
  };

  // ---------- dedos ----------
  // o horário é o do toque, não o de quando a tela atendeu (celular ocupado)
  const startOne = (event, mode = null) => {
    const point = pointOf(event.touches[0]);
    gesture = {
      mode,
      from: view,
      start: point,
      last: point,
      samples: [{ ...point, time: event.timeStamp }],
    };
  };
  const startPinch = touches => {
    if (!photo() || gesture?.mode === 'close') return;
    drawTrack(0);
    const [a, b] = [pointOf(touches[0]), pointOf(touches[1])];
    gesture = {
      mode: 'pinch',
      from: view,
      distance: Math.max(distance(a, b), 1),
      middle: middle(a, b),
      last: middle(a, b),
    };
    setMoving(true);
  };

  const ownControls = event => {
    const media = event.target.closest?.('video, audio');
    if (!media) return false;
    const { bottom } = media.getBoundingClientRect();
    return (
      media.tagName === 'AUDIO' ||
      event.touches[0].clientY > bottom - MEDIA_CONTROLS
    );
  };

  const onStart = event => {
    if (!gesture && ownControls(event)) return;
    interrupt();
    if (event.touches.length > 1) startPinch(event.touches);
    else startOne(event);
  };

  const modeOf = moved => {
    if (view.zoom > 1.01) return 'pan';
    if (Math.abs(moved.x) > Math.abs(moved.y)) return 'swipe';
    return moved.y > 0 ? 'close' : 'still';
  };

  const pinch = touches => {
    const [a, b] = [pointOf(touches[0]), pointOf(touches[1])];
    const now = middle(a, b);
    const zoom = softZoom(
      (gesture.from.zoom * distance(a, b)) / gesture.distance,
      biggest()
    );
    const next = zoomAround(gesture.from, gesture.middle, zoom);
    gesture.last = now;
    drawPhoto({
      zoom,
      x: next.x + now.x - gesture.middle.x,
      y: next.y + now.y - gesture.middle.y,
    });
  };

  const drag = event => {
    const point = pointOf(event.touches[0]);
    gesture.last = point;
    gesture.samples = [
      ...gesture.samples.slice(-5),
      { ...point, time: event.timeStamp },
    ];
    let moved = {
      x: point.x - gesture.start.x,
      y: point.y - gesture.start.y,
    };
    if (!gesture.mode) {
      const far = Math.hypot(moved.x, moved.y);
      if (far < SLOP) return;
      gesture.mode = modeOf(moved);
      // desconta o que ainda era toque, para a foto não dar um pulo
      const { start } = gesture;
      const skip = SLOP / far;
      gesture.start = {
        x: start.x + moved.x * skip,
        y: start.y + moved.y * skip,
      };
      moved = { x: moved.x * (1 - skip), y: moved.y * (1 - skip) };
      setMoving(true);
    }
    if (gesture.mode === 'pan') {
      const { zoom, x, y } = gesture.from;
      drawPhoto(
        stretchView({ zoom, x: x + moved.x, y: y + moved.y }, limits(zoom))
      );
    } else if (gesture.mode === 'swipe') {
      const last = moved.x > 0 ? !hasPrevious() : !hasNext();
      drawTrack(last ? moved.x * 0.3 : moved.x);
    } else if (gesture.mode === 'close') {
      drawClosing(moved.x * 0.6, Math.max(0, moved.y));
    }
  };

  const onMove = event => {
    if (!gesture) return;
    event.preventDefault();
    if (gesture.mode === 'pinch') {
      if (event.touches.length > 1) pinch(event.touches);
      return;
    }
    drag(event);
  };

  // velocidade do dedo no fim do movimento (px por ms)
  const speedOf = ({ samples, last }, now) => {
    const recent = samples.find(sample => now - sample.time < 100);
    if (!recent || now === recent.time) return { x: 0, y: 0 };
    const time = Math.max(now - recent.time, 8);
    return { x: (last.x - recent.x) / time, y: (last.y - recent.y) / time };
  };

  const endSwipe = speed => {
    const { width } = size();
    const direction = swipeTarget({
      moved: trackX,
      speed: speed.x,
      width,
      hasPrevious: hasPrevious(),
      hasNext: hasNext(),
    });
    const from = trackX;
    const to = -direction * (width + SLIDE_GAP);
    animate(part => drawTrack(between(from, to, part)), {
      jump: true,
      done: () => direction && onGo(direction),
    });
  };

  const endClosing = ({ start, last }, speed) => {
    const x = (last.x - start.x) * 0.6;
    const y = Math.max(0, last.y - start.y);
    const leaves = y > 110 || (speed.y > 0.5 && y > 24);
    const to = leaves ? size().height : 0;
    animate(
      part =>
        drawClosing(between(x, leaves ? x : 0, part), between(y, to, part)),
      { jump: true, done: () => leaves && onClose() }
    );
  };

  const tap = point => {
    const now = performance.now();
    clearTimeout(tapTimer);
    const again =
      lastTap &&
      now - lastTap.time < DOUBLE_TAP &&
      distance(point, lastTap.point) < 48;
    if (again && photo()) {
      lastTap = null;
      toggleZoom(point);
      return;
    }
    lastTap = { point, time: now };
    tapTimer = setTimeout(onTap, DOUBLE_TAP);
  };

  const onEnd = event => {
    if (!gesture) return;
    if (event.touches.length) {
      // tirou um dedo da pinça: o outro continua arrastando
      if (gesture.mode === 'pinch' && event.touches.length === 1)
        startOne(event, 'pan');
      return;
    }
    const ended = gesture;
    gesture = null;
    // toque no vídeo: quem responde é ele (tocar e pausar)
    if (!ended.mode && event.target.closest?.('video, audio')) return;
    if (event.cancelable) event.preventDefault();
    const speed =
      ended.samples && event.type === 'touchend'
        ? speedOf(ended, event.timeStamp)
        : { x: 0, y: 0 };
    if (ended.mode === 'pinch') settle(ended.last);
    else if (ended.mode === 'pan') settle(ended.last, speed);
    else if (ended.mode === 'swipe') endSwipe(speed);
    else if (ended.mode === 'close') endClosing(ended, speed);
    else if (!ended.mode && event.type === 'touchend') tap(ended.start);
    else setMoving(false);
  };

  const events = {
    touchstart: onStart,
    touchmove: onMove,
    touchend: onEnd,
    touchcancel: onEnd,
  };
  let area = null;
  onMounted(() => {
    area = stage.value;
    Object.entries(events).forEach(([name, handler]) =>
      area.addEventListener(name, handler, { passive: false })
    );
    window.addEventListener('resize', reset);
  });
  onBeforeUnmount(() => {
    if (motion) cancelAnimationFrame(motion.frame);
    motion = null;
    clearTimeout(tapTimer);
    Object.entries(events).forEach(([name, handler]) =>
      area.removeEventListener(name, handler)
    );
    window.removeEventListener('resize', reset);
  });

  return { reset };
};
