<script setup>
// OUTSIDER: o quadro ao lado do trilho com o painel recolhido (ver useFlyout.js). Vai para o <body> para não ser cortado
// pelo menu e leva o tema dele.
import { inject, ref } from 'vue';
import { closeFlyout, keepFlyout } from './navState';

defineProps({
  name: { type: String, required: true },
  title: { type: String, default: '' },
  flyStyle: { type: Object, default: () => ({}) },
});

const themeClass = inject('outsiderNavThemeClass', ref(''));
</script>

<template>
  <Teleport to="body">
    <div
      class="onav-fly"
      :class="themeClass"
      :style="flyStyle"
      :data-nav-flyout="name"
      @mouseenter="keepFlyout"
      @mouseleave="closeFlyout(120)"
    >
      <h2 v-if="title" class="onav-fly-t">{{ title }}</h2>
      <div class="onav-fly-scroll">
        <slot />
      </div>
    </div>
  </Teleport>
</template>
