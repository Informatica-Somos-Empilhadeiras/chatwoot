<script setup>
// OUTSIDER: leitor de PDF para o celular (e o app Somos Chat), onde o navegador não mostra PDF dentro da página. Usa o
// pdf.js, que o painel já baixa para as miniaturas. Só as páginas perto da tela ficam desenhadas (as outras guardam o
// lugar), para um catálogo de 200 páginas não encher a memória do aparelho. Zoom com os dedos em usePdfZoom.js.
// url: endereço no próprio Chatwoot (ou blob:). failed avisa o motivo: 'password' (tem senha) ou 'load'.
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  shallowRef,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { openPdf } from 'dashboard/helper/outsider/pdfThumb';
import { drawScale, pageAt } from './pdfReading';
import { usePdfZoom } from './usePdfZoom';

const props = defineProps({
  url: { type: String, required: true },
});
const emit = defineEmits(['failed']);
const { t } = useI18n();

const scroller = ref(null);
const sheet = ref(null);
// { number, width, height } no tamanho do próprio PDF; a página ainda não aberta usa a medida da primeira
const pages = ref([]);
const width = ref(0);
const current = ref(1);
const percent = ref(0);
const doc = shallowRef(null);

let file = null;
let watcher = null;
let zoom = 1;
let busy = false;
let drawing = null;
let scrolling = 0;
let closed = false;
// número da página => { canvas, zoom, width } do que está desenhado
const drawn = new Map();
const near = new Set();

const sheetStyle = computed(() => ({ '--page': `${width.value}px` }));
const pageStyle = page => ({ '--ratio': page.height / page.width });
const boxOf = number =>
  sheet.value?.querySelector(`[data-pdf-page="${number}"]`);

const erase = number => {
  const old = drawn.get(number);
  if (!old) return;
  drawn.delete(number);
  old.canvas.remove();
  // no celular a memória do desenho só volta na hora quando ele fica sem tamanho
  old.canvas.width = 0;
  old.canvas.height = 0;
};

const fresh = number => {
  const have = drawn.get(number);
  return have && have.zoom === zoom && have.width === width.value;
};

const nextPage = () =>
  [...near]
    .filter(number => !fresh(number))
    .sort(
      (a, b) => Math.abs(a - current.value) - Math.abs(b - current.value)
    )[0];

const drawPage = async number => {
  const page = await doc.value.getPage(number);
  const size = page.getViewport({ scale: 1 });
  const entry = pages.value[number - 1];
  if (entry.width !== size.width || entry.height !== size.height)
    Object.assign(entry, { width: size.width, height: size.height });
  const at = { zoom, width: width.value };
  const viewport = page.getViewport({
    scale: drawScale(size, at.width * at.zoom, window.devicePixelRatio || 1),
  });
  const canvas = document.createElement('canvas');
  canvas.width = Math.floor(viewport.width);
  canvas.height = Math.floor(viewport.height);
  drawing = page.render({ canvasContext: canvas.getContext('2d'), viewport });
  await drawing.promise;
  const box = boxOf(number);
  if (closed || !box || !near.has(number)) {
    canvas.width = 0;
    return;
  }
  // o desenho antigo (esticado) fica na tela até este ficar pronto
  box.appendChild(canvas);
  erase(number);
  drawn.set(number, { canvas, ...at });
  page.cleanup();
};

// uma página por vez, a do meio da tela primeiro
const draw = async () => {
  if (busy) return;
  busy = true;
  let number = nextPage();
  while (number && !closed) {
    try {
      // eslint-disable-next-line no-await-in-loop
      await drawPage(number);
    } catch (error) {
      // página com defeito fica em branco; as outras seguem
      if (error?.name !== 'RenderingCancelledException') near.delete(number);
    }
    number = nextPage();
  }
  busy = false;
};

// zoom ou largura nova: o desenho em andamento já ficou velho
const redraw = () => {
  drawing?.cancel();
  draw();
};

usePdfZoom({
  scroller,
  sheet,
  onZoomed: next => {
    zoom = next;
    redraw();
  },
});

const onNear = entries => {
  entries.forEach(({ target, isIntersecting }) => {
    const number = Number(target.dataset.pdfPage);
    if (isIntersecting) near.add(number);
    else {
      near.delete(number);
      erase(number);
    }
  });
  draw();
};

const findCurrent = () => {
  scrolling = 0;
  if (closed || !scroller.value) return;
  const { scrollTop, clientHeight } = scroller.value;
  const tops = [...sheet.value.children].map(box => box.offsetTop);
  current.value = pageAt(tops, scrollTop + clientHeight / 2);
};
const onScroll = () => {
  if (!scrolling) scrolling = requestAnimationFrame(findCurrent);
};

const measure = () => {
  const next = scroller.value?.clientWidth || 0;
  if (!next || next === width.value) return;
  // celular girado: as páginas mudam de tamanho e a leitura continua no mesmo ponto
  const top = (scroller.value.scrollTop * next) / (width.value || next);
  width.value = next;
  nextTick(() => scroller.value?.scrollTo({ top }));
  if (drawn.size) redraw();
};

const close = () => {
  closed = true;
  drawing?.cancel();
  watcher?.disconnect();
  window.removeEventListener('resize', measure);
  [...drawn.keys()].forEach(erase);
  file?.close();
};

const load = async () => {
  try {
    file = await openPdf(props.url, ({ loaded, total }) => {
      percent.value = total ? Math.min(99, (loaded / total) * 100) : 0;
    });
    if (closed) {
      file.close();
      return;
    }
    const opened = await file.ready;
    const first = (await opened.getPage(1)).getViewport({ scale: 1 });
    if (closed) return;
    doc.value = opened;
    pages.value = Array.from({ length: opened.numPages }, (_, index) => ({
      number: index + 1,
      width: first.width,
      height: first.height,
    }));
  } catch (error) {
    if (!closed)
      emit('failed', error?.name === 'PasswordException' ? 'password' : 'load');
  }
};

watch(
  pages,
  () => {
    if (!pages.value.length || watcher) return;
    watcher = new IntersectionObserver(onNear, {
      root: scroller.value,
      rootMargin: '80% 0px',
    });
    [...sheet.value.children].forEach(box => watcher.observe(box));
  },
  { flush: 'post' }
);

onMounted(() => {
  measure();
  window.addEventListener('resize', measure);
  load();
});
onBeforeUnmount(close);
</script>

<template>
  <div class="pdf-reader" data-pdf-reader>
    <div ref="scroller" class="pdf-reader__scroll" @scroll.passive="onScroll">
      <div ref="sheet" class="pdf-reader__sheet" :style="sheetStyle">
        <div
          v-for="page in pages"
          :key="page.number"
          class="pdf-reader__page"
          :style="pageStyle(page)"
          :data-pdf-page="page.number"
        />
      </div>
    </div>
    <div v-if="!pages.length" class="pdf-reader__loading">
      <span class="i-lucide-loader-circle animate-spin size-8" />
      <span class="text-sm">
        {{ t('OUTSIDER_WHATSAPP.FILE_VIEWER.LOADING') }}
        <template v-if="percent">{{ `${Math.round(percent)}%` }}</template>
      </span>
    </div>
    <span v-else class="pdf-reader__count" data-pdf-count>
      {{
        t('OUTSIDER_WHATSAPP.FILE_VIEWER.PAGE', {
          page: current,
          total: pages.length,
        })
      }}
    </span>
  </div>
</template>

<style scoped>
.pdf-reader {
  position: relative;
  width: 100%;
  height: 100%;
}
.pdf-reader__scroll {
  width: 100%;
  height: 100%;
  overflow: auto;
  touch-action: pan-x pan-y;
  overscroll-behavior: contain;
}
/* tudo cresce junto com o zoom, até o espaço entre as páginas: a posição do dedo continua sendo a mesma no papel */
.pdf-reader__sheet {
  --zoom: 1;
  position: relative;
  width: calc(var(--page) * var(--zoom));
  min-height: 100%;
  transform-origin: 0 0;
}
.pdf-reader__page {
  position: relative;
  width: 100%;
  height: calc(var(--page) * var(--zoom) * var(--ratio));
  margin-bottom: calc(8px * var(--zoom));
  overflow: hidden;
  background: #fff;
}
.pdf-reader__page:last-child {
  margin-bottom: 0;
}
.pdf-reader__page :deep(canvas) {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
}
.pdf-reader__loading {
  position: absolute;
  inset: 0;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 12px;
  color: rgb(255 255 255 / 0.7);
}
.pdf-reader__count {
  position: absolute;
  bottom: 16px;
  left: 50%;
  padding: 4px 12px;
  font-size: 12px;
  font-variant-numeric: tabular-nums;
  pointer-events: none;
  background: rgb(11 20 26 / 0.75);
  border-radius: 999px;
  transform: translateX(-50%);
}
</style>
