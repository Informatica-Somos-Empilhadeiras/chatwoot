<script setup>
// OUTSIDER (consultores): negócio ganho ou perdido com orçamento do ERP dando o valor (askErpFollowup em erpFollowup.js).
// Confere o orçamento no ERP e oferece, tudo opcional:
// - ganho: não mexer (vai virar pedido no Mais Prático), marcar FECHADO ou converter em OS (ErpQuoteConvertDialog);
// - perdido: não mexer, marcar PERDIDO (padrão) ou CANCELADO.
// A gravação é a mesma do painel do ERP (Outsider::Erp::QuoteCanceller), que confere tudo de novo antes de gravar.
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ErpAPI from 'dashboard/api/outsider/erp';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ErpQuoteConvertDialog from '../../erp/orders/ErpQuoteConvertDialog.vue';
import { isNegotiation } from '../../erp/orders/orderHelpers';
import { companyName, erpErrorMessage } from '../../erp/erpStore';
import { erpFollowup, erpFollowupActions } from '../erpFollowup';

const { t, te } = useI18n();

const dialogRef = ref(null);
const convertRef = ref(null);
const request = ref(null);
const detail = ref(null);
const loading = ref(false);
const checkFailed = ref(false);
const saving = ref(false);
const choice = ref('keep');

// gravação no ERP por opção
const STATUS_FOR = { close: 'FECHADO', lost: 'PERDIDO', cancel: 'CANCELADO' };
const ICONS = {
  keep: 'i-lucide-circle-slash',
  close: 'i-lucide-lock',
  convert: 'i-lucide-wrench',
  lost: 'i-lucide-thumbs-down',
  cancel: 'i-lucide-ban',
};

const won = computed(() => request.value?.status === 'won');
const header = computed(() => detail.value?.header || {});
const erpStatus = computed(() =>
  String(header.value.status || '')
    .trim()
    .toUpperCase()
);
// já virou OS ou pedido no ERP
const linked = computed(
  () =>
    Number(header.value.os) > 0 ||
    (detail.value?.chain || []).some(node =>
      ['orders', 'sales'].includes(node.kind)
    )
);
// sem o que fazer no ERP: já saiu de NEGOCIAÇÃO ou já virou OS/pedido
const settled = computed(
  () =>
    !!detail.value &&
    (linked.value || (erpStatus.value && !isNegotiation(erpStatus.value)))
);

const options = computed(() => {
  if (!request.value || settled.value) return [];
  const actions = erpFollowupActions(
    request.value.status,
    request.value.company
  );
  return ['keep', ...actions].map(key => ({
    key,
    icon: ICONS[key],
    label: t(`OUTSIDER_CRM.ERP_CLOSE.${key.toUpperCase()}`),
    hint: t(
      key === 'keep'
        ? `OUTSIDER_CRM.ERP_CLOSE.KEEP_${won.value ? 'WON' : 'LOST'}_HINT`
        : `OUTSIDER_CRM.ERP_CLOSE.${key.toUpperCase()}_HINT`
    ),
  }));
});

const confirmLabel = computed(() =>
  choice.value === 'keep' || settled.value
    ? t('OUTSIDER_CRM.ERP_CLOSE.FINISH')
    : t(`OUTSIDER_CRM.ERP_CLOSE.APPLY_${choice.value.toUpperCase()}`)
);

const load = async () => {
  const { company, number } = request.value;
  loading.value = true;
  checkFailed.value = false;
  try {
    const { data } = await ErpAPI.record('quotes', company, number);
    detail.value = data;
  } catch {
    // sem acesso à aba Orçamentos ou ERP fora do ar: as opções ficam, o servidor confere antes de gravar
    checkFailed.value = true;
  } finally {
    loading.value = false;
  }
};

watch(
  () => erpFollowup.request,
  value => {
    if (!value) return;
    request.value = value;
    erpFollowup.request = null;
    detail.value = null;
    saving.value = false;
    // perdido: PERDIDO já marcado (o mais comum); ganho: não mexer (pode virar pedido no Mais Prático)
    choice.value =
      value.status === 'lost' &&
      erpFollowupActions('lost', value.company).length
        ? 'lost'
        : 'keep';
    dialogRef.value?.open();
    load();
  }
);

const errorText = error => {
  const reason = error?.response?.data?.reason;
  const key = `OUTSIDER_ERP.RECORDS.CANCEL_QUOTE.ERRORS.${String(reason || '').toUpperCase()}`;
  return reason && te(key) ? t(key) : erpErrorMessage(t, error);
};

const openConvert = () => {
  const { company, number, contactId, conversationId } = request.value;
  dialogRef.value?.close();
  convertRef.value?.open({
    company,
    number,
    customerCode: header.value.cliente_codigo || null,
    customerName: detail.value?.cliente?.nome || '',
    contactId,
    conversationId,
  });
};

const confirm = async () => {
  if (saving.value) return;
  if (choice.value === 'keep' || settled.value) {
    dialogRef.value?.close();
    return;
  }
  if (choice.value === 'convert') {
    openConvert();
    return;
  }
  const { company, number } = request.value;
  const status = STATUS_FOR[choice.value];
  saving.value = true;
  try {
    await ErpAPI.cancelQuote(company, number, status);
    useAlert(t('OUTSIDER_CRM.ERP_CLOSE.DONE', { number, status }));
    dialogRef.value?.close();
  } catch (error) {
    useAlert(errorText(error));
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="
      request
        ? t(`OUTSIDER_CRM.ERP_CLOSE.TITLE_${won ? 'WON' : 'LOST'}`, {
            number: request.number,
          })
        : ''
    "
    :description="
      request
        ? t('OUTSIDER_CRM.ERP_CLOSE.DESCRIPTION', {
            number: request.number,
            unit: companyName(request.company),
          })
        : ''
    "
    :cancel-button-label="t('OUTSIDER_CRM.ERP_CLOSE.LATER')"
    :show-cancel-button="!settled"
    :confirm-button-label="confirmLabel"
    :disable-confirm-button="loading"
    :is-loading="saving"
    @confirm="confirm"
  >
    <div v-if="request" class="flex flex-col gap-3">
      <p
        v-if="request.title"
        class="flex items-center gap-1.5 text-sm text-n-slate-11"
      >
        <Icon
          :icon="won ? 'i-lucide-trophy' : 'i-lucide-thumbs-down'"
          class="size-4 shrink-0"
          :class="won ? 'text-n-teal-11' : 'text-n-ruby-11'"
        />
        <span class="truncate">{{ request.title }}</span>
      </p>

      <div
        v-if="loading"
        class="flex items-center gap-2 text-sm text-n-slate-11"
      >
        <Spinner class="size-4" />
        {{ t('OUTSIDER_CRM.ERP_CLOSE.CHECKING') }}
      </div>

      <p
        v-else-if="settled"
        class="flex items-start gap-2 rounded-lg bg-n-alpha-2 px-3 py-2 text-sm text-n-slate-12"
      >
        <Icon icon="i-lucide-info" class="mt-0.5 size-4 shrink-0" />
        {{
          linked
            ? t('OUTSIDER_CRM.ERP_CLOSE.LINKED')
            : t('OUTSIDER_CRM.ERP_CLOSE.ALREADY', { status: erpStatus })
        }}
      </p>

      <template v-else>
        <p
          v-if="checkFailed"
          class="flex items-start gap-2 rounded-lg bg-n-amber-3 px-3 py-2 text-xs text-n-amber-12"
        >
          <Icon icon="i-lucide-triangle-alert" class="mt-0.5 size-4 shrink-0" />
          {{ t('OUTSIDER_CRM.ERP_CLOSE.NOT_CHECKED') }}
        </p>
        <div role="radiogroup" class="flex flex-col gap-2">
          <button
            v-for="option in options"
            :key="option.key"
            type="button"
            role="radio"
            :aria-checked="choice === option.key"
            class="flex items-start gap-3 rounded-xl border px-3 py-2.5 text-left transition-colors"
            :class="
              choice === option.key
                ? 'border-n-brand bg-n-brand/5'
                : 'border-n-weak hover:bg-n-alpha-1'
            "
            @click="choice = option.key"
          >
            <span
              class="mt-0.5 flex size-4 shrink-0 items-center justify-center rounded-full border"
              :class="
                choice === option.key ? 'border-n-brand' : 'border-n-slate-8'
              "
            >
              <span
                v-if="choice === option.key"
                class="size-2 rounded-full bg-n-brand"
              />
            </span>
            <span class="flex min-w-0 flex-col gap-0.5">
              <span
                class="flex items-center gap-1.5 text-sm font-medium text-n-slate-12"
              >
                <Icon :icon="option.icon" class="size-4 text-n-slate-11" />
                {{ option.label }}
              </span>
              <span class="text-xs text-n-slate-11">{{ option.hint }}</span>
            </span>
          </button>
        </div>
      </template>

      <p class="text-xs text-n-slate-10">
        {{ t('OUTSIDER_CRM.ERP_CLOSE.SYNC_NOTE') }}
      </p>
    </div>
  </Dialog>
  <ErpQuoteConvertDialog ref="convertRef" />
</template>
