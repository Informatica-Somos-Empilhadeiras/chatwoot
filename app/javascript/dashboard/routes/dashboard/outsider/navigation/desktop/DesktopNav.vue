<script setup>
// OUTSIDER: menu lateral do computador e do tablet (768 px ou mais). Entra no lugar do menu do Chatwoot pelo
// Sidebar.vue, que continua dono dos itens (menuItems), das permissões e dos atalhos de teclado; no celular o
// Sidebar.vue segue com o menu dele e a barra de baixo (MobileTabbar.vue).
//
// Duas colunas:
//  - o trilho, só com ícones: o logo, as áreas (Conversas, Contatos, CRM, ERP, Telefonia, Aplicativos, Gestão, ver
//    ../areas.js) e, no pé, Novidades, Configurações e o perfil;
//  - o painel, com o nome da área, a busca e só as opções dela (NavPanel.vue).
//
// O botão ao lado do nome recolhe o painel: fica só o trilho e as opções aparecem num quadro ao passar o mouse. A
// escolha fica salva nas preferências da pessoa (a mesma do Chatwoot, sidebar_width). No tablet em pé o painel fica
// recolhido e abre por cima da tela, sem empurrar a conversa.
//
// O menu acompanha o tema do Chatwoot (claro ou escuro), que o menu do perfil troca para a tela inteira.
import { computed, nextTick, onBeforeUnmount, provide, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useMutationObserver, useWindowSize } from '@vueuse/core';
import { vOnClickOutside } from '@vueuse/components';
import { useKbd } from 'dashboard/composables/utils/useKbd';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useMapGetter } from 'dashboard/composables/store';
import { LocalStorage } from 'shared/helpers/localStorage';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { setColorTheme } from 'dashboard/helper/themeHelper';
import { brandingState } from 'dashboard/routes/dashboard/outsider/branding/useAccountBranding';
import { useSidebarContext } from 'dashboard/components-next/sidebar/provider';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';
import NavProfile from './NavProfile.vue';
import NavArea from './NavArea.vue';
import NavPanel from './NavPanel.vue';
import {
  makeAllowed,
  toModules,
  itemsOf,
  countOf as countOfItem,
  moduleCount,
  findActiveItem,
  moduleOfItem,
} from '../navModel';
import { groupByArea } from '../areas';
import { keepSame } from 'dashboard/helper/outsider/keepSame';
import { closeFlyout, navPeek } from './navState';
import './nav.css';

const props = defineProps({
  menuItems: { type: Array, default: () => [] },
});

const emit = defineEmits(['openKeyShortcutModal', 'showCreateAccountModal']);

const RAIL_WIDTH = 62;
const PANEL_WIDTH = 228;
// mesmos valores do provider.js do Chatwoot, para a preferência valer nos dois menus
const SAVED_EXPANDED = 200;
const SAVED_COLLAPSED = 56;
const COLLAPSED_THRESHOLD = 160;
const TABLET = 1024;
const CONVERSATIONS = 'conversas';
const APPS = 'aplicativos';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const searchShortcut = useKbd(['$mod', 'k']);
const { updateUISettings } = useUISettings();
const { isAllowed, resolvePath, sidebarWidth } = useSidebarContext();
const { width: windowWidth } = useWindowSize();
const currentAccount = useMapGetter('getCurrentAccount');

// ---------- itens ----------
const allowed = makeAllowed(isAllowed, resolvePath);
const modules = computed(before =>
  keepSame(before, toModules(props.menuItems, allowed))
);
const activeItem = computed(() =>
  findActiveItem(modules.value, route, resolvePath)
);
const activeModuleName = computed(
  () => moduleOfItem(modules.value, activeItem.value)?.name || null
);
const countOf = item => countOfItem(item, store.getters);
// os módulos que não mudaram já são os mesmos objetos (keepSame acima): a área em que nada mudou também continua a mesma.
// Não usa keepSame aqui porque ele copiaria as opções, e a opção ativa é comparada pelo próprio objeto
const sameArea = (area, before) =>
  before?.find(
    old =>
      old.key === area.key &&
      old.main === area.main &&
      old.modules.length === area.modules.length &&
      old.modules.every((module, index) => module === area.modules[index])
  ) || area;
const areas = computed(before => {
  const { top, bottom } = groupByArea(modules.value);
  return {
    top: top.map(area => sameArea(area, before?.top)),
    bottom: bottom.map(area => sameArea(area, before?.bottom)),
  };
});
const allAreas = computed(() => [...areas.value.top, ...areas.value.bottom]);
const areaOfModule = name =>
  allAreas.value.find(area => area.modules.some(m => m.name === name)) || null;
const areaLabel = area => (area.i18n ? t(area.label) : area.label);
// as contagens de Conversas e da Caixa de Entrada falam das mesmas conversas: vale a maior. As dos aplicativos são de
// lugares diferentes: soma
const areaCount = area => {
  const counts = area.modules.map(m => moduleCount(m, store.getters));
  return area.key === APPS
    ? counts.reduce((sum, count) => sum + count, 0)
    : Math.max(0, ...counts);
};
const manageChannelsTo = computed(
  () =>
    modules.value
      .filter(module => module.name === 'Settings')
      .flatMap(itemsOf)
      .find(item => item.name === 'Settings Inboxes')?.to || null
);

// ---------- área mostrada no painel ----------
const activeArea = computed(() => areaOfModule(activeModuleName.value));
const chosenKey = ref(null);
watch(
  () => activeArea.value?.key,
  () => {
    // telas sem painel (Novidades, perfil) deixam o painel como estava
    if (activeArea.value && !activeArea.value.single)
      chosenKey.value = activeArea.value.key;
  },
  { immediate: true }
);
// um passo das Novidades pode mostrar outra área só enquanto ele está na tela
const shownArea = computed(() => {
  const peek = navPeek.module && areaOfModule(navPeek.module);
  if (peek && !peek.single) return peek;
  const withPanel = allAreas.value.filter(area => !area.single);
  return (
    withPanel.find(area => area.key === chosenKey.value) || withPanel[0] || null
  );
});

// o destino ativo fica sempre à vista (ex.: um canal ou uma opção lá embaixo)
const navRef = ref(null);
watch(activeItem, async () => {
  await nextTick();
  navRef.value
    ?.querySelector('.onav-leaf.on')
    ?.scrollIntoView({ block: 'nearest' });
});

// ---------- aberto / recolhido ----------
const isTablet = computed(() => windowWidth.value < TABLET);
const savedCollapsed = computed(
  () => (sidebarWidth?.value ?? SAVED_EXPANDED) < COLLAPSED_THRESHOLD
);
const overlayOpen = ref(false);
const collapsed = computed(() =>
  isTablet.value ? !overlayOpen.value : savedCollapsed.value
);

const toggleCollapsed = () => {
  closeFlyout();
  if (isTablet.value) {
    overlayOpen.value = !overlayOpen.value;
    return;
  }
  const next = savedCollapsed.value ? SAVED_EXPANDED : SAVED_COLLAPSED;
  if (sidebarWidth) sidebarWidth.value = next;
  updateUISettings({ sidebar_width: next });
};

const closeOverlay = () => {
  if (!overlayOpen.value) return;
  overlayOpen.value = false;
  // da próxima vez, o painel abre de novo na área da tela atual
  if (activeArea.value && !activeArea.value.single)
    chosenKey.value = activeArea.value.key;
};
watch(() => route.fullPath, closeOverlay);
watch(isTablet, closeOverlay);

const isOverlay = computed(() => isTablet.value && overlayOpen.value);
const panelOpen = computed(() => !collapsed.value && !!shownArea.value);
const shellWidth = computed(() =>
  panelOpen.value && !isTablet.value ? RAIL_WIDTH + PANEL_WIDTH : RAIL_WIDTH
);
// largura do menu para o botão do telefone (voice/PhoneFab.vue) ficar fixo logo ao lado dele
watch(
  shellWidth,
  width =>
    document.documentElement.style.setProperty(
      '--outsider-nav-width',
      `${width}px`
    ),
  { immediate: true }
);
onBeforeUnmount(() =>
  document.documentElement.style.removeProperty('--outsider-nav-width')
);

// ---------- clique numa área: volta para a última opção usada nela, ou abre a primeira ----------
const lastItem = {};
watch(
  activeItem,
  item => {
    if (item && activeArea.value) lastItem[activeArea.value.key] = item.name;
  },
  { immediate: true }
);
const openArea = area => {
  // painel aberto por cima da tela (tablet): só troca o que ele mostra
  if (isOverlay.value && !area.single) {
    chosenKey.value = area.key;
    return;
  }
  if (!area.single) chosenKey.value = area.key;
  if (activeArea.value?.key === area.key) return;
  const items = [area.main, ...area.modules].filter(Boolean).flatMap(itemsOf);
  const target =
    items.find(item => item.name === lastItem[area.key]) || items[0];
  if (target?.to) router.push(target.to).catch(() => {});
};

// ---------- tema (o do Chatwoot, para a tela inteira) ----------
const isDark = ref(document.body.classList.contains('dark'));
useMutationObserver(
  document.body,
  () => {
    isDark.value = document.body.classList.contains('dark');
  },
  { attributes: true, attributeFilter: ['class'] }
);
const themeClass = computed(() =>
  isDark.value ? 'onav-theme-dark' : 'onav-theme-light'
);
provide('outsiderNavThemeClass', themeClass);
// mesmo caminho do "Alterar tema" do Chatwoot (useAppearanceHotKeys.js): fica salvo no navegador
const toggleTheme = () => {
  LocalStorage.set(
    LOCAL_STORAGE_KEYS.COLOR_SCHEME,
    isDark.value ? 'light' : 'dark'
  );
  setColorTheme(window.matchMedia('(prefers-color-scheme: dark)').matches);
};

// marca da empresa no alto do trilho: o logo da conta (Configurações > Aparência) ou a inicial do nome
const logoFailed = ref(false);
watch(
  () => brandingState.logoUrl,
  () => {
    logoFailed.value = false;
  }
);
const companyInitial = computed(() =>
  (currentAccount.value?.name || '').trim().charAt(0).toUpperCase()
);

const clickOutsideOptions = {
  ignore: ['[data-nav-flyout]', '[data-popover-content]'],
};
</script>

<template>
  <div
    class="onav-shell relative h-full shrink-0"
    :style="{ width: `${shellWidth}px` }"
    data-outsider-desktop-nav
  >
    <aside
      v-on-click-outside="[closeOverlay, clickOutsideOptions]"
      class="onav absolute inset-y-0 ltr:left-0 rtl:right-0 z-40"
      :class="[themeClass, { 'onav--overlay': isOverlay }]"
      :aria-label="t('OUTSIDER_NAV.LABEL')"
    >
      <!-- ===== trilho ===== -->
      <div class="onav-rail" :style="{ width: `${RAIL_WIDTH}px` }">
        <span
          v-tooltip.right="currentAccount?.name"
          class="onav-mk"
          :aria-label="currentAccount?.name"
          role="img"
        >
          <img
            v-if="brandingState.logoUrl && !logoFailed"
            :src="brandingState.logoUrl"
            alt=""
            @error="logoFailed = true"
          />
          <template v-else>{{ companyInitial }}</template>
        </span>

        <!-- painel recolhido: abrir o painel, nova conversa e buscar ficam aqui -->
        <div v-if="!panelOpen" class="onav-tools">
          <button
            v-tooltip.right="t('OUTSIDER_NAV.EXPAND')"
            type="button"
            class="onav-tb"
            :aria-label="t('OUTSIDER_NAV.EXPAND')"
            data-outsider-nav-toggle
            @click="toggleCollapsed"
          >
            <span
              class="i-lucide-panel-left-open size-[18px] rtl:-scale-x-100"
            />
          </button>
          <RouterLink
            v-tooltip.right="t('COMBOBOX.SEARCH_PLACEHOLDER')"
            :to="{ name: 'search' }"
            class="onav-tb"
            :aria-label="t('COMBOBOX.SEARCH_PLACEHOLDER')"
          >
            <span class="i-lucide-search size-[18px]" />
          </RouterLink>
          <ComposeConversation align="start">
            <template #trigger="{ isOpen }">
              <button
                v-tooltip.right="t('OUTSIDER_NAV.NEW_CONVERSATION')"
                type="button"
                class="onav-tb onav-tb--new"
                :class="{ 'is-open': isOpen }"
                :aria-label="t('OUTSIDER_NAV.NEW_CONVERSATION')"
              >
                <span class="i-lucide-pen-line size-4" />
              </button>
            </template>
          </ComposeConversation>
        </div>

        <nav class="onav-areas" :aria-label="t('OUTSIDER_NAV.LABEL')">
          <ul class="onav-list">
            <NavArea
              v-for="area in areas.top"
              :key="area.key"
              :area="area"
              :label="areaLabel(area)"
              :active="activeArea?.key === area.key"
              :shown="panelOpen && shownArea?.key === area.key"
              :collapsed="!panelOpen"
              :active-item="activeItem"
              :count="areaCount(area)"
              :count-of="countOf"
              :manage-channels-to="manageChannelsTo"
              @open="openArea(area)"
            />
          </ul>
        </nav>

        <ul class="onav-list onav-foot">
          <NavArea
            v-for="area in areas.bottom"
            :key="area.key"
            :area="area"
            :label="areaLabel(area)"
            :active="activeArea?.key === area.key"
            :shown="panelOpen && shownArea?.key === area.key"
            :collapsed="!panelOpen"
            :active-item="activeItem"
            :count="areaCount(area)"
            :count-of="countOf"
            @open="openArea(area)"
          />
        </ul>
        <NavProfile
          :is-dark="isDark"
          @toggle-theme="toggleTheme"
          @open-key-shortcut-modal="emit('openKeyShortcutModal')"
          @show-create-account-modal="emit('showCreateAccountModal')"
        />
      </div>

      <!-- ===== painel da área ===== -->
      <section
        v-if="panelOpen"
        class="onav-panel"
        :style="{ width: `${PANEL_WIDTH}px` }"
        :data-nav-panel="shownArea.key"
        :aria-label="areaLabel(shownArea)"
      >
        <header class="onav-hd">
          <h2 class="onav-title">{{ areaLabel(shownArea) }}</h2>
          <button
            v-tooltip.bottom="t('OUTSIDER_NAV.COLLAPSE')"
            type="button"
            class="onav-tb"
            :aria-label="t('OUTSIDER_NAV.COLLAPSE')"
            data-outsider-nav-toggle
            @click="toggleCollapsed"
          >
            <span
              class="i-lucide-panel-left-close size-[18px] rtl:-scale-x-100"
            />
          </button>
          <ComposeConversation
            v-if="shownArea.key === CONVERSATIONS"
            align="start"
          >
            <template #trigger="{ isOpen }">
              <button
                v-tooltip.bottom="t('OUTSIDER_NAV.NEW_CONVERSATION')"
                type="button"
                class="onav-tb onav-tb--new"
                :class="{ 'is-open': isOpen }"
                :aria-label="t('OUTSIDER_NAV.NEW_CONVERSATION')"
              >
                <span class="i-lucide-pen-line size-4" />
              </button>
            </template>
          </ComposeConversation>
        </header>
        <RouterLink :to="{ name: 'search' }" class="onav-si">
          <span class="i-lucide-search size-4 shrink-0" />
          <span class="flex-1 min-w-0 truncate">
            {{ t('COMBOBOX.SEARCH_PLACEHOLDER') }}
          </span>
          <kbd>{{ searchShortcut }}</kbd>
        </RouterLink>
        <nav
          ref="navRef"
          class="onav-scroll"
          :aria-label="areaLabel(shownArea)"
        >
          <NavPanel
            :key="shownArea.key"
            :area="shownArea"
            :active-item="activeItem"
            :count-of="countOf"
            :manage-channels-to="manageChannelsTo"
            @navigate="closeOverlay"
          />
        </nav>
      </section>
    </aside>
  </div>
</template>
