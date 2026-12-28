<script setup>
// OUTSIDER: barra de navegação de baixo no celular (abaixo de 768 px), no lugar do menu lateral.
// Usa os mesmos itens do menu lateral do Chatwoot (Sidebar.vue passa o menuItems), com as mesmas
// permissões, então tudo que aparece no menu aparece aqui, e o que some lá some aqui.
//
// Hierarquia pensada para chegar em qualquer tela com no máximo 3 toques:
// - até 4 botões fixos (Conversas, Telefone, Teams e CRM; os que a pessoa não tem dão a vez aos próximos) e "Mais" com o
//   resto (Contatos, Status, Relatórios, Configurações...).
// - Telefone (com ramal ligado) abre o telefone; os painéis da Telefonia do administrador ficam em "Mais".
// - Conversas abre a lista direto (1 toque). Já na lista, tocar de novo em Conversas abre os filtros e os canais.
// - Módulo com várias seções (CRM, Contatos) abre as seções em outra tela.
// - Em "Mais", um módulo com seções abre as seções na tela seguinte (Mais > Relatórios > Visão geral).
// A barra some com uma conversa aberta (a conversa usa a tela toda, como no WhatsApp) e com o teclado aberto.
// OUTSIDER (app Somos Chat): barra lisa de ponta a ponta, com o nome embaixo de cada ícone, como no WhatsApp. As opções
// abrem em tela cheia (MobileScreenMenu): "Mais" em cartões, subopções numa tela seguinte.
// OUTSIDER (conta Técnico): o técnico tem só Telefone, Teams e Perfil; o que mais ele puder abrir fica no Perfil.
import { computed, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useEventListener, useWindowSize } from '@vueuse/core';
import { useStore } from 'vuex';
import { useSidebarContext } from 'dashboard/components-next/sidebar/provider';
import { phone } from '../voice/phone';
import { PHONE_DOT, phoneState, revealPhone } from '../voice/phoneMenu';
import { keepSame } from 'dashboard/helper/outsider/keepSame';
import { allows, isTechnician } from '../access/accessStore';
import { TEAMS_ROUTE, teamsState, teamsVisible } from '../teams/teamsStore';
import {
  OPEN_MORE,
  SMALL_SCREEN,
  phoneBarState,
  viewportState,
} from './screen';
import {
  renderIcon,
  makeAllowed,
  toModules,
  itemsOf,
  paramsMatch,
  countOf as countOfItem,
  moduleCount as moduleCountOf,
} from '../navigation/navModel';
import MobileScreenMenu from './MobileScreenMenu.vue';
import { isNativeApp, openAppPermissions } from '../app/nativeApp';

const props = defineProps({
  menuItems: { type: Array, default: () => [] },
});

const SLOTS = 4;
const VOICE = 'OutsiderVoice';
const MY_PHONE = 'OutsiderMyPhone';
const PHONE = 'phone';
const TEAMS = 'teams';
const PROFILE = 'profile';
const CONVERSATION = 'Conversation';
const INBOX = 'Inbox';
const PHONE_ROUTE = 'outsider_my_phone';
const PROFILE_TAB = 'perfil';
// a ordem dos botões fixos (o que não estiver aqui completa a barra na ordem do menu)
const ORDER = [CONVERSATION, PHONE, TEAMS, 'OutsiderCrm', 'Contacts'];
// telas que são a conversa aberta ou janelas próprias: sem barra
const HIDDEN_ROUTES = ['outsider_phone_window', 'inbox_view_conversation'];
const SETTINGS = 'Settings';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const { isAllowed, resolvePath } = useSidebarContext();
const { width } = useWindowSize();

const allowed = makeAllowed(isAllowed, resolvePath);

const phoneOn = computed(() => phone.status !== 'off');

const modules = computed(before =>
  keepSame(before, toModules(props.menuItems, allowed))
);

const technician = computed(() => isTechnician());

const phoneTab = computed(() => ({
  key: PHONE,
  label: t('OUTSIDER_NAV.PHONE.TITLE'),
  icon: 'i-lucide-phone',
}));
const teamsTab = computed(() => ({
  key: TEAMS,
  label: t('OUTSIDER_APPS.TEAMS'),
  icon: 'i-ph-microsoft-teams-logo',
}));
const profileTab = computed(() => ({
  key: PROFILE,
  label: t('OUTSIDER_VOICE.TECH.TABS.PERFIL'),
  icon: 'i-lucide-user-round',
}));
// "Caixa de Entrada" não cabe embaixo do ícone
const shortLabel = module =>
  module.name === INBOX ? t('OUTSIDER_RESPONSIVE.INBOX_SHORT') : module.label;
const moduleTab = module => ({
  key: module.name,
  label: shortLabel(module),
  icon: module.icon,
  module,
});

const tabs = computed(() => {
  if (technician.value)
    return [phoneTab.value, teamsTab.value, profileTab.value];
  const byKey = {
    [PHONE]: phoneOn.value ? phoneTab.value : null,
    [TEAMS]: teamsVisible() && allows('teams', 'use') ? teamsTab.value : null,
  };
  modules.value.forEach(module => {
    // o telefone já tem o botão dele; os painéis da Telefonia ficam em Mais
    if (phoneOn.value && [VOICE, MY_PHONE].includes(module.name)) return;
    byKey[module.name] = moduleTab(module);
  });
  const rest = Object.keys(byKey).filter(key => !ORDER.includes(key));
  return [...ORDER, ...rest]
    .map(key => byKey[key])
    .filter(Boolean)
    .slice(0, SLOTS);
});

const moreModules = computed(() =>
  modules.value.filter(
    module =>
      !tabs.value.some(tab => tab.key === module.name) &&
      !(module.name === MY_PHONE && (phoneOn.value || technician.value))
  )
);
watch(
  () => moreModules.value.length,
  count => {
    phoneBarState.more = count;
  },
  { immediate: true }
);

const isItemActive = item => {
  if (!item.to) return false;
  const path = resolvePath(item.to);
  if (route.path === path || route.path.startsWith(`${path}/`)) return true;
  // a mesma tela pode servir a mais de um menu (Outlook e Gmail): só vale se os parâmetros baterem
  return !!item.activeOn?.includes(route.name) && paramsMatch(item, route);
};
const isModuleActive = module => itemsOf(module).some(isItemActive);
const isTabActive = tab => {
  const onProfile =
    technician.value &&
    route.name === PHONE_ROUTE &&
    route.params.tab === PROFILE_TAB;
  if (tab.key === PROFILE) return onProfile;
  if (tab.key === PHONE) return route.name === PHONE_ROUTE && !onProfile;
  if (tab.key === TEAMS) return route.name === TEAMS_ROUTE;
  return isModuleActive(tab.module);
};
const activeTab = computed(
  () =>
    tabs.value.find(isTabActive)?.key ||
    (moreModules.value.some(isModuleActive) ? 'more' : null)
);

const countOf = item => countOfItem(item, store.getters);
const moduleCount = module => moduleCountOf(module, store.getters);
const tabCount = tab => {
  if (tab.key === TEAMS)
    return teamsState.unreadChats + teamsState.unreadChannels;
  return tab.module ? moduleCount(tab.module) : 0;
};
const shortCount = count => (count > 99 ? '99+' : count);

// ---------- tela de opções ----------
const sheet = ref(null); // { anchor, title, groups, back, actions }

const closeSheet = () => {
  sheet.value = null;
};

const openSheet = value => {
  sheet.value = value;
};

const phoneAction = () =>
  phoneOn.value
    ? [
        {
          key: PHONE,
          label: t('OUTSIDER_RESPONSIVE.OPEN_PHONE'),
          icon: 'i-lucide-phone-call',
          run: () => revealPhone(true),
        },
      ]
    : [];

// ---------- o botão do telefone ----------
const phoneStatus = computed(() => phoneState());
const phoneInCall = computed(() => phoneStatus.value === 'in_call');
const phoneDot = computed(
  () => PHONE_DOT[phoneStatus.value] || PHONE_DOT.offline
);
const phoneTitle = computed(() =>
  phoneOn.value
    ? `${t('OUTSIDER_NAV.PHONE.TITLE')} · ${t(`OUTSIDER_NAV.PHONE.STATUS.${phoneStatus.value}`)}`
    : t('OUTSIDER_NAV.PHONE.TITLE')
);

const goTo = (name, params = {}) => {
  closeSheet();
  router
    .push({ name, params: { accountId: route.params.accountId, ...params } })
    .catch(() => {});
};

const moduleSheet = (module, anchor, back = null) => ({
  anchor,
  title: module.label,
  icon: module.icon,
  groups: module.groups,
  back,
  actions: module.name === VOICE ? phoneAction() : [],
});

const go = to => {
  closeSheet();
  if (to) router.push(to).catch(() => {});
};

const conversationHome = module => module.groups[0]?.items[0]?.to;

const openModule = module => {
  if (sheet.value?.anchor === module.name) {
    closeSheet();
    return;
  }
  if (module.to) {
    go(module.to);
    return;
  }
  // Conversas: primeiro toque abre a lista; com a lista já aberta, abre canais e filtros
  if (module.name === CONVERSATION && activeTab.value !== module.name) {
    go(conversationHome(module));
    return;
  }
  const items = itemsOf(module);
  if (items.length === 1 && !(module.name === VOICE && phoneAction().length)) {
    go(items[0].to);
    return;
  }
  openSheet(moduleSheet(module, module.name));
};

const onTab = tab => {
  if (tab.key === PHONE) goTo(PHONE_ROUTE);
  else if (tab.key === PROFILE) goTo(PHONE_ROUTE, { tab: PROFILE_TAB });
  else if (tab.key === TEAMS) goTo(TEAMS_ROUTE);
  else openModule(tab.module);
};

// o menu lateral inteiro (troca de conta, perfil, sair) continua a um toque, pelo botão do Chatwoot
const openFullMenu = () => {
  document.querySelector('#mobile-sidebar-launcher button')?.click();
};

const moreSheet = () => ({
  anchor: 'more',
  title: t('OUTSIDER_RESPONSIVE.MORE'),
  groups: [
    {
      name: 'more',
      label: '',
      items: moreModules.value
        .filter(m => m.name !== SETTINGS)
        .map(m => ({ ...m, module: m })),
    },
  ],
  back: null,
  actions: [],
});

const onMore = () => {
  if (sheet.value?.anchor === 'more') {
    closeSheet();
    return;
  }
  openSheet(moreSheet());
};
// Perfil do técnico > Outras telas
useEventListener(window, OPEN_MORE, () => openSheet(moreSheet()));

const onSheetItem = item => {
  const module = item.module;
  if (!module) {
    go(item.to);
    return;
  }
  if (module.to) {
    go(module.to);
    return;
  }
  const items = itemsOf(module);
  if (items.length === 1) {
    go(items[0].to);
    return;
  }
  openSheet(moduleSheet(module, 'more', moreSheet()));
};

const onBack = () => openSheet(sheet.value.back);

const onAction = action => {
  closeSheet();
  action.run();
};

// a parte "Conta" embaixo dos cartões do Mais
const settingsModule = computed(() =>
  modules.value.find(m => m.name === SETTINGS)
);
const accountRows = computed(() => [
  ...(settingsModule.value
    ? [
        {
          key: 'settings',
          label: settingsModule.value.label,
          hint: t('OUTSIDER_RESPONSIVE.SETTINGS_HINT'),
          icon: 'i-lucide-settings',
          run: () =>
            onSheetItem({
              ...settingsModule.value,
              module: settingsModule.value,
            }),
        },
      ]
    : []),
  ...(isNativeApp()
    ? [
        {
          key: 'permissions',
          label: t('OUTSIDER_RESPONSIVE.APP_PERMISSIONS'),
          hint: t('OUTSIDER_RESPONSIVE.APP_PERMISSIONS_HINT'),
          icon: 'i-lucide-shield-check',
          run: () => {
            closeSheet();
            openAppPermissions();
          },
        },
      ]
    : []),
  {
    key: 'menu',
    label: t('OUTSIDER_RESPONSIVE.FULL_MENU'),
    hint: t('OUTSIDER_RESPONSIVE.FULL_MENU_HINT'),
    icon: 'i-lucide-user-cog',
    run: () => {
      closeSheet();
      openFullMenu();
    },
  },
]);

// ---------- quando a barra aparece ----------

const visible = computed(
  () =>
    width.value < SMALL_SCREEN &&
    !route.params.conversation_id &&
    !HIDDEN_ROUTES.includes(route.name) &&
    // chat/canal do Teams aberto: a barra cobria a caixa de escrever
    !(route.name === 'outsider_teams' && route.params.threadId) &&
    !viewportState.keyboardOpen &&
    tabs.value.length > 0
);

watch(() => route.fullPath, closeSheet);
watch(visible, value => {
  if (!value) closeSheet();
});
useEventListener(window, 'keydown', event => {
  if (event.key === 'Escape') closeSheet();
});
// só um botão fica aceso: o da tela de opções aberta ou, sem ela, o da tela atual
const highlighted = computed(() => {
  if (!sheet.value) return activeTab.value;
  return technician.value ? PROFILE : sheet.value.anchor;
});
</script>

<template>
  <Teleport to="body">
    <template v-if="visible">
      <MobileScreenMenu
        v-if="sheet"
        :key="`${sheet.anchor}-${sheet.title}`"
        :sheet="sheet"
        :tiles="sheet.anchor === 'more' && !sheet.back"
        :account-rows="accountRows"
        :is-active="
          item =>
            isItemActive(item) || (item.module && isModuleActive(item.module))
        "
        :count-of="
          item => (item.module ? moduleCount(item.module) : countOf(item))
        "
        @item="onSheetItem"
        @action="onAction"
        @back="onBack"
        @close="closeSheet"
      />
      <nav
        class="fixed inset-x-0 bottom-0 z-[46] flex border-t outsider-tabbar border-n-weak bg-n-solid-1"
        :aria-label="t('OUTSIDER_RESPONSIVE.NAVIGATION')"
        data-outsider-tabbar
      >
        <button
          v-for="tab in tabs"
          :key="tab.key"
          type="button"
          class="outsider-tabbar__item"
          :class="{ 'is-on': highlighted === tab.key }"
          :aria-label="tab.key === PHONE ? phoneTitle : tab.label"
          :aria-current="activeTab === tab.key ? 'page' : undefined"
          :aria-expanded="sheet ? sheet.anchor === tab.key : undefined"
          :data-testid="
            tab.key === PHONE
              ? 'outsider-phone-tab'
              : `outsider-tabbar-${tab.key}`
          "
          @click="onTab(tab)"
        >
          <span class="outsider-tabbar__pill">
            <component :is="renderIcon(tab.icon)" />
            <template v-if="tab.key === PHONE && phoneOn">
              <span
                v-if="phoneInCall"
                class="absolute inset-0 rounded-full ring-2 ring-n-teal-9/60 animate-ping"
              />
              <span
                class="absolute rounded-full bottom-0.5 end-3.5 size-2.5 ring-2 ring-n-solid-1"
                :class="phoneDot"
              />
            </template>
            <!-- na lista, tocar de novo abre os canais e filtros -->
            <span
              v-if="tab.key === CONVERSATION && activeTab === tab.key && !sheet"
              class="absolute -translate-y-1/2 i-lucide-chevron-up size-3 top-1/2 end-1.5 opacity-70"
            />
            <span v-if="tabCount(tab) > 0" class="outsider-tabbar__count">
              {{ shortCount(tabCount(tab)) }}
            </span>
          </span>
          <span class="outsider-tabbar__label">
            <span>{{ tab.label }}</span>
          </span>
        </button>
        <button
          v-if="moreModules.length && !technician"
          type="button"
          class="outsider-tabbar__item"
          :class="{ 'is-on': highlighted === 'more' }"
          :aria-label="t('OUTSIDER_RESPONSIVE.MORE')"
          :aria-expanded="sheet?.anchor === 'more'"
          data-testid="outsider-tabbar-more"
          @click="onMore"
        >
          <span class="outsider-tabbar__pill">
            <span class="i-lucide-menu" />
            <span
              v-if="moreModules.some(m => moduleCount(m) > 0)"
              class="absolute rounded-full top-0.5 end-3 size-2.5 ring-2 ring-n-solid-1 outsider-brand-dot"
            />
          </span>
          <span class="outsider-tabbar__label">
            <span>{{ t('OUTSIDER_RESPONSIVE.MORE') }}</span>
          </span>
        </button>
      </nav>
    </template>
  </Teleport>
</template>
