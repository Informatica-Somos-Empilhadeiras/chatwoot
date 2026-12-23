<script setup>
// OUTSIDER (técnicos): Meu telefone, no jeito de um app de telefone de celular. É a tela do botão do telefone da barra de
// baixo para todos (e a tela inicial de quem tem o perfil Técnico).
// OUTSIDER (app Somos Chat): Teclado em verde, com o número em cima e os atalhos redondos logo abaixo dele (Favoritos,
// Recentes, Teclado, Contatos, Ramais); as outras abas têm os mesmos atalhos no topo verde. Perfil (situação, linha,
// aviso de ligação) pela engrenagem. Ligação chegando ou em andamento ocupa a tela toda (TechCallScreen).
// No computador fica no meio da tela, com o menu lateral do lado.
import { computed, onMounted, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useEventListener, useIntervalFn, useWindowSize } from '@vueuse/core';
import { phone } from '../phone';
import TechKeypad from './TechKeypad.vue';
import TechTeam from './TechTeam.vue';
import TechRecent from './TechRecent.vue';
import TechProfile from './TechProfile.vue';
import TechFavorites from './TechFavorites.vue';
import TechContacts from './TechContacts.vue';
import TechCallScreen from './TechCallScreen.vue';
import TechShortcuts from './TechShortcuts.vue';
import { SMALL_SCREEN } from '../../responsive/screen';
import { loadRecent, loadTeam, techState, markRecentSeen } from './techStore';

const TABS = [
  'favoritos',
  'recentes',
  'teclado',
  'contatos',
  'ramais',
  'perfil',
];

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const { width } = useWindowSize();

const tab = computed(() =>
  TABS.includes(route.params.tab) ? route.params.tab : 'teclado'
);
const showCall = computed(() => !!phone.call && !phone.call.monitor);
// no celular a barra de baixo do Chatwoot fica embaixo do telefone
const withTabbar = computed(() => width.value < SMALL_SCREEN);

const open = key =>
  router.replace({
    name: 'outsider_my_phone',
    params: { ...route.params, tab: key === 'teclado' ? undefined : key },
  });

const refresh = (force = false) => {
  loadTeam({ force });
  loadRecent({ force });
};

onMounted(() => refresh(true));
useIntervalFn(() => {
  if (!document.hidden) refresh(true);
}, 60000);
useEventListener(document, 'visibilitychange', () => {
  if (!document.hidden) refresh(true);
});
// ligação acabou: Recentes e quem está em ligação mudam
watch(
  () => phone.call?.state,
  (state, before) => {
    if (state === 'ended' || (!state && before)) refresh(true);
  }
);
watch(
  [tab, () => techState.recent.length],
  () => {
    if (tab.value === 'recentes') markRecentSeen();
  },
  { immediate: true }
);
</script>

<template>
  <section
    class="outsider-tech flex justify-center w-full h-full overflow-hidden bg-n-background"
    :class="{ 'outsider-tech--tabbar': withTabbar }"
    :data-outsider-tech-tab="tab"
    data-outsider-tech-phone
    data-testid="outsider-tech-phone"
  >
    <div
      class="outsider-tech__app relative flex flex-col w-full h-full max-w-[28rem] bg-n-solid-1 md:my-4 md:h-[calc(100%-2rem)] md:rounded-3xl md:border md:border-n-weak md:shadow-lg overflow-hidden"
    >
      <div
        v-if="phone.status === 'off'"
        class="flex flex-col items-center justify-center flex-1 gap-3 px-8 text-center"
      >
        <span class="i-lucide-phone-off size-12 text-n-slate-9" />
        <p class="text-lg font-semibold text-n-slate-12">
          {{ t('OUTSIDER_VOICE.TECH.OFF_TITLE') }}
        </p>
        <p class="text-sm text-n-slate-11">
          {{ t('OUTSIDER_VOICE.TECH.OFF_TEXT') }}
        </p>
      </div>
      <TechKeypad
        v-else-if="tab === 'teclado'"
        class="flex-1 min-h-0"
        @open="open"
      />
      <template v-else>
        <header class="outsider-dial-bg shrink-0 text-white">
          <div class="flex items-center gap-2 px-3 pt-2">
            <h1 class="flex-1 px-1 mb-0 text-lg font-semibold !text-white">
              {{ t(`OUTSIDER_VOICE.TECH.TABS.${tab.toUpperCase()}`) }}
            </h1>
            <button
              type="button"
              class="grid rounded-full size-10 place-content-center active:bg-white/15"
              :class="{ 'bg-white/15': tab === 'perfil' }"
              :aria-label="t('OUTSIDER_VOICE.TECH.TABS.PERFIL')"
              data-testid="outsider-tech-tab-perfil"
              @click="open(tab === 'perfil' ? 'teclado' : 'perfil')"
            >
              <span class="i-lucide-settings size-5" />
            </button>
          </div>
          <TechShortcuts :tab="tab" compact @open="open" />
        </header>
        <div class="flex-1 min-h-0 overflow-y-auto">
          <TechFavorites v-if="tab === 'favoritos'" @open="open" />
          <TechRecent v-else-if="tab === 'recentes'" />
          <TechContacts v-else-if="tab === 'contatos'" />
          <TechTeam v-else-if="tab === 'ramais'" />
          <TechProfile v-else />
        </div>
      </template>

      <TechCallScreen v-if="showCall" />
    </div>
  </section>
</template>

<style scoped>
.outsider-tech {
  height: var(--outsider-app-height, 100%);
}

/* a barra de baixo do Chatwoot fica colada no fim da tela (sem a faixa branca). No Teclado o verde passa por baixo
   dela, como no protótipo; nas outras abas a lista termina em cima da barra. */
.outsider-tech--tabbar .outsider-tech__app {
  padding-bottom: var(--outsider-tech-bar);
}

.outsider-tech--tabbar[data-outsider-tech-tab='teclado'] .outsider-tech__app {
  padding-bottom: 0;
}
</style>

<style>
/* OUTSIDER (app Somos Chat): o verde do telefone, como a referência: escuro em cima, mais claro embaixo, com brilho
   no canto de baixo. Usado no Teclado, no topo das outras abas e na tela da ligação. */
.outsider-dial-bg {
  background: linear-gradient(180deg, #03231a 0%, #074a30 100%);
}

.outsider-dial-low {
  background: radial-gradient(
      120% 70% at 0% 100%,
      #8fe356 0%,
      rgba(143, 227, 86, 0.55) 35%,
      rgba(143, 227, 86, 0) 75%
    ),
    linear-gradient(170deg, #075232 0%, #0f7a3d 45%, #2fa83c 100%);
}

/* a barra de baixo do Chatwoot fica colada embaixo, de ponta a ponta, no verde do telefone */
:root {
  --outsider-tech-bar: calc(4.5rem + env(safe-area-inset-bottom, 0px));
}

body:has([data-outsider-tech-phone]) [data-outsider-tabbar] {
  padding: 0;
}

body:has([data-outsider-tech-phone]) [data-outsider-tabbar] > div {
  max-width: none;
  height: var(--outsider-tech-bar);
  padding-bottom: env(safe-area-inset-bottom, 0px);
  border-width: 1px 0 0;
  border-radius: 0;
  box-shadow: none;
  backdrop-filter: none;
  background: #03231a;
  border-color: rgba(144, 235, 84, 0.16);
}

/* no Teclado a barra é transparente e o degradê aparece por baixo */
body:has([data-outsider-tech-tab='teclado']) [data-outsider-tabbar] > div {
  background: rgba(3, 35, 26, 0.22);
  border-color: rgba(255, 255, 255, 0.12);
}

body:has([data-outsider-tech-phone]) [data-outsider-tabbar] > div > button {
  height: 3.25rem;
}

body:has([data-outsider-tech-phone]) [data-outsider-tabbar] > div > button {
  color: rgba(255, 255, 255, 0.78);
}

body:has([data-outsider-tech-phone])
  [data-outsider-tabbar]
  [data-testid='outsider-phone-tab'] {
  background: #3eac34;
  --tw-ring-color: rgba(3, 35, 26, 0.92);
}

body:has([data-outsider-tech-tab='teclado'])
  [data-outsider-tabbar]
  [data-testid='outsider-phone-tab'] {
  --tw-ring-color: rgba(255, 255, 255, 0.16);
}

/* ligação em tela cheia: sem a barra de baixo */
body:has([data-testid='outsider-tech-call-screen']) [data-outsider-tabbar] {
  display: none;
}

/* o botão redondo do menu do Chatwoot não fica por cima do Meu telefone */
body:has([data-outsider-tech-phone]) #mobile-sidebar-launcher {
  display: none !important;
}
</style>
