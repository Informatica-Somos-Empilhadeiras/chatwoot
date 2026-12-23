<script setup>
// OUTSIDER (app Somos Chat): aba Favoritos do telefone: os números marcados com a estrela, em fotos grandes; um toque
// liga, segurar tira dos favoritos.
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { dial } from '../phone';
import { formatPhone } from '../format';
import { colleagueOf } from './techStore';
import { favoritesState, toggleFavorite } from './favorites';

const emit = defineEmits(['open']);
const { t } = useI18n();

const nameOf = item =>
  item.name ||
  (item.number.length <= 4 ? colleagueOf(item.number)?.name : '') ||
  formatPhone(item.number);

const call = item => {
  const error = dial(item.number);
  if (error) useAlert(t(`OUTSIDER_VOICE.PHONE.ERRORS.${error}`));
};
</script>

<template>
  <div class="p-4">
    <div
      v-if="!favoritesState.list.length"
      class="flex flex-col items-center gap-3 px-6 py-12 text-center"
    >
      <span class="grid rounded-full size-16 place-content-center bg-[#e6f4ea] text-[#00663B]">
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
        @click="emit('open', 'recentes')"
      >
        {{ t('OUTSIDER_VOICE.TECH.FAVORITES_FROM_RECENT') }}
      </button>
    </div>
    <div v-else class="grid grid-cols-3 gap-x-2 gap-y-5">
      <button
        v-for="item in favoritesState.list"
        :key="item.number"
        type="button"
        class="flex flex-col items-center gap-2 min-w-0"
        @click="call(item)"
        @contextmenu.prevent="toggleFavorite(item)"
      >
        <span class="relative">
          <Avatar
            :name="nameOf(item)"
            :src="item.thumbnail || colleagueOf(item.number)?.thumbnail || ''"
            :size="72"
            rounded-full
          />
          <span
            class="absolute grid rounded-full -bottom-1 -end-1 size-7 place-content-center bg-[#3EAC34] text-white ring-2 ring-n-solid-1"
          >
            <span class="i-lucide-phone size-3.5" />
          </span>
        </span>
        <span class="w-full text-sm font-semibold text-center truncate text-n-slate-12">
          {{ nameOf(item) }}
        </span>
        <span class="-mt-2 text-xs text-n-slate-11 truncate w-full text-center">
          {{ formatPhone(item.number) }}
        </span>
      </button>
    </div>
  </div>
</template>
