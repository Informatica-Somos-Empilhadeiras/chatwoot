<script setup>
// OUTSIDER: peças e serviços do orçamento. Quantidade, valor e desconto (%) se editam direto na linha; a busca de produto
// (ErpProductSearch) fica fixa no topo, acima da tabela, e não desce conforme a lista cresce. Item com foto tem o
// botão "Fotos (n)", que abre o carrossel (ErpPhotoViewer) como na busca. discount: false (OS feita no chat) tira a coluna
// de desconto: na OS o desconto fica para o escritório, como no app. Cada linha pinta pela situação do estoque, com a
// legenda acima da tabela (itemColors.js): o disponível vem da lista da unidade já carregada para a busca (catalogCache).
import { ref, computed, watch, inject } from 'vue';
import { useI18n } from 'vue-i18n';
import ErpAPI from 'dashboard/api/outsider/erp';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ErpProductSearch from './ErpProductSearch.vue';
import ErpPhotoViewer from '../products/ErpPhotoViewer.vue';
import ErpPhotoThumb from '../products/ErpPhotoThumb.vue';
import ErpItemLegend from './ErpItemLegend.vue';
import { loadCatalog } from './catalogCache';
import {
  KINDS,
  BELOW_MIN_CELL,
  stockKind,
  belowMin,
  legendCounts,
} from './itemColors';
import { erpState } from '../erpStore';
import {
  formatNumber,
  formatQty,
  lineTotal,
  parseNumber,
} from './budgetHelpers';

const props = defineProps({
  company: { type: String, required: true },
  readOnly: { type: Boolean, default: false },
  // desconto livre até este % (acima, a linha fica em vermelho e o orçamento pede liberação); null = sem limite
  discountMax: { type: Number, default: null },
  discount: { type: Boolean, default: true },
});

const items = defineModel({ type: Array, default: () => [] });

const { t } = useI18n();
const searchRef = ref(null);
const viewerRef = ref(null);
const photoTarget = inject('erpPhotoTarget', null);
// { código: quantas fotos } dos itens; só pergunta pelos códigos que ainda não sabe
const photoCounts = ref({});

const codes = computed(() => [
  ...new Set(items.value.map(item => Number(item.codigo)).filter(Boolean)),
]);

watch(
  [codes, () => props.company, () => erpState.productPhotos],
  async ([list, company, enabled], [, oldCompany] = []) => {
    if (!enabled || !company) return;
    if (company !== oldCompany) photoCounts.value = {};
    const missing = list.filter(code => !(code in photoCounts.value));
    if (!missing.length) return;
    try {
      const { data } = await ErpAPI.productPhotoCounts(company, missing);
      photoCounts.value = { ...photoCounts.value, ...data.counts };
    } catch {
      // sem a contagem (Nextcloud fora), o item fica sem o botão
    }
  },
  { immediate: true }
);

// o disponível de cada código na unidade, da lista guardada (sem ir ao ERP); sem a lista, o que o item trouxe
const stockByCode = ref(new Map());
watch(
  () => props.company,
  async company => {
    stockByCode.value = new Map();
    if (!company) return;
    try {
      const catalog = await loadCatalog(company);
      if (company !== props.company) return;
      stockByCode.value = new Map(
        catalog.products.map(product => [product.codigo, product.estoque])
      );
    } catch {
      // sem a lista, as linhas ficam sem cor de estoque
    }
  },
  { immediate: true }
);
const kindOf = item => {
  const code = Number(item.codigo);
  return stockKind(
    item,
    stockByCode.value.has(code) ? stockByCode.value.get(code) : item.estoque
  );
};
const lowPrice = item => belowMin(item, parseNumber(item.preco));
const legend = computed(() => {
  const kinds = items.value.map(kindOf);
  const keys = ['IN_STOCK', 'PARTIAL', 'NO_STOCK'];
  if (items.value.some(item => Number(item.minimo) > 0)) {
    keys.push('BELOW_MIN');
    items.value.forEach(item => lowPrice(item) && kinds.push('BELOW_MIN'));
  }
  return legendCounts(keys, kinds);
});

const openPhotos = item =>
  viewerRef.value?.open({
    company: props.company,
    code: Number(item.codigo),
    title: item.descricao,
    target: photoTarget?.value,
  });

const add = item => {
  items.value = [...items.value, item];
};

const remove = index => {
  items.value = items.value.filter((_, position) => position !== index);
};

const update = (index, field, value) => {
  items.value = items.value.map((item, position) =>
    position === index ? { ...item, [field]: value } : item
  );
};

// ao sair do campo, o número volta formatado (1.234,56); vazio volta ao mínimo
const normalize = (index, field) => {
  const item = items.value[index];
  const fallback = field === 'quantidade' ? 1 : 0;
  const number = parseNumber(item[field], fallback);
  update(index, field, field === 'quantidade' && number <= 0 ? 1 : number);
};

const overLimit = item =>
  props.discountMax !== null && parseNumber(item.desconto) > props.discountMax;

const shown = (item, field) => {
  const value = item[field];
  if (typeof value !== 'number') return value;
  if (field === 'quantidade') return formatQty(value);
  return field === 'preco'
    ? formatNumber(value)
    : formatNumber(value, value % 1 ? 2 : 0);
};

const INPUT =
  '!mb-0 h-8 px-2 text-sm text-right rounded-lg reset-base bg-n-solid-1 text-n-slate-12 outline outline-1 -outline-offset-1 outline-n-slate-6 focus:outline-n-brand disabled:opacity-70';
const ROW = computed(() =>
  props.discount
    ? 'flex flex-wrap items-center gap-2 sm:grid sm:grid-cols-[2.5rem_3.5rem_minmax(0,1fr)_4.5rem_6.5rem_4.5rem_6rem_1.75rem] sm:gap-3'
    : 'flex flex-wrap items-center gap-2 sm:grid sm:grid-cols-[2.5rem_3.5rem_minmax(0,1fr)_4.5rem_6.5rem_6rem_1.75rem] sm:gap-3'
);

defineExpose({ focusSearch: () => searchRef.value?.focus() });
</script>

<template>
  <div class="flex flex-col gap-2">
    <!-- OUTSIDER: a busca fica fixa no topo enquanto a lista de itens cresce -->
    <div
      v-if="!readOnly"
      class="sticky z-20 pt-4 pb-2 -top-4 sm:pt-5 sm:-top-5 -mt-3 bg-n-solid-1"
      data-erp-product-search-bar
    >
      <ErpProductSearch ref="searchRef" :company="props.company" @add="add" />
    </div>
    <ErpItemLegend v-if="items.length" :entries="legend" class="px-1" />
    <div
      v-if="items.length"
      :class="ROW"
      class="hidden px-1 pb-1 text-[11px] font-medium tracking-wide uppercase border-b sm:grid text-n-slate-10 border-n-weak"
    >
      <span />
      <span>{{ t('OUTSIDER_ERP.BUDGET.ITEMS.CODE') }}</span>
      <span>{{ t('OUTSIDER_ERP.BUDGET.ITEMS.DESCRIPTION') }}</span>
      <span class="text-right">{{ t('OUTSIDER_ERP.BUDGET.ITEMS.QTY') }}</span>
      <span class="text-right">{{ t('OUTSIDER_ERP.BUDGET.ITEMS.PRICE') }}</span>
      <span v-if="discount" class="text-right">{{
        t('OUTSIDER_ERP.BUDGET.ITEMS.DISCOUNT')
      }}</span>
      <span class="text-right">{{ t('OUTSIDER_ERP.BUDGET.ITEMS.TOTAL') }}</span>
      <span />
    </div>

    <div
      v-for="(item, index) in items"
      :key="`${item.codigo}-${index}`"
      :class="[ROW, KINDS[kindOf(item)]?.row]"
      class="px-1 py-1.5 border-b rounded-md border-n-weak last:border-b-0"
      :title="
        kindOf(item) ? t(`OUTSIDER_ERP.ITEM_COLORS.${kindOf(item)}`) : undefined
      "
      :data-erp-item-color="kindOf(item) || ''"
    >
      <ErpPhotoThumb
        v-if="photoCounts[Number(item.codigo)]"
        :company="company"
        :code="Number(item.codigo)"
        :count="photoCounts[Number(item.codigo)]"
        size="size-10"
        @open="openPhotos(item)"
      />
      <span
        v-else
        class="items-center justify-center hidden rounded-lg sm:flex size-10 bg-n-alpha-2 text-n-slate-11"
      >
        <Icon
          :icon="
            Number(item.tipo) === 1 ? 'i-lucide-wrench' : 'i-lucide-package'
          "
          class="size-4"
        />
      </span>
      <span class="text-sm tabular-nums text-n-slate-11">{{
        item.codigo
      }}</span>
      <span
        class="flex items-center flex-1 min-w-[10rem] gap-2 text-sm text-n-slate-12"
      >
        <span class="truncate" :title="item.descricao">{{
          item.descricao
        }}</span>
        <span
          v-if="Number(item.tipo) === 1"
          class="px-1.5 text-[11px] font-medium rounded shrink-0 bg-n-blue-3 text-n-blue-11"
        >
          {{ t('OUTSIDER_ERP.BUDGET.ITEMS.SERVICE') }}
        </span>
        <button
          v-if="photoCounts[Number(item.codigo)]"
          type="button"
          class="inline-flex items-center gap-1 h-6 px-2 text-xs font-medium rounded-md shrink-0 bg-n-teal-9 text-white hover:bg-n-teal-10"
          @click="openPhotos(item)"
        >
          <Icon icon="i-lucide-images" class="size-3.5" />
          {{
            t('OUTSIDER_ERP.PRODUCTS.PHOTOS.BUTTON_COUNT', {
              count: photoCounts[Number(item.codigo)],
            })
          }}
        </button>
      </span>
      <input
        :value="shown(item, 'quantidade')"
        inputmode="decimal"
        :aria-label="t('OUTSIDER_ERP.BUDGET.ITEMS.QTY')"
        :disabled="readOnly"
        :class="INPUT"
        class="w-16 sm:w-full"
        @input="update(index, 'quantidade', $event.target.value)"
        @blur="normalize(index, 'quantidade')"
      />
      <input
        :value="shown(item, 'preco')"
        inputmode="decimal"
        :aria-label="t('OUTSIDER_ERP.BUDGET.ITEMS.PRICE')"
        :title="
          lowPrice(item) ? t('OUTSIDER_ERP.ITEM_COLORS.BELOW_MIN') : undefined
        "
        :disabled="readOnly"
        :class="[INPUT, lowPrice(item) && BELOW_MIN_CELL]"
        class="w-28 sm:w-full"
        @input="update(index, 'preco', $event.target.value)"
        @blur="normalize(index, 'preco')"
      />
      <input
        v-if="discount"
        :value="shown(item, 'desconto')"
        inputmode="decimal"
        :aria-label="t('OUTSIDER_ERP.BUDGET.ITEMS.DISCOUNT')"
        :title="
          overLimit(item)
            ? t('OUTSIDER_ERP.BUDGET.DISCOUNT.LINE_OVER', { max: discountMax })
            : undefined
        "
        :disabled="readOnly"
        :class="[INPUT, overLimit(item) && '!outline-n-ruby-9 text-n-ruby-11']"
        class="w-16 sm:w-full"
        @input="update(index, 'desconto', $event.target.value)"
        @blur="normalize(index, 'desconto')"
      />
      <strong
        class="ml-auto text-sm text-right tabular-nums sm:ml-0 text-n-slate-12"
      >
        {{ formatNumber(lineTotal(item)) }}
      </strong>
      <button
        v-if="!readOnly"
        type="button"
        class="flex items-center justify-center !p-0 rounded-md size-7 text-n-slate-10 hover:text-n-ruby-11 hover:bg-n-alpha-2"
        :aria-label="t('OUTSIDER_ERP.BUDGET.ITEMS.REMOVE')"
        @click="remove(index)"
      >
        <Icon icon="i-lucide-trash-2" class="size-4" />
      </button>
      <span v-else />
    </div>

    <p v-if="!items.length && readOnly" class="mb-0 text-sm text-n-slate-10">
      {{ t('OUTSIDER_ERP.BUDGET.ITEMS.EMPTY') }}
    </p>
    <ErpPhotoViewer ref="viewerRef" />
  </div>
</template>
