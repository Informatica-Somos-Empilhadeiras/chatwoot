<script setup>
// OUTSIDER: o texto de uma mensagem do Teams com os endereços (https://...) clicáveis.
import { computed } from 'vue';

const props = defineProps({ text: { type: String, default: '' } });

// ponto, vírgula ou parêntese no fim da frase não faz parte do endereço
const ADDRESS = /(https?:\/\/[^\s<>"]*[^\s<>"'.,;:!?)\]])/g;
const pieces = computed(() =>
  props.text
    .split(ADDRESS)
    .map((text, index) => ({ text, link: index % 2 === 1 }))
);
</script>

<template>
  <span>
    <template v-for="(piece, index) in pieces" :key="index">
      <a
        v-if="piece.link"
        :href="piece.text"
        target="_blank"
        rel="noopener noreferrer"
        class="underline break-all tms-text"
        >{{ piece.text }}</a
      >
      <template v-else>{{ piece.text }}</template>
    </template>
  </span>
</template>
