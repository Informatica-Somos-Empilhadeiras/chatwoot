<script setup>
// OUTSIDER: "Editar itens" da OS já gravada (aba Itens do painel): a mesma tabela de peças e serviços da Nova OS
// (ErpBudgetItems, sem desconto), começando com os itens que a OS tem. "Salvar no ERP" manda a lista inteira e o servidor
// (Outsider::Erp::Orders::ItemsEditor) grava só a diferença; "Descartar alterações" volta como estava.
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ErpAPI from 'dashboard/api/outsider/erp';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ErpBudgetItems from '../budgets/ErpBudgetItems.vue';
import { parseNumber } from '../budgets/budgetHelpers';
import { erpErrorMessage } from '../erpStore';

const props = defineProps({
  items: { type: Array, default: () => [] },
  company: { type: String, required: true },
  number: { type: Number, required: true },
});

const emit = defineEmits(['saved', 'cancel']);

const { t, te } = useI18n();

const fromRecord = () =>
  props.items.map(item => ({
    item: item.item,
    codigo: item.codigo,
    descricao: item.descricao,
    unidade: item.unidade,
    tipo: item.servico ? 1 : 0,
    quantidade: item.quantidade,
    preco: item.unitario,
    estoque: item.estoque,
    minimo: item.minimo,
  }));

const list = ref(fromRecord());
const saving = ref(false);

const plain = rows =>
  rows.map(item => ({
    item: item.item || null,
    codigo: item.codigo,
    quantidade: parseNumber(item.quantidade, 1),
    preco: parseNumber(item.preco),
  }));
const original = JSON.stringify(plain(fromRecord()));
const dirty = computed(() => JSON.stringify(plain(list.value)) !== original);

const reasonText = error => {
  const reason = error?.response?.data?.reason;
  const key = `OUTSIDER_ERP.STEPS.ITEMS_EDIT.ERRORS.${String(reason || '').toUpperCase()}`;
  return reason && te(key) ? t(key) : erpErrorMessage(t, error);
};

const save = async () => {
  saving.value = true;
  try {
    const { data } = await ErpAPI.updateOrderItems(
      props.company,
      props.number,
      plain(list.value)
    );
    useAlert(t('OUTSIDER_ERP.STEPS.ITEMS_EDIT.SAVED', data));
    emit('saved');
  } catch (error) {
    useAlert(reasonText(error));
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <section class="flex flex-col gap-3" data-erp-order-items-editor>
    <p
      class="flex items-start gap-2 p-3 mb-0 text-xs rounded-lg bg-n-alpha-2 text-n-slate-11"
    >
      <Icon icon="i-lucide-info" class="size-4 shrink-0 mt-px" />
      {{ t('OUTSIDER_ERP.STEPS.ITEMS_EDIT.NOTE') }}
    </p>
    <ErpBudgetItems v-model="list" :company="company" :discount="false" />
    <div class="flex flex-wrap items-center justify-end gap-2">
      <Button
        size="sm"
        variant="faded"
        color="slate"
        :label="t('OUTSIDER_ERP.STEPS.DISCARD')"
        :disabled="saving"
        @click="emit('cancel')"
      />
      <Button
        size="sm"
        icon="i-lucide-check"
        :label="t('OUTSIDER_ERP.STEPS.SAVE_ERP')"
        :disabled="!dirty || !list.length"
        :is-loading="saving"
        data-erp-order-items-save
        @click="save"
      />
    </div>
  </section>
</template>
