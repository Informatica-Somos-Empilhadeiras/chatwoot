<script setup>
// OUTSIDER: o que as Novidades põem em todas as telas (OutsiderGlobal.vue): a janela ao entrar, o passo a passo com
// foco e a barra do "Escolher na tela". Busca as novidades quando a conta e o perfil de acesso chegam, e de novo ao
// voltar para a aba (no máximo a cada 5 minutos).
import { watch } from 'vue';
import { useEventListener } from '@vueuse/core';
import { useMapGetter } from 'dashboard/composables/store';
import NovidadesPopup from './NovidadesPopup.vue';
import TourOverlay from './TourOverlay.vue';
import PickBar from './PickBar.vue';
import { loadNovidades, refreshNovidades } from './novidadesStore';
import { accessState } from '../access/accessStore';
import './novidades.css';

const accountId = useMapGetter('getCurrentAccountId');

watch(
  () => accessState.loaded && accountId.value,
  id => {
    if (id) loadNovidades(id, { force: true });
  },
  { immediate: true }
);

useEventListener(document, 'visibilitychange', () => {
  if (document.visibilityState === 'visible' && accountId.value)
    refreshNovidades(accountId.value);
});
</script>

<template>
  <NovidadesPopup />
  <TourOverlay />
  <PickBar />
</template>
