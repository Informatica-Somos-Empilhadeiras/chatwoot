<script setup>
// OUTSIDER: janela das Novidades ao entrar. Mostra, uma por vez, as novas da pessoa (só as do perfil dela e dentro do
// período). Não fecha antes da última: sem X, sem Esc e sem clique fora até chegar ao fim (pedido do André,
// 2026-11-29). Cada uma conta como vista quando aparece; "Mostrar onde fica" roda o passo a passo e volta para a janela.
import { computed, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useEventListener } from '@vueuse/core';
import Icon from 'next/icon/Icon.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';
import NovidadeMedia from './NovidadeMedia.vue';
import {
  novidadesState,
  popupItem,
  closePopup,
  markSeen,
  startTour,
} from './novidadesStore';
import { formatBody, formatDay, kindStyle } from './format';
import { absolutePath } from './anchors';
import { useStepAccess } from './useStepAccess';

const { t } = useI18n();
const router = useRouter();
const { allowedSteps } = useStepAccess();

const popup = computed(() => novidadesState.popup);
const item = computed(() => popupItem());
const total = computed(() => popup.value.queue.length);
const isLast = computed(() => popup.value.index >= total.value - 1);
const shown = computed(
  () => !!item.value && !popup.value.paused && !novidadesState.tour.active
);

watch(
  () => shown.value && item.value?.id,
  id => {
    if (id) markSeen(item.value);
  },
  { immediate: true }
);

const next = () => {
  if (!isLast.value) popup.value.index += 1;
};
const previous = () => {
  if (popup.value.index > 0) popup.value.index -= 1;
};
const finish = () => {
  if (isLast.value) closePopup();
};
const openAction = () => {
  const path = item.value?.action_path;
  finish();
  if (path)
    router.push(absolutePath(novidadesState.accountId, path)).catch(() => {});
};
const showWhere = () => startTour(item.value);

useEventListener(document, 'keydown', event => {
  if (!shown.value) return;
  if (event.key === 'Escape') {
    event.preventDefault();
    event.stopPropagation();
    if (isLast.value) finish();
  } else if (event.key === 'ArrowRight') next();
  else if (event.key === 'ArrowLeft') previous();
});
</script>

<template>
  <TeleportWithDirection v-if="shown">
    <div
      class="fixed inset-0 z-[9990] flex items-end justify-center sm:items-center bg-[rgba(10,12,16,0.60)] sm:p-4"
      role="dialog"
      aria-modal="true"
    >
      <div
        class="flex flex-col w-full sm:max-w-[40rem] max-h-[92dvh] overflow-hidden bg-n-solid-1 rounded-t-2xl sm:rounded-2xl shadow-2xl"
      >
        <div class="relative h-48 sm:h-64 shrink-0">
          <NovidadeMedia
            :url="item.media_url"
            :media-kind="item.media_kind"
            :kind="item.kind"
          />
          <span
            class="absolute flex items-center gap-1 px-2.5 py-1 text-xs font-semibold text-white rounded-full top-3 start-3 bg-[rgba(10,12,16,0.30)] backdrop-blur"
          >
            <Icon icon="i-lucide-sparkles" class="size-3.5" />
            {{
              t('OUTSIDER_NOVIDADES.POPUP.COUNTER', {
                current: popup.index + 1,
                total,
              })
            }}
          </span>
          <button
            v-if="isLast"
            type="button"
            class="absolute flex items-center justify-center p-0 text-white rounded-full top-3 end-3 size-8 bg-[rgba(10,12,16,0.30)] hover:bg-[rgba(10,12,16,0.50)]"
            :aria-label="t('OUTSIDER_NOVIDADES.POPUP.CLOSE')"
            @click="finish"
          >
            <Icon icon="i-lucide-x" class="size-4" />
          </button>
        </div>

        <div class="flex flex-col min-h-0 gap-2 px-5 pt-4 pb-5 sm:px-7">
          <div class="flex items-center gap-2">
            <span
              class="px-2 py-0.5 text-xs font-semibold rounded-full"
              :class="kindStyle(item.kind).tag"
            >
              {{ t(`OUTSIDER_NOVIDADES.KINDS.${item.kind.toUpperCase()}`) }}
            </span>
            <span class="text-xs text-n-slate-11">
              {{ formatDay(item.published_at || item.created_at) }}
            </span>
          </div>
          <h2 class="mb-0 text-xl font-semibold leading-snug text-n-slate-12">
            {{ item.title }}
          </h2>
          <div
            class="overflow-y-auto text-[15px] leading-relaxed text-n-slate-11 onov-body"
            v-html="formatBody(item.body)"
          />

          <div class="flex flex-wrap items-center gap-2 pt-3">
            <div class="flex items-center gap-1.5 me-auto">
              <span
                v-for="(row, index) in popup.queue"
                :key="row.id || index"
                class="h-2 transition-all rounded-full"
                :class="
                  index === popup.index ? 'w-5 bg-n-brand' : 'w-2 bg-n-slate-6'
                "
              />
            </div>
            <button
              v-if="popup.index > 0"
              type="button"
              class="onov-btn"
              @click="previous"
            >
              <Icon icon="i-lucide-arrow-left" class="size-4" />
            </button>
            <button
              v-if="allowedSteps(item).length"
              type="button"
              class="onov-btn"
              @click="showWhere"
            >
              <Icon icon="i-lucide-play" class="size-4" />
              {{ t('OUTSIDER_NOVIDADES.SHOW_WHERE') }}
            </button>
            <button
              v-if="!isLast"
              type="button"
              class="onov-btn onov-btn--primary"
              @click="next"
            >
              {{ t('OUTSIDER_NOVIDADES.POPUP.NEXT') }}
              <Icon icon="i-lucide-arrow-right" class="size-4" />
            </button>
            <template v-else>
              <button
                v-if="item.action_path && !popup.preview"
                type="button"
                class="onov-btn"
                @click="openAction"
              >
                {{ item.action_label || t('OUTSIDER_NOVIDADES.OPEN_SCREEN') }}
              </button>
              <button
                type="button"
                class="onov-btn onov-btn--primary"
                @click="finish"
              >
                {{ t('OUTSIDER_NOVIDADES.POPUP.DONE') }}
              </button>
            </template>
          </div>
        </div>
      </div>
    </div>
  </TeleportWithDirection>
</template>
