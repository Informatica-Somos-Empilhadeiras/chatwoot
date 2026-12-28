<script setup>
// OUTSIDER (técnicos): Meu telefone, no jeito de um app de telefone de celular. É a tela do botão do telefone da barra de
// baixo para todos (e a tela inicial de quem tem o perfil Técnico).
// OUTSIDER (app Somos Chat): o topo verde é um só para todas as abas: título, situação e os atalhos redondos sempre no
// mesmo lugar (TechShortcuts); só o conteúdo de baixo muda. Perfil (situação, linha, aviso de ligação) pela situação do
// topo. Ligação chegando ou em andamento ocupa a tela toda (TechCallScreen).
// Técnico só liga para ramais: abre em Ramais, sem Teclado e sem Contatos, e o Perfil fica na barra de baixo.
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
import { isTechnician } from '../../access/accessStore';
import { loadRecent, loadTeam, techState, markRecentSeen } from './techStore';
import { loadFavorites } from './favorites';
import { useLineStatus } from './useLineStatus';

const AGENT_TABS = ['favoritos', 'recentes', 'teclado', 'contatos', 'ramais'];
const TECHNICIAN_TABS = ['ramais', 'recentes', 'favoritos'];
const PROFILE = 'perfil';

const STATUS_DOT = {
  online: 'bg-[#90eb54]',
  busy: 'bg-[#f59e0b]',
  offline: 'bg-white/50',
  connecting: 'bg-white/50 animate-pulse',
  disconnected: 'bg-[#ef4444]',
  other_tab: 'bg-white/50',
};

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const { width } = useWindowSize();

const technician = computed(() => isTechnician());
const tabs = computed(() => (technician.value ? TECHNICIAN_TABS : AGENT_TABS));
const home = computed(() => (technician.value ? 'ramais' : 'teclado'));
const tab = computed(() =>
  [...tabs.value, PROFILE].includes(route.params.tab)
    ? route.params.tab
    : home.value
);
const status = useLineStatus();
const title = computed(() =>
  tab.value === PROFILE
    ? t('OUTSIDER_VOICE.TECH.TABS.PERFIL')
    : t('OUTSIDER_VOICE.TECH.PHONE')
);
// o técnico chega ao Perfil pela barra de baixo: ali os atalhos do telefone não fazem falta
const withShortcuts = computed(
  () => !(technician.value && tab.value === PROFILE)
);
const showCall = computed(() => !!phone.call && !phone.call.monitor);
// no celular a barra de baixo do Chatwoot fica embaixo do telefone
const withTabbar = computed(() => width.value < SMALL_SCREEN);

const open = key =>
  router.replace({
    name: 'outsider_my_phone',
    params: { ...route.params, tab: key === home.value ? undefined : key },
  });

const refresh = (force = false) => {
  loadTeam({ force });
  loadRecent({ force });
};

onMounted(() => {
  refresh(true);
  loadFavorites({ force: true });
});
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
      <div
        v-else
        class="flex flex-col flex-1 min-h-0 outsider-dial-bg"
        data-testid="outsider-tech-body"
      >
        <header class="text-white shrink-0 outsider-dial-header">
          <div class="flex items-center gap-3 px-5 pt-3 pb-1">
            <h1 class="flex-1 mb-0 text-xl font-bold !text-white">
              {{ title }}
            </h1>
            <button
              v-if="tab !== PROFILE"
              type="button"
              class="flex items-center gap-2 px-3 text-[13px] rounded-full h-8 bg-white/15 active:bg-white/25"
              :aria-label="t('OUTSIDER_VOICE.TECH.TABS.PERFIL')"
              data-testid="outsider-tech-tab-perfil"
              @click="open(PROFILE)"
            >
              <span
                class="rounded-full size-2.5"
                :class="STATUS_DOT[status]"
                data-testid="outsider-tech-status"
              />
              {{ t(`OUTSIDER_VOICE.TECH.STATUS.${status.toUpperCase()}`) }}
            </button>
          </div>
          <TechShortcuts
            v-if="withShortcuts"
            :tab="tab"
            :tabs="tabs"
            @open="open"
          />
          <div v-else class="h-3" />
        </header>
        <TechKeypad v-if="tab === 'teclado'" class="flex-1 min-h-0" />
        <div
          v-else
          class="flex-1 min-h-0 overflow-y-auto rounded-t-3xl bg-n-solid-1"
        >
          <TechFavorites
            v-if="tab === 'favoritos'"
            :from="technician ? 'ramais' : 'recentes'"
            @open="open"
          />
          <TechRecent v-else-if="tab === 'recentes'" />
          <TechContacts v-else-if="tab === 'contatos'" />
          <TechTeam v-else-if="tab === 'ramais'" />
          <TechProfile v-else />
        </div>
      </div>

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
   no canto de baixo. Um degradê só para o topo e o Teclado; na tela da ligação também. */
.outsider-dial-bg {
  background: linear-gradient(180deg, #03231a 0%, #074a30 100%);
}

.outsider-tech[data-outsider-tech-tab='teclado'] .outsider-dial-bg {
  background: radial-gradient(
      120% 60% at 0% 100%,
      #6fd23f 0%,
      rgba(95, 200, 60, 0.55) 40%,
      rgba(95, 200, 60, 0) 78%
    ),
    linear-gradient(
      175deg,
      #03231a 0%,
      #04301f 26%,
      #07502f 48%,
      #17803a 76%,
      #2fa83c 100%
    );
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

/* a barra de baixo do Chatwoot (MobileTabbar): no Teclado o degradê passa por baixo dela */
:root {
  --outsider-tech-bar: var(--outsider-tabbar-height);
}

body:has([data-outsider-tech-tab='teclado']) [data-outsider-tabbar] {
  background: rgba(3, 35, 26, 0.3);
  border-color: rgba(255, 255, 255, 0.14);
  --outsider-tab-color: rgba(255, 255, 255, 0.85);
  --outsider-tab-on: #fff;
  --outsider-tab-pill: rgba(255, 255, 255, 0.24);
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
