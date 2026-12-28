<script setup>
// OUTSIDER (conta Técnico): o quadro "O técnico pode / não pode" que aparece ao cadastrar um técnico, em Configurações >
// Agentes e em Perfis de acesso > Pessoas.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { formatPhone } from '../voice/format';

const props = defineProps({
  numbers: { type: Array, default: () => [] },
});

const CAN = ['EXTENSIONS', 'RECEIVE', 'TEAMS'];
const CANNOT = ['OUTSIDE', 'CONVERSATIONS', 'CRM'];

const { t } = useI18n();

// com uma linha só, o quadro diz qual é
const onlyNumber = computed(() =>
  props.numbers.length === 1 ? formatPhone(props.numbers[0].number) : ''
);
const cannotText = key =>
  key === 'OUTSIDE' && onlyNumber.value
    ? t('OUTSIDER_ACCESS.TECHNICIAN_RULES.OUTSIDE_NUMBER', {
        number: onlyNumber.value,
      })
    : t(`OUTSIDER_ACCESS.TECHNICIAN_RULES.${key}`);
</script>

<template>
  <div
    class="grid w-full gap-4 p-4 text-sm rounded-xl sm:grid-cols-2 bg-n-alpha-2"
    data-testid="outsider-technician-rules"
  >
    <div>
      <p class="mb-2 font-semibold text-n-slate-12">
        {{ t('OUTSIDER_ACCESS.TECHNICIAN_RULES.CAN') }}
      </p>
      <p
        v-for="key in CAN"
        :key="key"
        class="flex items-start gap-2 mb-1.5 text-n-teal-11"
      >
        <span class="mt-0.5 i-lucide-check size-4 shrink-0" />
        {{ t(`OUTSIDER_ACCESS.TECHNICIAN_RULES.${key}`) }}
      </p>
    </div>
    <div>
      <p class="mb-2 font-semibold text-n-slate-12">
        {{ t('OUTSIDER_ACCESS.TECHNICIAN_RULES.CANNOT') }}
      </p>
      <p
        v-for="key in CANNOT"
        :key="key"
        class="flex items-start gap-2 mb-1.5 text-n-ruby-11"
      >
        <span class="mt-0.5 i-lucide-x size-4 shrink-0" />
        {{ cannotText(key) }}
      </p>
    </div>
  </div>
</template>
