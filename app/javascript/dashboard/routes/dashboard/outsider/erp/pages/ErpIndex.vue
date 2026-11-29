<script setup>
// OUTSIDER: pagina da secao ERP. A aba vem da rota (erp/:tab): Orcamentos, OS, Pedidos e Notas fiscais (todo o historico
// do ERP, com filtros, tabela e o painel de detalhe, ErpRecords) e, para o administrador, as Configuracoes. A OS tambem
// tem o quadro (espelho); as Notas trocam entre Produtos (NF-e) e Servicos (NFS-e). "Novo cliente" cadastra no ERP (com a
// gravacao de clientes ligada). Produtos: consulta do cadastro com as fotos (ErpProducts). Modelos de relatorio: o estudio
// dos relatorios da OS e do orcamento (ErpPrints, administrador). Um erro dentro de uma aba aparece na tela com a mensagem em vez de deixar a pagina em branco.
// Navegacao em dois niveis: os grupos (Orcamentos e OS, Fiscal e financeiro, Relatorios e desempenho, Configuracoes,
// sidebar.js ERP_GROUPS) em cima e as abas do grupo embaixo; Lista/Quadro/Mapa (OS) e Produtos/Servicos (notas) na linha
// das abas, em botões grandes. As Configuracoes sao varias abas (settings/settingsPages.js) com um ErpSettings so (a
// mesma instancia entre elas, para nao perder o que foi digitado); erp/settings abre a primeira. O Mapa dos agendamentos (apps/map/ScheduleMapArea) abre aqui dentro da aba OS.
import { ref, computed, watch, onErrorCaptured } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ErpBoard from '../components/ErpBoard.vue';
import ErpSettings from '../components/ErpSettings.vue';
import ErpProducts from '../products/ErpProducts.vue';
import ErpRecords from '../records/ErpRecords.vue';
import ErpPrints from '../prints/ErpPrints.vue';
import ErpClientDialog from '../clients/ErpClientDialog.vue';
import ScheduleMapArea from '../../apps/map/ScheduleMapArea.vue';
import { kindForTab } from '../records/recordsConfig';
import { erpTabs, erpGroups } from '../sidebar';
import { reportTabs } from '../../reports/reportsCatalog';
import { erpState, ERP_ROUTE } from '../erpStore';
import {
  SETTINGS_TAB_NAMES,
  LEGACY_SETTINGS_TAB,
  settingsNav,
} from '../settings/settingsPages';
import { allows } from '../../access/accessStore';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const MODE_KEY = 'outsider-erp-os-mode';
const NOTES_KEY = 'outsider-erp-notes-mode';
const NOTE_KINDS = ['invoices', 'service_invoices'];
const stored = (key, allowed, fallback) => {
  try {
    const value = window.localStorage.getItem(key);
    return allowed.includes(value) ? value : fallback;
  } catch {
    return fallback;
  }
};
const remember = (key, value) => {
  try {
    window.localStorage.setItem(key, value);
  } catch {
    // sem armazenamento: só não lembra
  }
};

const tabs = computed(() => erpTabs());
// relatórios: abas separadas das dos módulos (reports/reportsCatalog.js)
const reports = computed(() => (erpState.loaded ? reportTabs() : []));
const tab = computed(() => {
  const names = [...tabs.value, ...reports.value].map(item => item.name);
  // o endereço antigo erp/settings abre a primeira página das Configurações
  const asked =
    route.params.tab === LEGACY_SETTINGS_TAB
      ? SETTINGS_TAB_NAMES[0]
      : route.params.tab;
  return names.includes(asked) ? asked : names[0] || '';
});
const isSettings = computed(() => SETTINGS_TAB_NAMES.includes(tab.value));
// aba das Configurações com campo errado (vermelho) ou alteração não salva (âmbar)
const settingsMark = name => {
  if (settingsNav.errorPages.includes(name)) return 'bg-n-ruby-9';
  if (settingsNav.dirtyPages.includes(name)) return 'bg-n-amber-9';
  return '';
};
const go = name => {
  if (name === tab.value) return;
  router.push({ name: ERP_ROUTE, params: { ...route.params, tab: name } });
};

const groups = computed(() => erpGroups());
const currentGroup = computed(
  () =>
    groups.value.find(group =>
      group.items.some(item => item.name === tab.value)
    ) || null
);
// a última aba aberta em cada grupo: voltar ao grupo volta nela
const lastInGroup = ref({});
watch(
  [tab, currentGroup],
  ([name, group]) => {
    if (group) lastInGroup.value = { ...lastInGroup.value, [group.key]: name };
  },
  { immediate: true }
);
const goGroup = group => {
  const last = lastInGroup.value[group.key];
  const target = group.items.some(item => item.name === last)
    ? last
    : group.items[0].name;
  go(target);
};
const notesMode = ref(stored(NOTES_KEY, NOTE_KINDS, 'invoices'));
const currentReport = computed(() =>
  reports.value.find(item => item.name === tab.value)
);
const kind = computed(() =>
  tab.value === 'notas' ? notesMode.value : kindForTab(tab.value)
);
const osMode = ref(
  route.query.modo === 'mapa'
    ? 'map'
    : stored(MODE_KEY, ['table', 'board', 'map'], 'table')
);
// o quadro (Kanban) e o mapa têm linhas próprias no perfil de acesso: sem "Vê" fica só a lista
const boardAllowed = computed(() => allows('erp_order_board', 'view'));
const mapAllowed = computed(() => allows('erp_schedule_map', 'view'));
const OS_MODES = [
  { key: 'table', icon: 'i-lucide-list', label: 'TABLE' },
  { key: 'board', icon: 'i-lucide-kanban', label: 'BOARD' },
  { key: 'map', icon: 'i-lucide-map', label: 'MAP' },
];
const osModes = computed(() =>
  OS_MODES.filter(
    mode =>
      mode.key === 'table' ||
      (mode.key === 'board' && boardAllowed.value) ||
      (mode.key === 'map' && mapAllowed.value)
  )
);
// "Ver OS da máquina" (?machine=) abre sempre a lista, que filtra pela máquina
const showBoard = computed(
  () =>
    tab.value === 'os' &&
    osMode.value === 'board' &&
    boardAllowed.value &&
    !route.query.machine
);
const showMap = computed(
  () =>
    tab.value === 'os' &&
    osMode.value === 'map' &&
    mapAllowed.value &&
    !route.query.machine &&
    !route.query.open
);
// o botão aceso é o que está na tela ("Abrir OS" no balão do mapa mostra a lista com o painel; ao fechar, volta o mapa)
const shownMode = computed(() => {
  if (showMap.value) return 'map';
  return showBoard.value ? 'board' : 'table';
});
const fills = computed(
  () =>
    (kind.value && !showBoard.value) ||
    tab.value === 'produtos' ||
    showMap.value
);
// os botões de Lista/Quadro/Mapa e Produtos/Serviços: grandes, o escolhido na cor da marca
const MODE_BUTTON =
  'flex items-center gap-2 h-9 px-3.5 text-[13px] font-medium rounded-lg whitespace-nowrap transition-colors';
const modeClass = active =>
  active
    ? 'bg-n-brand text-white shadow-sm'
    : 'text-n-slate-11 hover:text-n-slate-12 hover:bg-n-alpha-2';

const setMode = value => {
  // o mapa não mostra o painel da OS: escolher o mapa fecha o painel aberto
  const open = value === 'map' ? undefined : route.query.open;
  if (route.query.modo || open !== route.query.open)
    router.replace({ query: { ...route.query, open, modo: undefined } });
  osMode.value = value;
  remember(MODE_KEY, value);
};
const setNotesMode = value => {
  notesMode.value = value;
  remember(NOTES_KEY, value);
};

const clientDialog = ref(null);

// erro numa aba: mostra o motivo (antes a aba ficava em branco)
const crash = ref('');
onErrorCaptured(error => {
  crash.value = error?.message || String(error);
  // eslint-disable-next-line no-console
  console.error('[ERP]', error);
  return false;
});
watch(tab, () => {
  crash.value = '';
});
</script>

<template>
  <section class="flex w-full h-full overflow-hidden bg-n-surface-1">
    <div class="flex flex-col w-full h-full min-w-0">
      <header class="px-4 shrink-0 sm:px-6">
        <div class="pt-5 mx-auto max-w-[110rem]">
          <div class="flex flex-wrap items-end justify-between gap-3">
            <div class="flex flex-col gap-0.5 min-w-0">
              <span class="text-xs font-medium text-n-slate-11">
                {{ t('OUTSIDER_ERP.TITLE') }}
                <template v-if="currentGroup">
                  · {{ t(currentGroup.label) }}
                </template>
              </span>
              <div class="flex flex-wrap items-center gap-x-3 gap-y-1">
                <h1 class="mb-0 text-xl font-medium text-n-slate-12">
                  {{
                    currentReport
                      ? t(currentReport.label)
                      : isSettings
                        ? t('OUTSIDER_ERP.TABS.SETTINGS')
                        : tab
                          ? t(`OUTSIDER_ERP.TABS.${tab.toUpperCase()}`)
                          : t('OUTSIDER_ERP.SIDEBAR')
                  }}
                </h1>
                <Button
                  v-if="erpState.canRegisterClient"
                  size="xs"
                  variant="faded"
                  color="teal"
                  icon="i-lucide-user-plus"
                  :label="t('OUTSIDER_ERP.CLIENT.NEW')"
                  @click="clientDialog?.open()"
                />
              </div>
            </div>
            <nav
              v-if="groups.length > 1"
              class="flex items-center max-w-full gap-1 p-1 overflow-x-auto rounded-xl bg-n-alpha-2"
              data-erp-groups
            >
              <button
                v-for="group in groups"
                :key="group.key"
                type="button"
                class="flex items-center gap-2 h-9 px-3.5 text-[13px] rounded-lg whitespace-nowrap"
                :class="
                  currentGroup?.key === group.key
                    ? 'bg-n-solid-1 text-n-slate-12 font-medium shadow-sm'
                    : 'text-n-slate-11 hover:text-n-slate-12'
                "
                :title="t(group.label)"
                @click="goGroup(group)"
              >
                <Icon :icon="group.icon" class="size-4" />
                <span
                  :class="
                    currentGroup?.key === group.key
                      ? 'inline'
                      : 'hidden md:inline'
                  "
                >
                  {{ t(group.label) }}
                </span>
              </button>
            </nav>
          </div>
          <div
            v-if="currentGroup"
            class="flex flex-wrap items-center justify-between mt-3 border-b gap-x-3 border-n-weak"
          >
            <nav
              class="flex items-center gap-1 -mb-px overflow-x-auto"
              data-erp-tabs
            >
              <button
                v-for="item in currentGroup.items"
                :key="item.name"
                type="button"
                class="flex items-center gap-1.5 h-10 px-3 text-[13px] border-b-2 whitespace-nowrap"
                :class="
                  tab === item.name
                    ? 'border-n-brand text-n-slate-12 font-medium'
                    : 'border-transparent text-n-slate-11 hover:text-n-slate-12'
                "
                @click="go(item.name)"
              >
                <Icon :icon="item.icon" class="size-4" />
                {{ t(item.label) }}
                <span
                  v-if="settingsMark(item.name)"
                  class="rounded-full size-2"
                  :class="settingsMark(item.name)"
                />
              </button>
            </nav>
            <div class="flex items-center gap-2 py-1.5">
              <div
                v-if="tab === 'os' && osModes.length > 1"
                class="flex items-center gap-1 p-1 rounded-xl bg-n-alpha-1 outline outline-1 -outline-offset-1 outline-n-weak"
                data-erp-os-modes
              >
                <button
                  v-for="mode in osModes"
                  :key="mode.key"
                  type="button"
                  :class="[MODE_BUTTON, modeClass(shownMode === mode.key)]"
                  :data-erp-os-mode="mode.key"
                  @click="setMode(mode.key)"
                >
                  <Icon :icon="mode.icon" class="size-4" />
                  {{ t(`OUTSIDER_ERP.RECORDS.ORDERS.${mode.label}`) }}
                </button>
              </div>
              <div
                v-if="tab === 'notas'"
                class="flex items-center gap-1 p-1 rounded-xl bg-n-alpha-1 outline outline-1 -outline-offset-1 outline-n-weak"
              >
                <button
                  v-for="mode in NOTE_KINDS"
                  :key="mode"
                  type="button"
                  :class="[MODE_BUTTON, modeClass(notesMode === mode)]"
                  @click="setNotesMode(mode)"
                >
                  <Icon
                    :icon="
                      mode === 'invoices'
                        ? 'i-lucide-package'
                        : 'i-lucide-hammer'
                    "
                    class="size-4"
                  />
                  {{
                    t(
                      `OUTSIDER_ERP.RECORDS.${mode === 'invoices' ? 'INVOICES' : 'SERVICE_INVOICES'}.MODE`
                    )
                  }}
                </button>
              </div>
            </div>
          </div>
        </div>
      </header>
      <main
        class="flex-1 min-h-0 px-4 pt-4 sm:px-6"
        :class="
          fills ? 'overflow-y-auto md:overflow-hidden' : 'overflow-y-auto'
        "
      >
        <div
          class="w-full mx-auto max-w-[110rem]"
          :class="fills ? 'md:h-full pb-4 md:pb-0' : 'pb-8'"
        >
          <div
            v-if="crash"
            class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-ruby-2"
          >
            <Icon
              icon="i-lucide-triangle-alert"
              class="size-8 text-n-ruby-11"
            />
            <p class="max-w-xl mb-0 text-sm break-words text-n-ruby-11">
              {{ t('OUTSIDER_ERP.RECORDS.ERROR', { message: crash }) }}
            </p>
            <Button
              size="sm"
              variant="faded"
              color="slate"
              :label="t('OUTSIDER_ERP.CONTACT.RETRY')"
              @click="crash = ''"
            />
          </div>
          <ErpBoard v-else-if="showBoard" />
          <div
            v-else-if="showMap"
            class="h-[calc(100vh-12rem)] md:h-full overflow-hidden rounded-xl outline outline-1 -outline-offset-1 outline-n-weak"
            data-erp-os-map
          >
            <ScheduleMapArea />
          </div>
          <ErpRecords v-else-if="kind" :key="kind" :kind="kind" />
          <ErpProducts v-else-if="tab === 'produtos'" />
          <component
            :is="currentReport.report.component"
            v-else-if="currentReport"
            :key="currentReport.name"
          />
          <ErpPrints v-else-if="tab === 'modelos'" />
          <ErpSettings v-else-if="isSettings" :page="tab" />
          <div
            v-else
            class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
          >
            <Icon
              icon="i-lucide-clipboard-list"
              class="size-10 text-n-slate-9"
            />
            <p class="max-w-md mb-0 text-sm text-n-slate-11">
              {{
                erpState.administrator
                  ? t('OUTSIDER_ERP.STATES.OFF_ADMIN')
                  : t('OUTSIDER_ERP.STATES.OFF')
              }}
            </p>
          </div>
        </div>
      </main>
    </div>
    <ErpClientDialog ref="clientDialog" />
  </section>
</template>
