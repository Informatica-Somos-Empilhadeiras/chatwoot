<script setup>
// OUTSIDER: as opções de uma área (ver panelBlocks em ../areas.js). É o miolo do painel ao lado do trilho e também do
// quadro que aparece ao passar o mouse com o painel recolhido. Os títulos em maiúsculas são só separadores; o que abre e
// fecha é uma linha com seta (NavFold).
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import NavLeaf from './NavLeaf.vue';
import NavFold from './NavFold.vue';
import NavChannels from './NavChannels.vue';
import { panelBlocks } from '../areas';

const props = defineProps({
  area: { type: Object, required: true },
  activeItem: { type: Object, default: null },
  countOf: { type: Function, required: true },
  manageChannelsTo: { type: Object, default: null },
});

const emit = defineEmits(['navigate']);

const { t } = useI18n();
const blocks = computed(() => panelBlocks(props.area));
const titleOf = block =>
  block.i18n && block.label ? t(block.label) : block.label;
const statusLabel = status => t(`OUTSIDER_APPS.STATUS.${status.toUpperCase()}`);
</script>

<template>
  <div class="onav-blocks">
    <div
      v-for="block in blocks"
      :key="block.key"
      class="onav-block"
      :data-nav-module="block.module"
    >
      <NavChannels
        v-if="block.kind === 'channels'"
        :group="block.group"
        :active-item="activeItem"
        :count-of="countOf"
        :manage-to="manageChannelsTo"
        @navigate="emit('navigate')"
      />

      <template v-else>
        <h3 v-if="block.label" class="onav-sec">
          <span class="onav-label">{{ titleOf(block) }}</span>
          <span
            v-if="block.status"
            v-tooltip.top="statusLabel(block.status)"
            class="onav-st"
            :class="`is-${block.status}`"
            role="img"
            :aria-label="statusLabel(block.status)"
          />
        </h3>
        <template v-if="block.kind === 'folds'">
          <NavFold
            v-for="fold in block.folds"
            :key="fold.name"
            :fold="fold"
            :active-item="activeItem"
            :count-of="countOf"
            @navigate="emit('navigate')"
          />
        </template>
        <ul v-else class="onav-gl" :data-nav-group="block.group || undefined">
          <NavLeaf
            v-for="{ item, module, icon } in block.rows"
            :key="item.name"
            :item="item"
            :icon="icon"
            :active="item === activeItem"
            :count="countOf(item)"
            :data-nav-module="module || undefined"
            :data-nav-app="block.app ? item.name : undefined"
            @navigate="emit('navigate')"
          />
        </ul>
      </template>
    </div>
  </div>
</template>
