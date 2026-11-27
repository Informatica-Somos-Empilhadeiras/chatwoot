<script setup>
// OUTSIDER: a legenda das cores dos itens (itemColors.js), com quantos itens têm cada cor; a cor sem nenhum item fica
// apagada, mas continua na legenda, como no Mais Prático
import { useI18n } from 'vue-i18n';
import { KINDS } from './itemColors';

defineProps({
  // [{ key, count }]
  entries: { type: Array, required: true },
});

const { t } = useI18n();
</script>

<template>
  <div
    class="flex flex-wrap items-center gap-x-3 gap-y-1.5 text-xs text-n-slate-11"
    data-erp-item-legend
  >
    <span class="font-medium text-n-slate-10">
      {{ t('OUTSIDER_ERP.ITEM_COLORS.TITLE') }}
    </span>
    <span
      v-for="entry in entries"
      :key="entry.key"
      class="inline-flex items-center gap-1.5"
      :class="{ 'opacity-50': !entry.count }"
      :data-erp-legend="entry.key"
    >
      <span
        class="rounded size-3.5 outline outline-1 -outline-offset-1"
        :class="KINDS[entry.key].swatch"
      />
      {{ t(`OUTSIDER_ERP.ITEM_COLORS.${entry.key}`) }}
      <b v-if="entry.count" class="font-semibold text-n-slate-12">
        {{ entry.count }}
      </b>
    </span>
  </div>
</template>
