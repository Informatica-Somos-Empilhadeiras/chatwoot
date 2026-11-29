<script setup>
// OUTSIDER: a imagem, o GIF ou o vídeo curto de uma novidade; sem arquivo, um fundo na cor do tipo com o ícone dele
import { computed } from 'vue';
import Icon from 'next/icon/Icon.vue';
import { kindStyle } from './format';

const props = defineProps({
  url: { type: String, default: '' },
  mediaKind: { type: String, default: '' },
  kind: { type: String, default: 'novidade' },
  // contain: mostra o print inteiro (janela); cover: preenche a miniatura (lista)
  fit: { type: String, default: 'contain' },
});

const style = computed(() => kindStyle(props.kind));
</script>

<template>
  <div
    class="relative flex items-center justify-center w-full h-full overflow-hidden bg-gradient-to-br"
    :class="style.hero"
  >
    <video
      v-if="url && mediaKind === 'video'"
      :src="url"
      class="w-full h-full"
      :class="fit === 'cover' ? 'object-cover' : 'object-contain'"
      autoplay
      muted
      loop
      playsinline
    />
    <img
      v-else-if="url"
      :src="url"
      alt=""
      class="w-full h-full"
      :class="fit === 'cover' ? 'object-cover' : 'object-contain'"
    />
    <Icon v-else :icon="style.icon" class="text-[rgba(255,255,255,0.9)] size-12" />
  </div>
</template>
