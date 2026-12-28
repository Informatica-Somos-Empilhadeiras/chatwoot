<script setup>
// OUTSIDER: um grupo do painel que abre e fecha (Pastas, Times, Etiquetas, Relatórios...). O título é uma linha igual às
// opções, com a seta; aberto, as opções ficam penduradas nele. Listas longas mostram as primeiras e "Ver todos".
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'next/icon/Icon.vue';
import NavLeaf from './NavLeaf.vue';
import { navState, isShowingAll, toggleShowAll } from './navState';
import { shortCount } from './navCounts';

const props = defineProps({
  fold: { type: Object, required: true },
  activeItem: { type: Object, default: null },
  countOf: { type: Function, required: true },
});

const emit = defineEmits(['navigate']);

const LIMIT = 8;
const { t } = useI18n();

const hasActive = computed(() => props.fold.items.includes(props.activeItem));
// a escolha da pessoa vale; sem escolha, o grupo da tela atual começa aberto
const opened = computed(
  () => navState.groups[props.fold.name] ?? hasActive.value
);
const toggle = () => {
  navState.groups[props.fold.name] = !opened.value;
};
const count = computed(() =>
  props.fold.items.reduce((sum, item) => sum + props.countOf(item), 0)
);

const long = computed(() => props.fold.items.length > LIMIT + 1);
const showAll = computed(() => isShowingAll(props.fold.name));
const shown = computed(() => {
  const { items } = props.fold;
  if (showAll.value || !long.value) return items;
  const first = items.slice(0, LIMIT);
  // o ativo sempre aparece, mesmo depois do limite
  if (hasActive.value && !first.includes(props.activeItem))
    first.push(props.activeItem);
  return first;
});
</script>

<template>
  <section
    class="min-w-0"
    :data-nav-group="fold.name"
    :data-nav-module="fold.module"
  >
    <button
      type="button"
      class="onav-gh"
      :class="{ 'has-on': hasActive && !opened }"
      :aria-expanded="opened"
      @click="toggle"
    >
      <span v-if="fold.icon" class="onav-ico"><Icon :icon="fold.icon" /></span>
      <span class="onav-label">{{ fold.label }}</span>
      <span v-if="!opened && count" class="onav-n">{{
        shortCount(count)
      }}</span>
      <span
        class="onav-chev"
        :class="
          opened ? 'i-lucide-chevron-down' : 'i-lucide-chevron-right is-closed'
        "
      />
    </button>
    <ul v-if="opened" class="onav-gl onav-gl--tree">
      <NavLeaf
        v-for="item in shown"
        :key="item.name"
        :item="item"
        :active="item === activeItem"
        :count="countOf(item)"
        tree
        @navigate="emit('navigate')"
      />
      <li v-if="long" class="onav-li">
        <button
          type="button"
          class="onav-more"
          @click="toggleShowAll(fold.name)"
        >
          {{
            showAll
              ? t('OUTSIDER_NAV.SHOW_LESS')
              : t('OUTSIDER_NAV.SHOW_ALL', { count: fold.items.length })
          }}
        </button>
      </li>
    </ul>
  </section>
</template>
