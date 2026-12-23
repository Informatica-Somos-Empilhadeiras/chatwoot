<script setup>
// OUTSIDER: as opções da barra de baixo do celular em tela cheia (no lugar do quadro que abria por cima).
// "Mais" mostra os módulos em cartões grandes, com a pessoa no topo e a conta embaixo; um módulo com
// subopções abre outra tela com elas em lista (voltar com ‹ ou com o Voltar do celular).
// Quem decide o que entra é o MobileTabbar (mesmos itens e permissões do menu lateral).
import { computed, onBeforeUnmount, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { renderIcon, itemsOf } from '../navigation/navModel';
import { onAppBack } from '../app/nativeApp';

const props = defineProps({
  sheet: { type: Object, required: true },
  tiles: { type: Boolean, default: false },
  accountRows: { type: Array, default: () => [] },
  isActive: { type: Function, required: true },
  countOf: { type: Function, required: true },
});
const emit = defineEmits(['item', 'action', 'back', 'close']);

const { t } = useI18n();
const user = useMapGetter('getCurrentUser');
const availability = useMapGetter('getCurrentUserAvailability');

// cores dos cartões do Mais (fundo claro + ícone forte), na ordem dos módulos
const TILE_COLORS = [
  'bg-[#e6f4ea] text-[#00663B]',
  'bg-[#e0f2fe] text-[#0369a1]',
  'bg-[#e0e7ff] text-[#4338ca]',
  'bg-[#dcfce7] text-[#15803d]',
  'bg-[#fee2e2] text-[#b91c1c]',
  'bg-[#fef3c7] text-[#b45309]',
  'bg-[#f3e8ff] text-[#7e22ce]',
  'bg-[#ecfeff] text-[#0e7490]',
  'bg-[#fdf2f8] text-[#be185d]',
];

const items = computed(() =>
  props.sheet.groups.flatMap(group => group.items || [])
);
const hasChildren = item =>
  item.module && !item.module.to && itemsOf(item.module).length > 1;

const back = () => (props.sheet.back ? emit('back') : emit('close'));

let off = null;
onMounted(() => {
  off = onAppBack(back);
});
onBeforeUnmount(() => off?.());
</script>

<template>
  <section
    class="fixed inset-x-0 top-0 z-[45] flex flex-col bg-n-background bottom-[calc(4.75rem+env(safe-area-inset-bottom))]"
    data-outsider-screen-menu
  >
    <header
      class="shrink-0 bg-[#00663B] text-white px-4 pt-[max(0.5rem,env(safe-area-inset-top))]"
    >
      <div class="flex items-center gap-3 h-14">
        <button
          v-if="sheet.back || !tiles"
          type="button"
          class="grid -ms-2 rounded-full size-10 place-content-center active:bg-white/15"
          :aria-label="t('OUTSIDER_RESPONSIVE.BACK')"
          @click="back"
        >
          <span class="i-lucide-arrow-left size-6" />
        </button>
        <h1 class="flex-1 min-w-0 mb-0 text-xl font-bold truncate !text-white">
          {{ sheet.title }}
        </h1>
        <button
          v-if="tiles"
          type="button"
          class="grid rounded-full size-10 place-content-center active:bg-white/15"
          :aria-label="t('OUTSIDER_RESPONSIVE.CLOSE')"
          @click="emit('close')"
        >
          <span class="i-lucide-x size-6" />
        </button>
      </div>
      <div v-if="tiles" class="flex items-center gap-3 pb-4">
        <Avatar
          :name="user?.name || ''"
          :src="user?.avatar_url || ''"
          :size="48"
          rounded-full
        />
        <div class="flex-1 min-w-0">
          <p class="mb-0 font-semibold truncate !text-white">
            {{ user?.name }}
          </p>
          <p class="mb-0 text-xs truncate opacity-85 !text-white">
            {{ user?.email }}
          </p>
        </div>
        <span
          class="flex items-center gap-1.5 px-3 py-1 text-xs font-bold rounded-full bg-[#e3f8d2] text-[#00512F]"
        >
          <span
            class="rounded-full size-2"
            :class="{
              'bg-[#1fa855]': availability === 'online',
              'bg-[#f59e0b]': availability === 'busy',
              'bg-n-slate-9': availability === 'offline',
            }"
          />
          {{ t(`OUTSIDER_RESPONSIVE.STATUS.${availability || 'online'}`) }}
        </span>
      </div>
    </header>

    <div class="flex-1 min-h-0 overflow-y-auto overscroll-contain">
      <div v-if="sheet.actions.length" class="px-3 pt-3">
        <button
          v-for="action in sheet.actions"
          :key="action.key"
          type="button"
          class="flex items-center justify-center w-full gap-2 text-base font-semibold text-white h-12 rounded-2xl bg-[#00663B] active:brightness-110"
          @click="emit('action', action)"
        >
          <span :class="action.icon" class="size-5" />
          {{ action.label }}
        </button>
      </div>

      <!-- Mais: cartões grandes -->
      <div v-if="tiles" class="grid grid-cols-3 gap-2.5 p-3">
        <button
          v-for="(item, index) in items"
          :key="item.name"
          type="button"
          class="relative flex flex-col items-center gap-2 px-2 py-3.5 text-[13px] font-semibold text-center border rounded-2xl bg-n-solid-1 border-n-weak text-n-slate-12 active:bg-n-alpha-2"
          :data-testid="`outsider-more-${item.name}`"
          @click="emit('item', item)"
        >
          <span
            class="grid size-12 rounded-[14px] place-content-center [&_span]:size-6 [&_svg]:size-6"
            :class="TILE_COLORS[index % TILE_COLORS.length]"
          >
            <component :is="renderIcon(item.icon)" v-if="item.icon" />
          </span>
          <span class="leading-tight line-clamp-2">{{ item.label }}</span>
          <span
            v-if="countOf(item) > 0"
            class="absolute top-2 end-2 min-w-5 h-5 px-1.5 rounded-full text-[11px] font-bold leading-5 text-white bg-[#1fa855]"
          >
            {{ countOf(item) }}
          </span>
        </button>
      </div>

      <!-- subopções: lista, com os grupos como títulos -->
      <template v-else>
        <template v-for="group in sheet.groups" :key="group.name">
          <p
            v-if="group.label"
            class="px-4 pt-4 pb-1 text-xs font-bold tracking-wide uppercase text-[#00663B] dark:text-n-slate-11"
          >
            {{ group.label }}
          </p>
          <button
            v-for="item in group.items"
            :key="item.name"
            type="button"
            class="flex items-center w-full gap-3.5 px-4 py-3 text-left border-b border-n-weak active:bg-n-alpha-2"
            :class="isActive(item) ? 'bg-[#00663B]/5' : ''"
            @click="emit('item', item)"
          >
            <span
              class="grid shrink-0 size-10 rounded-xl place-content-center bg-[#ecf7ef] text-[#00663B] dark:bg-n-alpha-2 dark:text-n-slate-12 [&_span]:size-5 [&_svg]:size-5"
            >
              <component
                :is="renderIcon(item.icon || sheet.icon)"
                v-if="item.icon || sheet.icon"
              />
              <span v-else class="i-lucide-chevron-right" />
            </span>
            <span
              class="flex-1 min-w-0 text-[15px] truncate text-n-slate-12"
              :class="{ 'font-semibold': isActive(item) }"
            >
              {{ item.label }}
            </span>
            <span
              v-if="countOf(item) > 0"
              class="min-w-5 h-5 px-1.5 rounded-full text-[11px] font-bold leading-5 text-center text-white bg-[#1fa855]"
            >
              {{ countOf(item) }}
            </span>
            <span
              v-if="hasChildren(item)"
              class="i-lucide-chevron-right size-5 shrink-0 text-n-slate-9"
            />
          </button>
        </template>
      </template>

      <template v-if="tiles && accountRows.length">
        <p
          class="px-4 pt-2 pb-1 text-xs font-bold tracking-wide uppercase text-[#00663B] dark:text-n-slate-11"
        >
          {{ t('OUTSIDER_RESPONSIVE.ACCOUNT') }}
        </p>
        <button
          v-for="row in accountRows"
          :key="row.key"
          type="button"
          class="flex items-center w-full gap-3.5 px-4 py-3 text-left border-b border-n-weak active:bg-n-alpha-2"
          @click="row.run()"
        >
          <span
            class="grid shrink-0 size-10 rounded-xl place-content-center bg-[#ecf7ef] text-[#00663B] dark:bg-n-alpha-2 dark:text-n-slate-12"
          >
            <span :class="row.icon" class="size-5" />
          </span>
          <span class="flex-1 min-w-0">
            <span class="block text-[15px] truncate text-n-slate-12">
              {{ row.label }}
            </span>
            <span
              v-if="row.hint"
              class="block text-xs truncate text-n-slate-11"
            >
              {{ row.hint }}
            </span>
          </span>
          <span class="i-lucide-chevron-right size-5 shrink-0 text-n-slate-9" />
        </button>
      </template>
      <div class="h-4" />
    </div>
  </section>
</template>
