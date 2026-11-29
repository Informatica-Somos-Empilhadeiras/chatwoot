<script setup>
// OUTSIDER: passo a passo com foco. O ponto do passo fica aceso (recorte com borda verde) e o resto da tela escurece;
// o cartão fica ao lado do ponto com Próximo e Pular. Antes de cada passo abre a tela dele, se for outra, e espera o
// ponto aparecer (até 5 s). Ponto que não aparece (outro perfil, celular) não trava: o cartão fica no meio com o
// aviso. A tela embaixo não recebe cliques enquanto o passo a passo roda.
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { useRouter, useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useEventListener, useWindowSize } from '@vueuse/core';
import Icon from 'next/icon/Icon.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';
import { novidadesState, endTour } from './novidadesStore';
import {
  absolutePath,
  findAnchor,
  anchorModule,
  findExact,
  revealNavOption,
  samePath,
} from './anchors';
// menu recolhido: o quadro do módulo abre para o passo mostrar a opção (e fecha depois)
import {
  closeFlyout,
  navPeek,
  navState,
} from '../navigation/desktop/navState';
import { formatBody } from './format';
import { useStepAccess } from './useStepAccess';

const { t } = useI18n();
const router = useRouter();
const route = useRoute();
const { width: winW, height: winH } = useWindowSize();

const tour = computed(() => novidadesState.tour);
const { allowedSteps } = useStepAccess();
// só os passos de telas e opções que a pessoa acessa
const steps = computed(() => allowedSteps(tour.value.item));
let direction = 1;
const step = computed(() => steps.value[tour.value.index] || null);
const isLast = computed(() => tour.value.index >= steps.value.length - 1);

const rect = ref(null);
const searching = ref(false);
const missing = ref(false);
const card = ref(null);
const cardSize = ref({ w: 360, h: 200 });
let target = null;
let frame = null;
let undoReveal = null;
const unreveal = () => {
  if (undoReveal) undoReveal();
  undoReveal = null;
};
let run = 0;

const PAD = 6;
const GAP = 16;

let lastFind = 0;
const measure = () => {
  // a tela redesenhou o ponto (lista carregou, aba trocou): acha de novo
  if (
    step.value?.anchor &&
    !searching.value &&
    (!target || !target.isConnected) &&
    Date.now() - lastFind > 250
  ) {
    lastFind = Date.now();
    const again = findAnchor(step.value.anchor);
    if (again) {
      target = again;
      missing.value = false;
    }
  }
  if (target && target.isConnected) {
    const box = target.getBoundingClientRect();
    if (box.width > 0 && box.height > 0) {
      const next = {
        left: box.left - PAD,
        top: box.top - PAD,
        width: box.width + PAD * 2,
        height: box.height + PAD * 2,
      };
      const old = rect.value;
      if (
        !old ||
        Math.abs(old.left - next.left) > 0.5 ||
        Math.abs(old.top - next.top) > 0.5 ||
        Math.abs(old.width - next.width) > 0.5 ||
        Math.abs(old.height - next.height) > 0.5
      )
        rect.value = next;
    }
  }
  if (card.value) {
    const { offsetWidth: w, offsetHeight: h } = card.value;
    if (w !== cardSize.value.w || h !== cardSize.value.h)
      cardSize.value = { w, h };
  }
  frame = window.requestAnimationFrame(measure);
};

const stopMeasure = () => {
  if (frame) window.cancelAnimationFrame(frame);
  frame = null;
};

const wait = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });

const showStep = async () => {
  unreveal();
  run += 1;
  const mine = run;
  target = null;
  rect.value = null;
  missing.value = false;
  if (!tour.value.active || !step.value) return;
  searching.value = true;

  if (step.value.route) {
    const path = absolutePath(novidadesState.accountId, step.value.route);
    if (!samePath(route.fullPath, path))
      await router.push(path).catch(() => {});
  }

  let found = null;
  if (step.value.anchor) {
    // a opção do menu primeiro (abrindo o quadro do menu recolhido); só depois o ícone do módulo
    const until = Date.now() + 5000;
    const exactUntil = Date.now() + 1500;
    while (!found && Date.now() < until && mine === run) {
      found = findExact(step.value.anchor);
      if (!found && !undoReveal) {
        // eslint-disable-next-line no-await-in-loop
        undoReveal = await revealNavOption(step.value.anchor, {
          closeFlyout,
          navPeek,
          navState,
        });
        if (mine !== run) return;
        found = findExact(step.value.anchor);
      }
      if (!found && Date.now() > exactUntil)
        found = findAnchor(step.value.anchor);
      if (!found) await wait(150); // eslint-disable-line no-await-in-loop
    }
  }
  if (mine !== run) return;
  searching.value = false;
  if (!found) {
    // opção do menu que não existe para esta pessoa (sem acesso ou desligada): o passo não aparece
    if (anchorModule(step.value.anchor)) {
      skipStep();
      return;
    }
    missing.value = !!step.value.anchor && !target;
    return;
  }
  const box = found.getBoundingClientRect();
  if (box.top < 0 || box.bottom > window.innerHeight)
    found.scrollIntoView({ block: 'center', inline: 'nearest' });
  target = found;
  await nextTick();
};

watch(
  () => tour.value.active && `${tour.value.index}`,
  active => {
    stopMeasure();
    if (!active) return;
    showStep();
    frame = window.requestAnimationFrame(measure);
  },
  { immediate: true }
);
onBeforeUnmount(() => {
  stopMeasure();
  unreveal();
});

const finish = done => {
  stopMeasure();
  unreveal();
  run += 1;
  target = null;
  rect.value = null;
  const returnTo = endTour({ done });
  if (returnTo) router.push(returnTo).catch(() => {});
};
const next = () => {
  direction = 1;
  if (isLast.value) finish(true);
  else tour.value.index += 1;
};
const previous = () => {
  direction = -1;
  if (tour.value.index > 0) tour.value.index -= 1;
};
// pula o passo que não aparece, no sentido em que a pessoa estava indo
function skipStep() {
  if (direction < 0 && tour.value.index > 0) tour.value.index -= 1;
  else if (isLast.value) finish(true);
  else tour.value.index += 1;
}

useEventListener(
  document,
  'keydown',
  event => {
    if (!tour.value.active) return;
    if (event.key === 'Escape') finish(false);
    else if (event.key === 'ArrowRight' || event.key === 'Enter') next();
    else if (event.key === 'ArrowLeft') previous();
    else return;
    event.preventDefault();
    event.stopPropagation();
  },
  { capture: true }
);

const phone = computed(() => winW.value < 640);

// cartão ao lado do ponto: direita, esquerda, embaixo ou em cima (o que couber); sem ponto, no meio
const cardStyle = computed(() => {
  const { w, h } = cardSize.value;
  const W = winW.value;
  const H = winH.value;
  const clampX = x => Math.max(12, Math.min(x, W - w - 12));
  const clampY = y => Math.max(12, Math.min(y, H - h - 12));
  const box = rect.value;
  if (phone.value) {
    const below = !box || box.top + box.height / 2 < H / 2;
    return below
      ? { left: '12px', right: '12px', bottom: '12px' }
      : { left: '12px', right: '12px', top: '12px' };
  }
  if (!box)
    return { left: `${(W - w) / 2}px`, top: `${clampY((H - h) / 2)}px` };
  const right = box.left + box.width + GAP;
  const left = box.left - GAP - w;
  const centerY = clampY(box.top + box.height / 2 - h / 2);
  if (right + w <= W - 12) return { left: `${right}px`, top: `${centerY}px` };
  if (left >= 12) return { left: `${left}px`, top: `${centerY}px` };
  const centerX = clampX(box.left + box.width / 2 - w / 2);
  const belowY = box.top + box.height + GAP;
  if (belowY + h <= H - 12) return { left: `${centerX}px`, top: `${belowY}px` };
  return { left: `${centerX}px`, top: `${clampY(box.top - GAP - h)}px` };
});

const holeStyle = computed(() => {
  const box = rect.value;
  if (!box) return null;
  return {
    left: `${box.left}px`,
    top: `${box.top}px`,
    width: `${box.width}px`,
    height: `${box.height}px`,
  };
});
</script>

<template>
  <TeleportWithDirection v-if="tour.active && step">
    <div class="fixed inset-0 z-[9995]" role="dialog" aria-modal="true">
      <!-- bloqueia a tela embaixo; sem ponto, escurece tudo -->
      <div
        class="absolute inset-0"
        :class="holeStyle ? 'bg-transparent' : 'bg-[rgba(10,12,16,0.65)]'"
      />
      <div
        v-if="holeStyle"
        class="absolute transition-all duration-200 ease-out pointer-events-none rounded-xl onov-hole"
        :style="holeStyle"
      />
      <div
        ref="card"
        class="absolute flex flex-col gap-1.5 p-4 sm:p-5 sm:w-[22.5rem] bg-n-solid-1 rounded-2xl shadow-2xl transition-[left,top] duration-200"
        :style="cardStyle"
      >
        <span
          class="text-xs font-semibold tracking-wide uppercase text-n-slate-10"
        >
          {{
            t('OUTSIDER_NOVIDADES.TOUR.STEP', {
              current: tour.index + 1,
              total: steps.length,
            })
          }}
        </span>
        <h3 class="mb-0 text-[17px] font-semibold text-n-slate-12">
          {{ step.title }}
        </h3>
        <div
          v-if="step.text"
          class="text-sm leading-relaxed text-n-slate-11 onov-body"
          v-html="formatBody(step.text)"
        />
        <p v-if="searching" class="mb-0 text-xs text-n-slate-10">
          {{ t('OUTSIDER_NOVIDADES.TOUR.SEARCHING') }}
        </p>
        <p
          v-else-if="missing"
          class="flex items-start gap-1.5 mb-0 text-xs text-n-amber-11"
        >
          <Icon icon="i-lucide-eye-off" class="size-3.5 mt-0.5 shrink-0" />
          {{ t('OUTSIDER_NOVIDADES.TOUR.MISSING') }}
        </p>
        <div class="flex items-center gap-2 pt-2">
          <button
            type="button"
            class="p-0 text-sm text-n-slate-11 hover:text-n-slate-12"
            @click="finish(false)"
          >
            {{ t('OUTSIDER_NOVIDADES.TOUR.SKIP') }}
          </button>
          <div class="flex items-center gap-1 ms-3 me-auto">
            <span
              v-for="(row, index) in steps"
              :key="index"
              class="h-2 rounded-full"
              :class="
                index === tour.index ? 'w-5 bg-n-brand' : 'w-2 bg-n-slate-6'
              "
            />
          </div>
          <button
            v-if="tour.index > 0"
            type="button"
            class="onov-btn onov-btn--sm"
            :aria-label="t('OUTSIDER_NOVIDADES.TOUR.BACK')"
            @click="previous"
          >
            <Icon icon="i-lucide-arrow-left" class="size-4" />
          </button>
          <button
            type="button"
            class="onov-btn onov-btn--primary onov-btn--sm"
            @click="next"
          >
            {{
              isLast
                ? t('OUTSIDER_NOVIDADES.TOUR.DONE')
                : t('OUTSIDER_NOVIDADES.TOUR.NEXT')
            }}
          </button>
        </div>
      </div>
    </div>
  </TeleportWithDirection>
</template>

<style scoped>
.onov-hole {
  box-shadow:
    0 0 0 4px #4ade80,
    0 0 0 9999px rgba(10, 12, 16, 0.65);
}
</style>
