<script setup>
// OUTSIDER (Agenda): faixa "Follow-ups abertos no Mais Prático" na aba Tarefas do negócio: os follow-ups do ERP do
// documento que dá o valor do negócio (orçamento ou OS do ERP), com Ligar e Registrar. Concluir aqui também conclui
// no ERP só com a chave "Gravar follow-ups no ERP" ligada na unidade; desligada, o Registrar grava só no CRM.
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { erpState } from '../erp/erpStore';
import {
  contactLog,
  docLabel,
  followupContext,
  openContactLog,
} from './contactLog';
import { useContactActions } from './contactActions';
import FollowupList from './FollowupList.vue';

const props = defineProps({
  opportunity: { type: Object, required: true },
});

const { t } = useI18n();
const actions = useContactActions();

const KIND = { quote: 'quotes', order: 'orders' };
const items = ref([]);
const writeCompanies = ref([]);
const writeEnabled = ref(false);

const doc = computed(() => {
  const source = props.opportunity.erp_source;
  const kind = KIND[source?.kind];
  return kind && source.number && source.company
    ? { kind, empresa: source.company, numero: source.number }
    : null;
});

const load = async () => {
  items.value = [];
  if (!doc.value || !erpState.enabled) return;
  try {
    const { data } = await AgendaAPI.followups({
      docs: [`${doc.value.kind}:${doc.value.empresa}:${doc.value.numero}`],
      view: 'open',
    });
    items.value = data.payload;
    writeCompanies.value = data.write_companies || [];
    writeEnabled.value = !!data.write_enabled;
  } catch {
    // sem acesso ao ERP ou fora do ar: a faixa some
  }
};

watch(() => [props.opportunity.id, doc.value?.numero], load, {
  immediate: true,
});
watch(() => contactLog.version, load);

const deal = computed(() => ({
  id: props.opportunity.id,
  code: props.opportunity.code,
  title: props.opportunity.title,
}));
const contact = computed(() => props.opportunity.contact || null);
const context = row =>
  followupContext(row, writeEnabled.value ? writeCompanies.value : [], {
    contact: row.contact || contact.value,
    opportunity: deal.value,
  });
</script>

<template>
  <section v-if="items.length" class="flex flex-col gap-2">
    <span class="flex items-center gap-2 text-sm text-n-slate-12">
      <span
        class="px-1.5 py-0.5 text-[11px] font-medium rounded bg-n-amber-3 text-n-amber-11"
      >
        {{ t('OUTSIDER_AGENDA.SOURCE.ERP') }}
      </span>
      {{ t('OUTSIDER_AGENDA.DEAL.TITLE') }}
      <span class="text-xs text-n-slate-10">
        · {{ docLabel(t, doc.kind, doc.numero) }}
      </span>
    </span>
    <div
      class="px-3 py-3 rounded-xl bg-n-amber-2 outline outline-1 -outline-offset-1 outline-n-amber-6"
    >
      <FollowupList :items="items" hide-doc>
        <template #actions="{ item }">
          <div class="flex items-center gap-1.5 shrink-0">
            <Button
              v-if="(item.contact || contact)?.phone_number"
              xs
              faded
              teal
              icon="i-lucide-phone-outgoing"
              :label="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
              @click="
                actions.call(
                  (item.contact || contact).phone_number,
                  context(item)
                )
              "
            />
            <Button
              xs
              faded
              slate
              icon="i-lucide-notebook-pen"
              :label="t('OUTSIDER_AGENDA.ACTIONS.REGISTER')"
              @click="openContactLog(context(item))"
            />
          </div>
        </template>
      </FollowupList>
    </div>
    <p class="flex items-start gap-1.5 mb-0 text-xs text-n-slate-10">
      <Icon icon="i-lucide-info" class="mt-0.5 size-3 shrink-0" />
      {{
        writeEnabled && writeCompanies.includes(doc.empresa)
          ? t('OUTSIDER_AGENDA.DEAL.HINT_ON')
          : t('OUTSIDER_AGENDA.DEAL.HINT_OFF')
      }}
    </p>
  </section>
</template>
