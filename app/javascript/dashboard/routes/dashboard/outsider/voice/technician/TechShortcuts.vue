<script setup>
// OUTSIDER (app Somos Chat): os atalhos do telefone, sempre no topo e do mesmo tamanho em todas as abas (nada pula ao
// trocar): Favoritos, Recentes, Teclado, Contatos e Ramais. O técnico só liga para ramais: Ramais, Recentes e Favoritos.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { unseenMissed } from './techStore';

const props = defineProps({
  tab: { type: String, required: true },
  tabs: { type: Array, required: true },
});
const emit = defineEmits(['open']);

const ICONS = {
  favoritos: 'i-lucide-star',
  recentes: 'i-lucide-clock',
  teclado: 'i-lucide-grip',
  contatos: 'i-lucide-square-user-round',
  ramais: 'i-lucide-users',
};

const { t } = useI18n();
const missed = computed(() => unseenMissed());
const isOn = key => props.tab === key;
</script>

<template>
  <nav
    class="flex justify-around px-2 pt-3 pb-4"
    :aria-label="t('OUTSIDER_VOICE.TECH.TITLE')"
    data-testid="outsider-tech-shortcuts"
  >
    <button
      v-for="key in tabs"
      :key="key"
      type="button"
      class="relative flex flex-col items-center gap-2.5 flex-1 min-w-0 text-[13px] text-white"
      :class="{ 'font-semibold': isOn(key) }"
      :aria-current="isOn(key) ? 'page' : undefined"
      :data-testid="`outsider-tech-tab-${key}`"
      @click="emit('open', key)"
    >
      <span
        class="relative grid rounded-full size-[3.25rem] place-content-center transition-colors"
        :class="
          isOn(key)
            ? 'bg-[#3EAC34] shadow-[0_0_0_6px_rgba(144,235,84,0.28)]'
            : 'bg-[rgba(144,235,84,0.2)] active:bg-[rgba(144,235,84,0.35)]'
        "
      >
        <span :class="ICONS[key]" class="size-[22px]" />
        <span
          v-if="key === 'recentes' && missed"
          class="absolute -top-1 -end-1 min-w-5 px-1 rounded-full bg-[#e53935] text-white text-[11px] font-bold leading-5 text-center"
        >
          {{ missed }}
        </span>
      </span>
      <span class="whitespace-nowrap">
        {{ t(`OUTSIDER_VOICE.TECH.TABS.${key.toUpperCase()}`) }}
      </span>
    </button>
  </nav>
</template>
