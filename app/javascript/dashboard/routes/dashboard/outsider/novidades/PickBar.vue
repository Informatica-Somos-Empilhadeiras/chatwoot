<script setup>
// OUTSIDER: "Escolher na tela" do editor das Novidades. A barra fica embaixo enquanto o administrador navega até a
// tela certa (os cliques funcionam normalmente). "Apontar" liga a mira: o elemento sob o mouse fica contornado e o
// próximo clique vira o ponto do passo (anchors.js), sem acionar o botão da tela. "Usar esta tela" guarda só a tela
// (o botão "Abrir a tela" da novidade). Esc cancela. Depois volta para o editor com o rascunho como estava.
import { computed, ref, watch, onBeforeUnmount } from 'vue';
import { useRouter, useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useEventListener } from '@vueuse/core';
import Icon from 'next/icon/Icon.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';
import { novidadesState } from './novidadesStore';
import { buildAnchor, relativePath, targetOf } from './anchors';

const { t } = useI18n();
const router = useRouter();
const route = useRoute();

const picker = computed(() => novidadesState.picker);
const aiming = ref(false);
const hover = ref(null);
const bar = ref(null);

const here = computed(() => relativePath(route.fullPath));

const back = () => {
  const returnTo = picker.value?.returnTo;
  novidadesState.picker = null;
  aiming.value = false;
  hover.value = null;
  if (returnTo) router.push(returnTo).catch(() => {});
};

const save = patch => {
  const { editor } = novidadesState;
  const { stepIndex, mode } = picker.value;
  if (editor) {
    if (mode === 'route') {
      editor.form.action_path = here.value || '';
    } else {
      const stepRow = editor.form.steps[stepIndex];
      if (stepRow) Object.assign(stepRow, patch);
    }
  }
  back();
};

const insideBar = el => bar.value && bar.value.contains(el);

const onMove = event => {
  if (!aiming.value || insideBar(event.target)) {
    hover.value = null;
    return;
  }
  const target = targetOf(event.target);
  if (!target) return;
  const box = target.getBoundingClientRect();
  hover.value = {
    left: `${box.left - 4}px`,
    top: `${box.top - 4}px`,
    width: `${box.width + 8}px`,
    height: `${box.height + 8}px`,
    label: buildAnchor(target)?.label || '',
  };
};

const swallow = event => {
  if (!aiming.value || insideBar(event.target)) return;
  event.preventDefault();
  event.stopPropagation();
  event.stopImmediatePropagation();
};

const onClick = event => {
  if (!aiming.value || insideBar(event.target)) return;
  swallow(event);
  const anchor = buildAnchor(event.target);
  if (!anchor) return;
  save({ anchor, route: here.value || '' });
};

const opts = { capture: true };
useEventListener(document, 'mousemove', onMove, opts);
useEventListener(document, 'pointerdown', swallow, opts);
useEventListener(document, 'mousedown', swallow, opts);
useEventListener(document, 'mouseup', swallow, opts);
useEventListener(document, 'pointerup', swallow, opts);
useEventListener(document, 'click', onClick, opts);
useEventListener(
  document,
  'keydown',
  event => {
    if (!picker.value || event.key !== 'Escape') return;
    event.preventDefault();
    if (aiming.value) {
      aiming.value = false;
      hover.value = null;
    } else back();
  },
  opts
);

watch(picker, value => {
  if (!value) {
    aiming.value = false;
    hover.value = null;
  }
});

onBeforeUnmount(() => {
  hover.value = null;
});

const useScreen = () => save({});
</script>

<template>
  <TeleportWithDirection v-if="picker">
    <div
      v-if="aiming && hover"
      class="fixed z-[9997] pointer-events-none rounded-lg outline outline-2 outline-[#22c55e] bg-[#22c55e]/10"
      :style="hover"
    >
      <span
        v-if="hover.label"
        class="absolute start-0 -top-6 px-1.5 py-0.5 text-xs font-medium text-white rounded bg-[#15803d] whitespace-nowrap"
      >
        {{ hover.label }}
      </span>
    </div>
    <div
      ref="bar"
      class="fixed z-[9998] bottom-4 start-1/2 -translate-x-1/2 flex flex-wrap items-center gap-3 px-4 py-3 rounded-2xl shadow-2xl bg-n-slate-12 text-n-slate-1 max-w-[calc(100vw-2rem)]"
    >
      <Icon icon="i-lucide-crosshair" class="size-5 shrink-0" />
      <span class="text-sm">
        {{
          picker.mode === 'route'
            ? t('OUTSIDER_NOVIDADES.PICKER.ROUTE_HINT')
            : aiming
              ? t('OUTSIDER_NOVIDADES.PICKER.AIM_HINT')
              : t('OUTSIDER_NOVIDADES.PICKER.NAV_HINT')
        }}
      </span>
      <button
        v-if="picker.mode === 'route'"
        type="button"
        class="onov-btn onov-btn--primary onov-btn--sm"
        @click="useScreen"
      >
        {{ t('OUTSIDER_NOVIDADES.PICKER.USE_SCREEN') }}
      </button>
      <button
        v-else
        type="button"
        class="onov-btn onov-btn--primary onov-btn--sm"
        @click="aiming = !aiming"
      >
        {{
          aiming
            ? t('OUTSIDER_NOVIDADES.PICKER.STOP_AIM')
            : t('OUTSIDER_NOVIDADES.PICKER.AIM')
        }}
      </button>
      <button type="button" class="onov-btn onov-btn--sm" @click="back">
        {{ t('OUTSIDER_NOVIDADES.PICKER.CANCEL') }}
      </button>
    </div>
  </TeleportWithDirection>
</template>
