<script setup>
// OUTSIDER (app Somos Chat): a estrela dos favoritos do telefone (Ramais, Recentes, Contatos, Teclado e Favoritos).
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { isFavorite, toggleFavorite } from './favorites';

const props = defineProps({
  number: { type: String, default: '' },
  name: { type: String, default: '' },
  thumbnail: { type: String, default: '' },
  size: { type: String, default: 'size-5' },
  // sobre o verde do teclado
  light: { type: Boolean, default: false },
});

const { t } = useI18n();
const on = computed(() => isFavorite(props.number));

const toggle = async () => {
  const saved = await toggleFavorite({
    number: props.number,
    name: props.name,
    thumbnail: props.thumbnail,
  });
  if (!saved) useAlert(t('OUTSIDER_VOICE.TECH.FAVORITE_ERROR'));
};
</script>

<template>
  <button
    type="button"
    class="grid rounded-full size-10 place-content-center shrink-0"
    :aria-label="t('OUTSIDER_VOICE.TECH.FAVORITE')"
    :aria-pressed="on"
    :data-testid="`outsider-tech-star-${number}`"
    @click.stop="toggle"
  >
    <span
      :class="[
        size,
        on ? 'i-ph-star-fill' : 'i-lucide-star',
        on && !light ? 'text-[#f5b301]' : '',
        on && light ? 'text-[#d9f99d]' : '',
        !on && !light ? 'text-n-slate-9' : '',
      ]"
    />
  </button>
</template>
