<script setup>
// OUTSIDER (Agenda): aba Follow-ups do painel do documento no ERP (orçamento, OS) e a seção do pedido: os follow-ups
// do Mais Prático deste documento ou de todo o processo (a corrente orçamento -> OS -> pedido), só leitura. Registrar
// (com CRM) conclui lá quando a chave "Gravar follow-ups no ERP" está ligada na unidade.
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import { crmState } from '../crm/crmStore';
import FollowupList from './FollowupList.vue';
import { contactLog, followupContext, openContactLog } from './contactLog';

const props = defineProps({
  kind: { type: String, required: true },
  company: { type: String, required: true },
  number: { type: [Number, String], required: true },
  chain: { type: Array, default: () => [] },
  contact: { type: Object, default: null },
});

const { t } = useI18n();

const whole = ref(false);
const loading = ref(false);
const failed = ref(false);
const items = ref([]);
const writeCompanies = ref([]);
let sequence = 0;

const docs = computed(() => {
  const own = [`${props.kind}:${props.company}:${props.number}`];
  if (!whole.value) return own;
  const chain = props.chain
    .filter(node => node.numero && node.kind)
    .map(
      node => `${node.kind}:${node.company || props.company}:${node.numero}`
    );
  return chain.length ? chain : own;
});

const load = async () => {
  sequence += 1;
  const mine = sequence;
  loading.value = true;
  failed.value = false;
  try {
    const { data } = await AgendaAPI.followups({
      docs: docs.value,
      view: 'all',
    });
    if (mine !== sequence) return;
    items.value = data.payload;
    writeCompanies.value = data.write_enabled ? data.write_companies || [] : [];
  } catch {
    if (mine === sequence) failed.value = true;
  } finally {
    if (mine === sequence) loading.value = false;
  }
};

watch(() => [props.kind, props.company, props.number, whole.value], load, {
  immediate: true,
});
watch(() => contactLog.version, load);

const canRegister = computed(() => crmState.access.enabled);
</script>

<template>
  <section class="flex flex-col gap-3">
    <div class="flex items-center justify-between gap-2">
      <span class="text-xs font-medium tracking-wide uppercase text-n-slate-10">
        {{
          whole
            ? t('OUTSIDER_AGENDA.DETAIL.FOLLOWUPS_PROCESS')
            : t('OUTSIDER_AGENDA.DETAIL.FOLLOWUPS_DOC')
        }}
      </span>
      <label
        v-if="chain.length > 1"
        class="flex items-center gap-2 mb-0 text-xs cursor-pointer text-n-slate-11"
      >
        {{ t('OUTSIDER_AGENDA.DETAIL.WHOLE') }}
        <input v-model="whole" type="checkbox" class="size-3.5" />
      </label>
    </div>
    <div v-if="loading" class="flex justify-center py-4">
      <Spinner class="text-n-slate-10" />
    </div>
    <p v-else-if="failed" class="mb-0 text-sm text-n-slate-10">
      {{ t('OUTSIDER_AGENDA.FOLLOWUPS.FAILED') }}
    </p>
    <FollowupList
      v-else
      :items="items"
      :hide-doc="!whole"
      :empty-text="t('OUTSIDER_AGENDA.FOLLOWUPS.EMPTY')"
    >
      <template #actions="{ item }">
        <Button
          v-if="canRegister && item.status === 'ABERTO'"
          xs
          faded
          slate
          icon="i-lucide-notebook-pen"
          :label="t('OUTSIDER_AGENDA.ACTIONS.REGISTER')"
          @click="
            openContactLog(
              followupContext(item, writeCompanies, {
                contact: item.contact || contact,
              })
            )
          "
        />
      </template>
    </FollowupList>
    <p class="mb-0 text-xs text-n-slate-10">
      {{ t('OUTSIDER_AGENDA.FOLLOWUPS.ERP_TAB_HINT') }}
    </p>
  </section>
</template>
