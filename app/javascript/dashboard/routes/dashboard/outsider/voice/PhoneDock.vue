<script setup>
// OUTSIDER: o telefone na tela, em qualquer página (Entrega 23): aberto e solto na tela (PhonePanel) ou,
// minimizado, só o cartão da ligação (CallMini). O ciclo de vida do telefone fica em usePhoneLifecycle.
// Entrega 24: com o telefone na janela própria, os atalhos de lá (negócio, conversa) abrem aqui.
// Entrega 25: ligação chegando abre a janela grande de atender (IncomingCall).
// Entrega 26: convite de colega para sussurrar na ligação dele (WhisperInvite).
// OUTSIDER (técnicos): no Meu telefone a ligação aparece em tela cheia lá (TechCallScreen); aqui fica só o ciclo de vida.
import { computed } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useEventListener } from '@vueuse/core';
import { lazyPart } from 'dashboard/helper/outsider/parts';
import { usePhoneLifecycle } from './usePhoneLifecycle';
import { panel, phone } from './phone';

// as janelas da ligação vêm num arquivo à parte assim que o telefone liga, antes de tocar; o painel, quando a tela descansa
const IncomingCall = lazyPart(() => import('./IncomingCall.vue'));
const WhisperInvite = lazyPart(() => import('./WhisperInvite.vue'));
const CallMini = lazyPart(() => import('./CallMini.vue'), { when: 'quiet' });
const PhonePanel = lazyPart(() => import('./PhonePanel.vue'), {
  when: 'quiet',
});

const router = useRouter();
const route = useRoute();
const onMyPhone = computed(() => route.name === 'outsider_my_phone');

usePhoneLifecycle();

useEventListener(window, 'message', ({ origin, data }) => {
  if (origin !== window.location.origin) return;
  if (data?.type === 'outsider-phone-navigate' && data.href) {
    router.push(data.href);
  }
});
</script>

<template>
  <template v-if="!onMyPhone">
    <PhonePanel v-if="panel.open && phone.status !== 'off'" />
    <CallMini v-else-if="phone.call" />
    <IncomingCall v-if="phone.status !== 'off'" />
  </template>
  <WhisperInvite v-if="phone.status !== 'off'" />
</template>
