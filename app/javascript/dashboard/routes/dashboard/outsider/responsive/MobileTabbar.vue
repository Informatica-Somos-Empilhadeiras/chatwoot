<script setup>
// OUTSIDER: barra de navegação de baixo no celular (abaixo de 768 px), no lugar do menu lateral.
// Usa os mesmos itens do menu lateral do Chatwoot (Sidebar.vue passa o menuItems), com as mesmas
// permissões, então tudo que aparece no menu aparece aqui, e o que some lá some aqui.
//
// Hierarquia pensada para chegar em qualquer tela com no máximo 3 toques:
// - 4 módulos fixos (Conversas, CRM, Telefonia, Contatos; os que a pessoa não tem dão a vez aos
//   próximos) e "Mais" com o resto (Caixa de entrada, Status, Relatórios, Configurações...).
// - Com ramal ligado, o telefone é o botão redondo do meio da barra (voice/phoneMenu.js): o agente
//   abre o teclado; o administrador vê "Ligar" e os painéis da Telefonia. Aí ficam 3 módulos fixos,
//   dois de cada lado do telefone, e a Telefonia sai dos fixos (o agente a encontra em "Mais").
// - Conversas abre a lista direto (1 toque). Já na lista, tocar de novo em Conversas abre, logo
//   acima do botão, os filtros e os canais (2 toques para trocar de canal).
// - Módulo com várias seções (CRM, Telefonia, Contatos) abre as seções logo acima do botão.
// - Em "Mais", um módulo com seções abre as seções no mesmo quadro (Mais > Relatórios > Visão geral).
// A barra some com uma conversa aberta (a conversa usa a tela toda, como no WhatsApp) e com o
// teclado aberto.
// OUTSIDER (app Somos Chat): as opções abrem em tela cheia (MobileScreenMenu), não mais num quadro por cima:
// "Mais" em cartões, subopções numa tela seguinte. O botão do telefone abre o telefone (teclado, recentes,
// favoritos, contatos, ramais) para todos; os painéis da Telefonia do administrador ficam em Mais.
import { computed, ref, watch, nextTick } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useEventListener, useWindowSize } from '@vueuse/core';
import { useStore } from 'vuex';
import { useSidebarContext } from 'dashboard/components-next/sidebar/provider';
import { phone } from '../voice/phone';
import { PHONE_DOT, phoneState, revealPhone } from '../voice/phoneMenu';
import { SMALL_SCREEN, viewportState } from './screen';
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

const PRIMARY = [
  'OutsiderMyPhone',
  'Conversation',
  'OutsiderCrm',
  'OutsiderVoice',
  'Contacts',
];
const PRIMARY_SLOTS = 4;
const PRIMARY_SLOTS_WITH_PHONE = 3;
const VOICE = 'OutsiderVoice';
const PHONE = 'phone';
const CONVERSATION = 'Conversation';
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

const modules = computed(() => toModules(props.menuItems, allowed));

const primaryModules = computed(() => {
  const slots = phoneOn.value ? PRIMARY_SLOTS_WITH_PHONE : PRIMARY_SLOTS;
  const skip = m => phoneOn.value && m.name === VOICE;
  const list = PRIMARY.map(name => modules.value.find(m => m.name === name))
    .filter(m => m && !skip(m))
    .slice(0, slots);
  modules.value.forEach(m => {
    if (list.length < slots && !list.includes(m) && !skip(m)) list.push(m);
  });
  return list;
});
// com o telefone no meio: metade dos módulos de cada lado dele
const leftModules = computed(() =>
  phoneOn.value
    ? primaryModules.value.slice(0, Math.ceil(primaryModules.value.length / 2))
    : primaryModules.value
);
const rightModules = computed(() =>
  phoneOn.value
    ? primaryModules.value.slice(Math.ceil(primaryModules.value.length / 2))
    : []
);
const moreModules = computed(() =>
  modules.value.filter(m => !primaryModules.value.includes(m))
);

const isItemActive = item => {
  if (!item.to) return false;
  const path = resolvePath(item.to);
  if (route.path === path || route.path.startsWith(`${path}/`)) return true;
  // a mesma tela pode servir a mais de um menu (Outlook e Gmail): só vale se os parâmetros baterem
  return !!item.activeOn?.includes(route.name) && paramsMatch(item, route);
};
const isModuleActive = module => itemsOf(module).some(isItemActive);
const activeModule = computed(
  () =>
    primaryModules.value.find(isModuleActive) ||
    (moreModules.value.some(isModuleActive) ? 'more' : null)
);

const countOf = item => countOfItem(item, store.getters);
const moduleCount = module => moduleCountOf(module, store.getters);

// ---------- quadro de opções acima do botão ----------
const sheet = ref(null); // { anchor, title, groups, back, actions }
const buttons = ref({});
const sheetRef = ref(null);
const sheetStyle = ref({});
const arrowLeft = ref(0);

const closeSheet = () => {
  sheet.value = null;
};

const place = async () => {
  await nextTick();
  const button = buttons.value[sheet.value?.anchor];
  const panel = sheetRef.value;
  if (!button || !panel) return;
  const rect = button.getBoundingClientRect();
  const panelWidth = panel.offsetWidth;
  const center = rect.left + rect.width / 2;
  const left = Math.min(
    Math.max(8, center - panelWidth / 2),
    window.innerWidth - panelWidth - 8
  );
  sheetStyle.value = { left: `${left}px` };
  arrowLeft.value = Math.min(Math.max(16, center - left), panelWidth - 16);
};

const openSheet = value => {
  sheet.value = value;
  place();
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

// ---------- o botão do telefone no meio da barra ----------
const phoneStatus = computed(() => phoneState());
const phoneInCall = computed(() => phoneStatus.value === 'in_call');
const phoneDot = computed(
  () => PHONE_DOT[phoneStatus.value] || PHONE_DOT.offline
);
const phoneTitle = computed(
  () =>
    `${t('OUTSIDER_NAV.PHONE.TITLE')} · ${t(`OUTSIDER_NAV.PHONE.STATUS.${phoneStatus.value}`)}`
);

// o telefone (teclado, recentes, favoritos, contatos, ramais) em tela cheia, para todos
const onPhone = () => {
  closeSheet();
  router.push({
    name: 'outsider_my_phone',
    params: { accountId: route.params.accountId },
  });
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

const onTab = module => {
  if (sheet.value?.anchor === module.name) {
    closeSheet();
    return;
  }
  if (module.to) {
    go(module.to);
    return;
  }
  // Conversas: primeiro toque abre a lista; com a lista já aberta, abre canais e filtros
  if (module.name === CONVERSATION && activeModule.value !== module) {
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
    primaryModules.value.length > 0
);

watch(() => route.fullPath, closeSheet);
watch(visible, value => {
  if (!value) closeSheet();
});
useEventListener(window, 'keydown', event => {
  if (event.key === 'Escape') closeSheet();
});
useEventListener(window, 'resize', () => sheet.value && place());

// só um botão fica "aberto" (ícone + nome): o do quadro aberto ou, sem quadro, o da tela atual
const highlighted = computed(() => {
  if (sheet.value) return sheet.value.anchor;
  if (activeModule.value === 'more') return 'more';
  return activeModule.value?.name || null;
});

const setButton = (name, el) => {
  if (el) buttons.value[name] = el;
};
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
        class="fixed inset-x-0 bottom-0 z-[46] px-2 pt-1.5 pb-[max(0.5rem,env(safe-area-inset-bottom))] pointer-events-none"
        :aria-label="t('OUTSIDER_RESPONSIVE.NAVIGATION')"
        data-outsider-tabbar
      >
        <div
          class="flex items-center justify-around h-16 gap-1 px-1.5 mx-auto border shadow-lg pointer-events-auto max-w-md rounded-[1.375rem] border-n-weak bg-n-solid-1/95 backdrop-blur-md"
        >
          <button
            v-for="module in leftModules"
            :key="module.name"
            :ref="el => setButton(module.name, el)"
            type="button"
            class="relative flex items-center justify-center min-w-0 gap-1.5 rounded-full h-11 transition-all duration-200 ease-out"
            :class="
              highlighted === module.name
                ? [
                    'bg-n-brand/10 text-n-brand dark:bg-n-brand/30 dark:text-n-slate-12 flex-auto max-w-[11rem]',
                    phoneOn ? 'px-3' : 'px-4',
                  ]
                : [
                    'flex-none text-n-slate-11 active:bg-n-alpha-2',
                    phoneOn ? 'w-11' : 'w-12',
                  ]
            "
            :aria-label="module.label"
            :aria-current="activeModule === module ? 'page' : undefined"
            :aria-expanded="sheet?.anchor === module.name"
            @click="onTab(module)"
          >
            <span
              class="grid shrink-0 size-6 place-content-center [&>span]:size-[22px] [&_svg]:size-[22px]"
            >
              <component :is="renderIcon(module.icon)" />
            </span>
            <span
              v-if="highlighted === module.name"
              class="font-semibold truncate"
              :class="phoneOn ? 'text-xs' : 'text-[13px]'"
            >
              {{ module.label }}
            </span>
            <span
              v-if="
                module.name === 'Conversation' &&
                activeModule === module &&
                !sheet
              "
              class="i-lucide-chevron-up size-3.5 shrink-0 opacity-70"
            />
            <span
              v-if="moduleCount(module) > 0"
              class="absolute top-1 ltr:right-[calc(50%-1.1rem)] rtl:left-[calc(50%-1.1rem)] size-2.5 rounded-full ring-2 ring-n-solid-1 outsider-brand-dot"
              :class="{ hidden: highlighted === module.name }"
            />
          </button>
          <button
            v-if="phoneOn"
            :ref="el => setButton(PHONE, el)"
            type="button"
            class="relative grid shrink-0 place-items-center text-white transition rounded-full shadow-lg size-14 -translate-y-3 bg-n-brand shadow-black/25 ring-4 ring-n-solid-1 active:scale-95"
            :class="{ 'brightness-110': highlighted === PHONE }"
            :aria-label="phoneTitle"
            :aria-expanded="sheet?.anchor === PHONE"
            data-testid="outsider-phone-tab"
            @click="onPhone"
          >
            <span
              v-if="phoneInCall"
              class="absolute inset-0 rounded-full ring-4 ring-n-teal-9/50 animate-ping"
            />
            <span
              :class="phoneInCall ? 'i-lucide-phone-call' : 'i-lucide-phone'"
              class="size-6"
            />
            <span
              class="absolute bottom-0.5 ltr:right-0.5 rtl:left-0.5 size-3 rounded-full ring-2 ring-n-solid-1"
              :class="phoneDot"
            />
          </button>
          <button
            v-for="module in rightModules"
            :key="module.name"
            :ref="el => setButton(module.name, el)"
            type="button"
            class="relative flex items-center justify-center min-w-0 gap-1.5 rounded-full h-11 transition-all duration-200 ease-out"
            :class="
              highlighted === module.name
                ? [
                    'bg-n-brand/10 text-n-brand dark:bg-n-brand/30 dark:text-n-slate-12 flex-auto max-w-[11rem]',
                    phoneOn ? 'px-3' : 'px-4',
                  ]
                : [
                    'flex-none text-n-slate-11 active:bg-n-alpha-2',
                    phoneOn ? 'w-11' : 'w-12',
                  ]
            "
            :aria-label="module.label"
            :aria-current="activeModule === module ? 'page' : undefined"
            :aria-expanded="sheet?.anchor === module.name"
            @click="onTab(module)"
          >
            <span
              class="grid shrink-0 size-6 place-content-center [&>span]:size-[22px] [&_svg]:size-[22px]"
            >
              <component :is="renderIcon(module.icon)" />
            </span>
            <span
              v-if="highlighted === module.name"
              class="font-semibold truncate"
              :class="phoneOn ? 'text-xs' : 'text-[13px]'"
            >
              {{ module.label }}
            </span>
            <span
              v-if="
                module.name === 'Conversation' &&
                activeModule === module &&
                !sheet
              "
              class="i-lucide-chevron-up size-3.5 shrink-0 opacity-70"
            />
            <span
              v-if="moduleCount(module) > 0"
              class="absolute top-1 ltr:right-[calc(50%-1.1rem)] rtl:left-[calc(50%-1.1rem)] size-2.5 rounded-full ring-2 ring-n-solid-1 outsider-brand-dot"
              :class="{ hidden: highlighted === module.name }"
            />
          </button>
          <button
            v-if="moreModules.length"
            :ref="el => setButton('more', el)"
            type="button"
            class="relative flex items-center justify-center min-w-0 gap-1.5 rounded-full h-11 transition-all duration-200 ease-out"
            :class="
              highlighted === 'more'
                ? 'px-4 bg-n-brand/10 text-n-brand dark:bg-n-brand/30 dark:text-n-slate-12 flex-auto max-w-[11rem]'
                : 'w-12 flex-none text-n-slate-11 active:bg-n-alpha-2'
            "
            :aria-label="t('OUTSIDER_RESPONSIVE.MORE')"
            :aria-expanded="sheet?.anchor === 'more'"
            @click="onMore"
          >
            <span class="i-lucide-layout-grid size-[22px] shrink-0" />
            <span
              v-if="highlighted === 'more'"
              class="text-[13px] font-semibold truncate"
            >
              {{ t('OUTSIDER_RESPONSIVE.MORE') }}
            </span>
            <span
              v-if="moreModules.some(m => moduleCount(m) > 0)"
              class="absolute top-1 ltr:right-[calc(50%-1.1rem)] rtl:left-[calc(50%-1.1rem)] size-2.5 rounded-full ring-2 ring-n-solid-1 outsider-brand-dot"
            />
          </button>
        </div>
      </nav>
    </template>
  </Teleport>
</template>
