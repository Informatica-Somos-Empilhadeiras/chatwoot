<script setup>
// OUTSIDER (Contatos): o cartão curto da empresa (cliente do ERP ligado à pessoa) na página da pessoa e no painel do
// contato no chat: nome, código e cidade, última compra, quanto comprou em 12 meses e o botão "Ver empresa" (que volta
// para a pessoa pelo "Voltar para"). O cadastro vem do ERP na hora (brief=1); se o ERP não responder, fica o nome.
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import Button from 'dashboard/components-next/button/Button.vue';
import { companyName, formatDate } from '../../erp/erpStore';
import { formatMoneyShort } from '../../crm/helpers';
import { useContactActions } from '../../agenda/contactActions';
import { initials } from './initials';

const props = defineProps({
  link: { type: Object, required: true },
  // a pessoa de onde se veio (Voltar para <pessoa> na empresa)
  from: { type: Object, default: null },
});

const { t } = useI18n();
const actions = useContactActions();

const data = ref(null);
const failed = ref(false);

const client = computed(() => data.value?.cliente || {});
const name = computed(
  () => client.value.fantasia || client.value.nome || props.link.nome || ''
);
const line = computed(() =>
  [
    t('OUTSIDER_AGENDA.COMPANY.ERP_CODE', { code: props.link.codigo }),
    [client.value.cidade, client.value.uf].filter(Boolean).join('/'),
    companyName(props.link.empresa),
  ]
    .filter(Boolean)
    .join(' · ')
);
const purchases = computed(() => data.value?.compras || null);

const load = async () => {
  data.value = null;
  failed.value = false;
  try {
    const response = await AgendaAPI.company(
      props.link.empresa,
      props.link.codigo,
      { brief: 1 }
    );
    data.value = response.data;
  } catch {
    failed.value = true;
  }
};

watch(() => [props.link.empresa, props.link.codigo], load, {
  immediate: true,
});
</script>

<template>
  <div
    class="flex flex-col gap-3 p-3 rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
  >
    <div class="flex items-center gap-3 min-w-0">
      <span
        class="inline-flex items-center justify-center text-sm font-medium rounded-lg size-10 shrink-0 bg-n-teal-3 text-n-teal-11"
      >
        {{ initials(name) }}
      </span>
      <div class="flex flex-col min-w-0">
        <span class="text-sm font-medium truncate text-n-slate-12">
          {{ name }}
        </span>
        <span class="text-xs truncate text-n-slate-11">{{ line }}</span>
      </div>
    </div>
    <div
      v-if="purchases"
      class="grid grid-cols-3 gap-2 text-xs text-n-slate-11"
    >
      <span class="flex flex-col">
        {{ t('OUTSIDER_AGENDA.COMPANY.LAST_PURCHASE') }}
        <strong class="text-sm font-medium text-n-slate-12">
          {{ purchases.ultima ? formatDate(purchases.ultima) : '—' }}
        </strong>
      </span>
      <span class="flex flex-col">
        {{ t('OUTSIDER_AGENDA.COMPANY.MONTHS_12') }}
        <strong class="text-sm font-medium text-n-slate-12">
          {{ formatMoneyShort(Math.round((purchases.total_12m || 0) * 100)) }}
        </strong>
      </span>
      <span class="flex flex-col">
        {{ t('OUTSIDER_AGENDA.COMPANY.PEOPLE') }}
        <strong class="text-sm font-medium text-n-slate-12">
          {{ data.pessoas ?? '—' }}
        </strong>
      </span>
    </div>
    <span v-else-if="failed" class="text-xs text-n-amber-11">
      {{ t('OUTSIDER_AGENDA.ERP_DOWN') }}
    </span>
    <router-link
      v-slot="{ navigate }"
      :to="actions.companyRoute(link.empresa, link.codigo, from)"
      custom
    >
      <Button
        sm
        teal
        faded
        icon="i-lucide-arrow-right"
        trailing-icon
        justify="center"
        class="w-full"
        :label="t('OUTSIDER_AGENDA.ACTIONS.SEE_COMPANY')"
        @click="navigate"
      />
    </router-link>
  </div>
</template>
