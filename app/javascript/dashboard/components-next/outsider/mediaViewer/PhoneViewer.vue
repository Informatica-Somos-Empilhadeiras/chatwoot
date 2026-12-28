<script setup>
// OUTSIDER: o visualizador de fotos e vídeos no celular, com os gestos da galeria (usePhotoGestures): pinça ou dois toques
// aproximam, um dedo passa para a próxima ou a anterior e, para baixo, fecha. Em cima, quem mandou, quando e a posição;
// embaixo, as miniaturas. Quem sabe a lista e o que cada botão faz é o MediaViewer, que abre este quando só há dedo na tela.
// Da foto anterior e da próxima só a miniatura é carregada: a inteira vem quando chega a vez dela (4G).
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  reactive,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';
import { pictureUrl } from 'dashboard/helper/outsider/pictures';
import { onAppBack } from 'dashboard/routes/dashboard/outsider/app/nativeApp';
import { usePhotoGestures } from './usePhotoGestures';
import { canShareFile, shareFile } from './shareFile';

const props = defineProps({
  items: { type: Array, required: true },
  index: { type: Number, required: true },
  senderName: { type: String, default: '' },
  when: { type: String, default: '' },
  fileName: { type: String, default: '' },
  canForward: { type: Boolean, default: false },
  canJump: { type: Boolean, default: false },
  isDownloading: { type: Boolean, default: false },
  autoPlay: { type: Boolean, default: false },
});
const emit = defineEmits(['go', 'close', 'download', 'forward', 'jump']);

const { t } = useI18n();
const stage = ref(null);
const track = ref(null);
const backdrop = ref(null);
const strip = ref(null);

const keyOf = item => item.id || item.data_url;
const thumbOf = item => item.thumb_url || pictureUrl(item.data_url);
const isImage = item => item.file_type === 'image';
const isVideo = item => ['video', 'ig_reel'].includes(item.file_type);

const total = computed(() => props.items.length);
const current = computed(() => props.items[props.index]);
const slides = computed(() =>
  [props.index - 1, props.index, props.index + 1]
    .filter(position => props.items[position])
    .map(position => ({
      key: keyOf(props.items[position]),
      item: props.items[position],
      offset: position - props.index,
    }))
);

// fotos inteiras que já chegaram, e as que não abriram
const loaded = reactive(new Set());
const broken = reactive(new Set());

// só troca a miniatura pela inteira quando dá para desenhar na hora, sem piscar
const onLoaded = async (event, key) => {
  try {
    await event.target.decode();
  } catch {
    // o navegador desenha quando der
  }
  loaded.add(key);
};

const angle = ref(0);
const bare = ref(false);
const zoomed = ref(false);

// ---------- dicas na primeira vez ----------
const HINTS_SEEN = 'outsider-viewer-hints';
const hint = ref('');
let hintTimer = null;
const showHints = () => {
  try {
    if (localStorage.getItem(HINTS_SEEN)) return;
    localStorage.setItem(HINTS_SEEN, '1');
  } catch {
    return;
  }
  const steps = [
    isImage(current.value) && 'PINCH',
    total.value > 1 && 'SWIPE',
  ].filter(Boolean);
  const next = () => {
    hint.value = steps.shift() || '';
    if (hint.value) hintTimer = setTimeout(next, 2800);
  };
  next();
};

const { reset } = usePhotoGestures({
  stage,
  track,
  backdrop,
  photo: () =>
    track.value?.querySelector('[data-viewer-current] [data-viewer-photo]') ||
    null,
  turned: () => angle.value % 180 !== 0,
  hasPrevious: () => props.index > 0,
  hasNext: () => props.index < total.value - 1,
  onGo: direction => emit('go', props.index + direction),
  onClose: () => emit('close'),
  onTap: () => {
    bare.value = !bare.value;
  },
  onZoom: value => {
    zoomed.value = value;
  },
});

const showThumb = () => {
  const active = strip.value?.children[props.index];
  if (!active) return;
  const left =
    active.offsetLeft - (strip.value.clientWidth - active.clientWidth) / 2;
  strip.value.scrollTo({ left, behavior: 'smooth' });
};
// depois que a tela já trocou a foto e antes de ela ser desenhada: a faixa volta ao centro sem piscar
watch(
  () => keyOf(current.value),
  () => {
    angle.value = 0;
    reset();
    showThumb();
  },
  { flush: 'post' }
);

const rotate = async () => {
  angle.value += 90;
  await nextTick();
  reset();
};

// ---------- compartilhar ----------
const sheetOpen = ref(false);
const isSharing = ref(false);
const share = async () => {
  isSharing.value = true;
  try {
    await shareFile({
      url: current.value.download_url || pictureUrl(current.value.data_url),
      name: props.fileName || 'foto.jpg',
    });
  } catch {
    useAlert(t('OUTSIDER_WHATSAPP.VIEWER.SHARE_ERROR'));
  } finally {
    isSharing.value = false;
  }
};
const actions = computed(() =>
  [
    props.canForward && {
      key: 'FORWARD',
      icon: 'i-lucide-forward',
      label: t('OUTSIDER_WHATSAPP.FORWARD.BUTTON'),
      run: () => emit('forward'),
    },
    canShareFile() && {
      key: 'SHARE',
      icon: 'i-lucide-share-2',
      label: t('OUTSIDER_WHATSAPP.VIEWER.SHARE_OUT'),
      run: share,
    },
    props.canJump && {
      key: 'JUMP',
      icon: 'i-lucide-message-square-text',
      label: t('OUTSIDER_WHATSAPP.VIEWER.GO_TO_MESSAGE'),
      run: () => emit('jump'),
    },
    isImage(current.value) && {
      key: 'ROTATE',
      icon: 'i-lucide-rotate-cw',
      label: t('OUTSIDER_WHATSAPP.VIEWER.ROTATE'),
      run: rotate,
    },
  ].filter(Boolean)
);
const run = action => {
  sheetOpen.value = false;
  action.run();
};

// o Voltar do celular fecha primeiro o menu, depois o visualizador
let stopBack = null;
const back = () => {
  if (sheetOpen.value) sheetOpen.value = false;
  else emit('close');
};
onMounted(() => {
  stopBack = onAppBack(back);
  strip.value?.children[props.index]?.scrollIntoView({
    inline: 'center',
    block: 'nearest',
  });
  showHints();
});
onBeforeUnmount(() => {
  stopBack?.();
  clearTimeout(hintTimer);
});
</script>

<template>
  <TeleportWithDirection to="body">
    <div
      class="pv"
      :class="{ 'is-bare': bare, 'is-zoomed': zoomed }"
      data-media-viewer
      data-viewer-phone
    >
      <div ref="backdrop" class="pv__backdrop" />
      <div ref="stage" class="pv__stage" data-viewer-stage>
        <div ref="track" class="pv__track">
          <div
            v-for="slide in slides"
            :key="slide.key"
            class="pv__slide"
            :style="{
              transform: `translate3d(calc(${slide.offset} * (100% + 16px)), 0, 0)`,
            }"
            :data-viewer-current="slide.offset === 0 ? '' : null"
          >
            <div v-if="isImage(slide.item)" class="pv__photo" data-viewer-photo>
              <div
                class="pv__turn"
                :class="{
                  'is-turned': slide.offset === 0 && angle % 180 !== 0,
                }"
                :style="{
                  transform: `translate(-50%, -50%) rotate(${slide.offset === 0 ? angle : 0}deg)`,
                }"
              >
                <img
                  v-if="!loaded.has(slide.key)"
                  :src="thumbOf(slide.item)"
                  alt=""
                  draggable="false"
                />
                <img
                  v-if="slide.offset === 0 || loaded.has(slide.key)"
                  :src="pictureUrl(slide.item.data_url)"
                  alt=""
                  draggable="false"
                  :class="{ 'is-coming': !loaded.has(slide.key) }"
                  @load="onLoaded($event, slide.key)"
                  @error="broken.add(slide.key)"
                />
              </div>
              <span
                v-if="
                  slide.offset === 0 &&
                  !loaded.has(slide.key) &&
                  !broken.has(slide.key)
                "
                class="pv__waiting"
              >
                <Icon
                  icon="i-lucide-loader-circle"
                  class="size-7 animate-spin"
                />
              </span>
            </div>
            <template v-else-if="isVideo(slide.item)">
              <video
                v-if="slide.offset === 0"
                :src="slide.item.data_url"
                :poster="slide.item.thumb_url || undefined"
                controls
                playsinline
                :autoplay="autoPlay"
                class="pv__video"
              />
              <img
                v-else-if="slide.item.thumb_url"
                :src="slide.item.thumb_url"
                alt=""
                class="pv__video"
              />
              <Icon v-else icon="i-lucide-film" class="size-12 text-white/50" />
            </template>
            <div v-else class="flex flex-col items-center w-full gap-6 px-6">
              <span
                class="grid rounded-full size-28 place-items-center pv-gold"
              >
                <Icon icon="i-lucide-headphones" class="size-12" />
              </span>
              <audio
                v-if="slide.offset === 0"
                :src="slide.item.data_url"
                :autoplay="autoPlay"
                controls
                class="w-full"
              />
            </div>
          </div>
        </div>
      </div>

      <header class="pv__top">
        <button
          type="button"
          class="pv__icon"
          :aria-label="t('OUTSIDER_WHATSAPP.VIEWER.BACK')"
          data-viewer-close
          @click="emit('close')"
        >
          <Icon icon="i-lucide-chevron-left" class="size-7" />
        </button>
        <div class="flex-1 min-w-0">
          <p class="mb-0 text-base font-semibold truncate">{{ senderName }}</p>
          <p class="mb-0 text-xs truncate text-white/65">{{ when }}</p>
        </div>
        <span
          v-if="total > 1"
          class="px-1 text-sm font-semibold tabular-nums shrink-0"
          data-viewer-position
        >
          {{
            t('OUTSIDER_WHATSAPP.VIEWER.COUNT', { current: index + 1, total })
          }}
        </span>
        <button
          v-if="actions.length"
          type="button"
          class="pv__icon"
          :aria-label="t('OUTSIDER_WHATSAPP.VIEWER.SHARE')"
          :disabled="isSharing"
          data-viewer-share
          @click="sheetOpen = true"
        >
          <Icon
            :icon="isSharing ? 'i-lucide-loader-circle' : 'i-lucide-share-2'"
            class="size-6"
            :class="{ 'animate-spin': isSharing }"
          />
        </button>
        <button
          type="button"
          class="pv__icon"
          :aria-label="t('OUTSIDER_WHATSAPP.VIEWER.DOWNLOAD')"
          :disabled="isDownloading"
          data-viewer-download
          @click="emit('download')"
        >
          <Icon
            :icon="
              isDownloading ? 'i-lucide-loader-circle' : 'i-lucide-download'
            "
            class="size-6"
            :class="{ 'animate-spin': isDownloading }"
          />
        </button>
      </header>

      <p v-if="hint" :key="hint" class="pv__hint" data-viewer-hint>
        <Icon
          :icon="
            hint === 'PINCH' ? 'i-lucide-maximize' : 'i-lucide-chevron-left'
          "
          class="size-5"
        />
        {{ t(`OUTSIDER_WHATSAPP.VIEWER.${hint}`) }}
      </p>

      <footer v-if="total > 1" class="pv__bottom">
        <div ref="strip" class="pv__strip">
          <button
            v-for="(item, position) in items"
            :key="keyOf(item)"
            type="button"
            class="pv__thumb"
            :class="{ 'is-on': position === index }"
            :aria-label="
              t('OUTSIDER_WHATSAPP.VIEWER.COUNT', {
                current: position + 1,
                total,
              })
            "
            data-thumb
            @click="emit('go', position)"
          >
            <img
              v-if="isImage(item) || item.thumb_url"
              :src="thumbOf(item)"
              alt=""
              loading="lazy"
            />
            <Icon
              v-if="isVideo(item)"
              icon="i-lucide-play"
              class="absolute m-auto inset-0 size-5"
            />
            <span
              v-else-if="!isImage(item)"
              class="grid size-full place-items-center pv-gold"
            >
              <Icon icon="i-lucide-headphones" class="size-5" />
            </span>
          </button>
        </div>
      </footer>

      <div
        v-if="sheetOpen"
        class="pv__sheet"
        data-viewer-sheet
        @click.self="sheetOpen = false"
      >
        <ul>
          <li v-for="action in actions" :key="action.key">
            <button
              type="button"
              :data-viewer-action="action.key"
              @click="run(action)"
            >
              <Icon :icon="action.icon" class="size-6 shrink-0" />
              {{ action.label }}
            </button>
          </li>
        </ul>
      </div>
    </div>
  </TeleportWithDirection>
</template>

<style scoped>
.pv {
  position: fixed;
  z-index: 9999;
  top: 0;
  right: 0;
  left: 0;
  overflow: hidden;
  height: var(--outsider-app-height, 100vh);
  color: #fff;
  user-select: none;
  -webkit-user-select: none;
}

.pv__backdrop {
  position: absolute;
  background: #000;
  inset: 0;
}

.pv__stage {
  position: absolute;
  inset: 0;
  touch-action: none;
}

.pv__track,
.pv__slide,
.pv__photo {
  position: absolute;
  inset: 0;
}

.pv__slide {
  display: grid;
  place-items: center;
}

/* a foto girada de lado usa a altura da tela como largura */
.pv__turn {
  position: absolute;
  top: 50%;
  left: 50%;
  width: 100%;
  height: 100%;
}

.pv__turn.is-turned {
  width: var(--outsider-app-height, 100vh);
  height: 100vw;
}

.pv__turn img {
  position: absolute;
  width: 100%;
  height: 100%;
  inset: 0;
  object-fit: contain;
  -webkit-touch-callout: none;
}

.pv__turn .is-coming {
  opacity: 0;
}

.pv__waiting {
  position: absolute;
  display: grid;
  inset: 0;
  opacity: 0;
  animation: pv-appear 0.2s 0.5s forwards;
  pointer-events: none;
  place-items: center;
}

@keyframes pv-appear {
  to {
    opacity: 0.9;
  }
}

.pv__video {
  max-width: 100%;
  max-height: 100%;
}

.pv-gold {
  background: #f59e0b;
}

.pv__top,
.pv__bottom {
  position: absolute;
  right: 0;
  left: 0;
  transition: opacity 0.18s;
}

.pv__top {
  top: 0;
  display: flex;
  align-items: center;
  gap: 0.125rem;
  padding: calc(0.5rem + env(safe-area-inset-top, 0px)) 0.375rem 1.5rem 0.125rem;
  background: linear-gradient(rgba(0, 0, 0, 0.72), transparent);
  pointer-events: none;
}

.pv__top > * {
  pointer-events: auto;
}

.pv__bottom {
  bottom: 0;
  padding: 1.75rem 0 calc(1.25rem + env(safe-area-inset-bottom, 0px));
  background: linear-gradient(transparent, rgba(0, 0, 0, 0.72));
  pointer-events: none;
}

.is-bare .pv__top,
.is-bare .pv__bottom,
.is-zoomed .pv__bottom {
  opacity: 0;
}

.is-bare .pv__top > *,
.is-bare .pv__strip,
.is-zoomed .pv__strip {
  pointer-events: none;
}

.pv__icon {
  display: grid;
  width: 2.75rem;
  height: 2.75rem;
  flex: none;
  padding: 0;
  border-radius: 999px;
  color: #fff;
  place-items: center;
}

.pv__icon:active {
  background: rgba(255, 255, 255, 0.16);
}

.pv__strip {
  position: relative;
  display: flex;
  align-items: center;
  overflow-x: auto;
  height: 4.25rem;
  /* a primeira e a última também param no meio */
  padding: 0 calc(50% - 2rem);
  gap: 0.375rem;
  overscroll-behavior-x: contain;
  pointer-events: auto;
  scrollbar-width: none;
}

.pv__strip::-webkit-scrollbar {
  display: none;
}

.pv__thumb {
  position: relative;
  overflow: hidden;
  width: 3.25rem;
  height: 3.25rem;
  flex: none;
  padding: 0;
  border-radius: 0.5rem;
  background: rgba(255, 255, 255, 0.12);
  opacity: 0.62;
  transition:
    width 0.18s,
    height 0.18s,
    opacity 0.18s;
}

.pv__thumb.is-on {
  width: 4rem;
  height: 4rem;
  box-shadow: 0 0 0 3px #90eb54;
  opacity: 1;
}

.pv__thumb img {
  width: 100%;
  height: 100%;
  object-fit: cover;
}

.pv__hint {
  position: absolute;
  bottom: calc(7.5rem + env(safe-area-inset-bottom, 0px));
  left: 50%;
  display: flex;
  width: max-content;
  align-items: center;
  padding: 0.625rem 1rem;
  margin: 0;
  border: 1px solid rgba(255, 255, 255, 0.45);
  border-radius: 999px;
  animation: pv-hint 2.8s forwards;
  background: rgba(0, 0, 0, 0.6);
  font-size: 0.875rem;
  font-weight: 600;
  gap: 0.5rem;
  pointer-events: none;
  transform: translateX(-50%);
}

@keyframes pv-hint {
  0%,
  100% {
    opacity: 0;
  }

  12%,
  88% {
    opacity: 1;
  }
}

.pv__sheet {
  position: absolute;
  display: flex;
  align-items: flex-end;
  background: rgba(0, 0, 0, 0.5);
  inset: 0;
}

.pv__sheet ul {
  width: 100%;
  padding: 0.75rem 0 calc(0.75rem + env(safe-area-inset-bottom, 0px));
  margin: 0;
  border-radius: 1.25rem 1.25rem 0 0;
  background: #1f2c33;
  list-style: none;
}

.pv__sheet button {
  display: flex;
  width: 100%;
  min-height: 3.25rem;
  align-items: center;
  padding: 0 1.25rem;
  border-radius: 0;
  color: #fff;
  font-size: 1rem;
  gap: 1rem;
  text-align: start;
}

.pv__sheet button:active {
  background: rgba(255, 255, 255, 0.08);
}
</style>
