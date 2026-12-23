<script setup>
// OUTSIDER (app Somos Chat): os atalhos do telefone (Favoritos, Recentes, Teclado, Contatos, Ramais). No Teclado são
// botões redondos logo abaixo do número (o do meio aceso, com anéis); nas outras abas, uma fileira menor no topo verde.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { unseenMissed } from './techStore';

const props = defineProps({
  tab: { type: String, required: true },
  compact: { type: Boolean, default: false },
});
const emit = defineEmits(['open']);

const ITEMS = [
  { key: 'favoritos', icon: 'i-lucide-star', label: 'FAVORITOS' },
  { key: 'recentes', icon: 'i-lucide-history', label: 'RECENTES' },
  { key: 'teclado', icon: 'i-lucide-grip', label: 'TECLADO' },
  { key: 'contatos', icon: 'i-lucide-circle-user-round', label: 'CONTATOS' },
  { key: 'ramais', icon: 'i-lucide-users', label: 'RAMAIS' },
];

const { t } = useI18n();
const missed = computed(() => unseenMissed());
const isOn = key => props.tab === key;
</script>

<template>
  <nav
    class="flex justify-center"
    :class="compact ? 'gap-1 px-2 pt-1 pb-2' : 'items-start gap-3.5'"
    :aria-label="t('OUTSIDER_VOICE.TECH.TITLE')"
  >
    <button
      v-for="item in ITEMS"
      :key="item.key"
      type="button"
      class="relative flex flex-col items-center"
      :class="
        compact
          ? [
              'flex-1 gap-1 py-1 text-[11px] rounded-xl',
              isOn(item.key) ? 'text-[#a8ee6e] font-semibold' : 'text-white/75',
            ]
          : ['gap-2 w-[3.9rem] text-[11.5px] text-white', { 'font-semibold': isOn(item.key) }]
      "
      :data-testid="`outsider-tech-tab-${item.key}`"
      @click="emit('open', item.key)"
    >
      <span
        v-if="!compact"
        class="grid rounded-full place-content-center transition-all"
        :class="
          isOn(item.key)
            ? 'size-[3.9rem] -mt-1.5 bg-[#3EAC34] shadow-[0_0_0_9px_rgba(144,235,84,0.22),0_0_0_18px_rgba(255,255,255,0.04)]'
            : 'size-[3.25rem] bg-[rgba(144,235,84,0.2)] active:bg-[rgba(144,235,84,0.35)]'
        "
      >
        <span :class="item.icon" class="size-[22px]" />
      </span>
      <span v-else :class="item.icon" class="size-[22px]" />
      <span class="whitespace-nowrap">
        {{ t(`OUTSIDER_VOICE.TECH.TABS.${item.label}`) }}
      </span>
      <span
        v-if="item.key === 'recentes' && missed"
        class="absolute -top-1 end-1 min-w-[1.1rem] px-1 rounded-full bg-[#e53935] text-white text-[10px] font-bold leading-[1.1rem] text-center"
      >
        {{ missed }}
      </span>
    </button>
  </nav>
</template>
