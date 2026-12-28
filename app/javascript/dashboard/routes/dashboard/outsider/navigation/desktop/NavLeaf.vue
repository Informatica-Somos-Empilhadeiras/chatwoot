<script setup>
// OUTSIDER: uma opção do painel (ou do quadro ao lado do trilho): ícone, nome e as não lidas/pendentes que o
// Chatwoot já calcula. "tree": dentro de um grupo que abre e fecha, só com os ícones desenhados (a cor da etiqueta).
import { computed } from 'vue';
import Icon from 'next/icon/Icon.vue';
import { shortCount } from './navCounts';

const props = defineProps({
  item: { type: Object, required: true },
  active: { type: Boolean, default: false },
  count: { type: Number, default: 0 },
  tree: { type: Boolean, default: false },
  // ícone no lugar do que veio do Chatwoot
  icon: { type: String, default: '' },
});

const emit = defineEmits(['navigate']);

const showIcon = computed(
  () =>
    !!props.item.icon && (!props.tree || typeof props.item.icon !== 'string')
);
</script>

<template>
  <li class="onav-li">
    <RouterLink
      :to="item.to"
      :title="item.label"
      class="onav-leaf"
      :class="{ on: active, 'onav-leaf--tree': tree }"
      :aria-current="active ? 'page' : undefined"
      @click="emit('navigate')"
    >
      <span v-if="showIcon" class="onav-ico">
        <Icon :icon="icon || item.icon" />
      </span>
      <span class="onav-label">{{ item.label }}</span>
      <span v-if="count" class="onav-n">{{ shortCount(count) }}</span>
    </RouterLink>
  </li>
</template>
