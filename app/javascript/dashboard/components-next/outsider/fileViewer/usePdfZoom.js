// OUTSIDER: gestos do leitor de PDF no celular (PdfReader.vue). Um dedo é a rolagem do próprio navegador; dois dedos aproximam
// em volta do ponto entre eles; dois toques aproximam e voltam. Durante o gesto a folha só é esticada (transform, sem
// redesenhar); quando solta, vira tamanho de verdade e rolagem, e quem usa redesenha as páginas à vista (onZoomed).
import { onBeforeUnmount, onMounted } from 'vue';
import { DOUBLE_TAP_ZOOM, clampZoom, softZoom, zoomAt } from './pdfReading';

const TAP_MOVE = 12;
const TAP_TIME = 280;
const GLIDE = 200;

export const usePdfZoom = ({ scroller, sheet, onZoomed }) => {
  let zoom = 1;
  let pinch = null;
  let tap = null;
  let lastTap = null;
  let frame = 0;
  let gliding = 0;

  const view = () => ({
    zoom,
    left: scroller.value.scrollLeft,
    top: scroller.value.scrollTop,
  });

  const pointOf = touch => {
    const box = scroller.value.getBoundingClientRect();
    return { x: touch.clientX - box.left, y: touch.clientY - box.top };
  };
  const between = ([a, b]) => {
    const [from, to] = [pointOf(a), pointOf(b)];
    return {
      x: (from.x + to.x) / 2,
      y: (from.y + to.y) / 2,
      distance: Math.hypot(from.x - to.x, from.y - to.y) || 1,
    };
  };

  // esticada: `at` (posição na folha) aparece embaixo de `to`
  const stretch = (at, to, next, time = 0) => {
    const ratio = next / zoom;
    const { left, top } = view();
    const { style } = sheet.value;
    style.transition = time ? `transform ${time}ms ease-out` : 'none';
    style.transform = `translate3d(${to.x + left - at.x * ratio}px, ${
      to.y + top - at.y * ratio
    }px, 0) scale(${ratio})`;
  };

  const commit = (from, to, next, start = view()) => {
    const goal = zoomAt(start, from, to, next);
    const { style } = sheet.value;
    style.transition = 'none';
    style.transform = '';
    style.setProperty('--zoom', next);
    scroller.value.scrollTo({ left: goal.left, top: goal.top });
    const changed = next !== zoom;
    zoom = next;
    if (changed) onZoomed(zoom);
  };

  const finishGlide = () => {
    if (!gliding) return;
    clearTimeout(gliding.timer);
    const { point, next } = gliding;
    gliding = 0;
    commit(point, point, next);
  };

  const glideTo = (point, next) => {
    const { left, top } = view();
    // para onde a folha vai de verdade (sem passar da borda), para o fim da animação não dar um pulo
    const goal = zoomAt(view(), point, point, next);
    const ratio = next / zoom;
    const at = { x: left + point.x, y: top + point.y };
    const wide = scroller.value.clientWidth * next - scroller.value.clientWidth;
    const end = {
      x: at.x * ratio - Math.min(goal.left, Math.max(0, wide)),
      y: at.y * ratio - goal.top,
    };
    stretch(at, end, next, GLIDE);
    gliding = { point, next, timer: setTimeout(finishGlide, GLIDE) };
  };

  const onStart = event => {
    finishGlide();
    if (event.touches.length === 2) {
      const start = between(event.touches);
      const { left, top } = view();
      pinch = {
        start,
        last: start,
        zoom,
        at: { x: left + start.x, y: top + start.y },
      };
      tap = null;
      lastTap = null;
      return;
    }
    tap =
      event.touches.length === 1
        ? { point: pointOf(event.touches[0]), time: event.timeStamp }
        : null;
  };

  const onMove = event => {
    if (pinch && event.touches.length >= 2) {
      if (event.cancelable) event.preventDefault();
      pinch.last = between(event.touches);
      pinch.next = softZoom(
        pinch.zoom * (pinch.last.distance / pinch.start.distance)
      );
      if (!frame)
        frame = requestAnimationFrame(() => {
          frame = 0;
          if (pinch?.next) stretch(pinch.at, pinch.last, pinch.next);
        });
      return;
    }
    if (!tap) return;
    const point = pointOf(event.touches[0]);
    if (Math.hypot(point.x - tap.point.x, point.y - tap.point.y) > TAP_MOVE)
      tap = null;
  };

  const endPinch = () => {
    cancelAnimationFrame(frame);
    frame = 0;
    const { at, last, next, zoom: before } = pinch;
    pinch = null;
    if (!next) return;
    // `at` já é a posição na folha: a rolagem do começo não entra na conta
    commit(at, last, clampZoom(next), { zoom: before, left: 0, top: 0 });
  };

  const onEnd = event => {
    if (pinch) {
      if (event.touches.length < 2) endPinch();
      return;
    }
    if (!tap || event.type !== 'touchend') return;
    const quick = event.timeStamp - tap.time < TAP_TIME;
    const again =
      quick &&
      lastTap &&
      event.timeStamp - lastTap.time < TAP_TIME * 1.5 &&
      Math.hypot(lastTap.point.x - tap.point.x, lastTap.point.y - tap.point.y) <
        TAP_MOVE * 3;
    if (again) {
      // sem isto o navegador ainda manda um clique
      if (event.cancelable) event.preventDefault();
      lastTap = null;
      glideTo(tap.point, zoom > 1.05 ? 1 : DOUBLE_TAP_ZOOM);
    } else {
      lastTap = quick ? { point: tap.point, time: event.timeStamp } : null;
    }
    tap = null;
  };

  const listeners = [
    ['touchstart', onStart],
    ['touchmove', onMove],
    ['touchend', onEnd],
    ['touchcancel', onEnd],
  ];
  onMounted(() => {
    listeners.forEach(([name, handler]) =>
      scroller.value.addEventListener(name, handler, { passive: false })
    );
  });
  onBeforeUnmount(() => {
    cancelAnimationFrame(frame);
    clearTimeout(gliding?.timer);
    listeners.forEach(([name, handler]) =>
      scroller.value?.removeEventListener(name, handler)
    );
  });
};
