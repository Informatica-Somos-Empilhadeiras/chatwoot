<script setup>
// OUTSIDER (app Somos Chat): aba Favoritos do telefone: os números marcados com a estrela, em cartões com a foto. Um toque
// no cartão liga; a estrela do canto tira dos favoritos. Ficam no servidor (favorites.js), não somem ao trocar de celular.
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { dial } from '../phone';
import { formatPhone } from '../format';
import { colleagueOf, presenceOf } from './techStore';
import { favoritesState } from './favorites';
import TechStar from './TechStar.vue';

defineProps({
  // de onde se marca o primeiro favorito (o botão da tela vazia)
  from: { type: String, default: 'recentes' },
});
const emit = defineEmits(['open']);
const { t } = useI18n();

const PRESENCE = {
  online: 'bg-[#22c55e]',
  in_call: 'bg-[#ef4444]',
  busy: 'bg-[#f59e0b]',
  push: 'bg-[#f59e0b]',
  offline: 'bg-[#94a3b8]',
};

const isExtension = item => item.number.length <= 4;
const personOf = item =>
  isExtension(item) ? colleagueOf(item.number) || null : null;

const nameOf = item =>
  item.name || personOf(item)?.name || formatPhone(item.number);

const numberOf = item =>
  isExtension(item)
    ? t('OUTSIDER_VOICE.TECH.FAVORITE_EXTENSION', { extension: item.number })
    : formatPhone(item.number);

const call = item => {
  const error = dial(item.number);
  if (error) useAlert(t(`OUTSIDER_VOICE.PHONE.ERRORS.${error}`));
};
</script>

<template>
  <div class="p-3.5">
    <div
      v-if="!favoritesState.list.length"
      class="flex flex-col items-center gap-3 px-6 py-12 text-center"
    >
      <span
        class="grid rounded-full size-16 place-content-center bg-[#e1f5e3] text-[#00663B]"
      >
        <span class="i-lucide-star size-8" />
      </span>
      <p class="mb-0 text-base font-semibold text-n-slate-12">
        {{ t('OUTSIDER_VOICE.TECH.FAVORITES_EMPTY') }}
      </p>
      <p class="mb-0 text-sm text-n-slate-11">
        {{ t('OUTSIDER_VOICE.TECH.FAVORITES_HINT') }}
      </p>
      <button
        type="button"
        class="px-4 mt-2 text-sm font-semibold text-white rounded-full h-10 bg-[#00663B]"
        @click="emit('open', from)"
      >
        {{
          from === 'ramais'
            ? t('OUTSIDER_VOICE.TECH.FAVORITES_FROM_TEAM')
            : t('OUTSIDER_VOICE.TECH.FAVORITES_FROM_RECENT')
        }}
      </button>
    </div>
    <template v-else>
      <div class="grid grid-cols-2 gap-3">
        <div
          v-for="item in favoritesState.list"
          :key="item.number"
          class="relative border rounded-2xl border-n-weak active:bg-n-alpha-1"
        >
          <button
            type="button"
            class="flex flex-col items-center w-full min-w-0 px-3 pt-5 pb-4"
            :aria-label="
              t('OUTSIDER_VOICE.TECH.CALL_TO', { name: nameOf(item) })
            "
            :data-testid="`outsider-tech-favorite-${item.number}`"
            @click="call(item)"
          >
            <span class="relative">
              <Avatar
                :name="nameOf(item)"
                :src="item.thumbnail || personOf(item)?.thumbnail || ''"
                :size="72"
                rounded-full
              />
              <span
                v-if="personOf(item)"
                class="absolute bottom-0.5 end-0.5 size-4 rounded-full border-[2.5px] border-n-solid-1"
                :class="PRESENCE[presenceOf(personOf(item))]"
              />
            </span>
            <span
              class="w-full mt-3 text-[15px] font-semibold text-center truncate text-n-slate-12"
            >
              {{ nameOf(item) }}
            </span>
            <span
              class="w-full mt-0.5 text-[13px] text-center truncate text-n-slate-11"
            >
              {{ numberOf(item) }}
            </span>
          </button>
          <TechStar
            :number="item.number"
            :name="nameOf(item)"
            :thumbnail="item.thumbnail || ''"
            class="absolute top-0.5 end-0.5"
          />
        </div>
      </div>
      <p
        v-if="favoritesState.loaded"
        class="flex items-center gap-3 px-4 py-3 mt-5 mb-0 text-[13px] leading-5 rounded-xl bg-[#eff8f0] text-[#14532d] dark:bg-n-alpha-2 dark:text-n-slate-11"
      >
        <span class="i-lucide-check size-4 shrink-0" />
        {{ t('OUTSIDER_VOICE.TECH.FAVORITES_SAVED') }}
      </p>
    </template>
  </div>
</template>
