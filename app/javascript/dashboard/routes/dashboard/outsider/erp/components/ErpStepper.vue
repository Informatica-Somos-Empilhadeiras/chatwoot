<script setup>
// OUTSIDER: a barra de etapas das telas de cadastro do ERP (orçamento e OS). Cada etapa: número (✓ quando já passou e
// está completa), título e uma linha de ajuda. Clica para ir: para trás sempre; para frente só até a primeira etapa que
// ainda tem algo faltando ("free": edição de um registro gravado ou só leitura, onde todas ficam livres e a que falta
// alguma coisa fica em amarelo). No celular vira só o título da etapa e uma barrinha de progresso.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';

const props = defineProps({
  // [{ key, title, hint, missing }]: missing = o que falta nessa etapa ('' quando está completa)
  steps: { type: Array, required: true },
  current: { type: Number, required: true },
  free: { type: Boolean, default: false },
});

const emit = defineEmits(['go']);

const { t } = useI18n();

// primeira etapa com algo faltando: dá para chegar até ela, não depois
const firstOpen = computed(() => {
  const index = props.steps.findIndex(step => step.missing);
  return index < 0 ? props.steps.length - 1 : index;
});

const state = index => {
  if (index === props.current) return 'current';
  const step = props.steps[index];
  if (props.free) return step.missing ? 'warn' : 'done';
  if (index < props.current && !step.missing) return 'done';
  return 'todo';
};
const reachable = index => props.free || index <= firstOpen.value;

const CIRCLE = {
  current:
    'border-2 border-n-teal-9 text-n-teal-11 bg-n-solid-1 ring-4 ring-n-teal-3',
  done: 'bg-n-teal-9 text-white border-2 border-n-teal-9',
  warn: 'border-2 border-n-amber-9 text-n-amber-11 bg-n-amber-2',
  todo: 'border-2 border-n-slate-6 text-n-slate-10 bg-n-solid-1',
};
const TITLE = {
  current: 'text-n-teal-11',
  done: 'text-n-slate-12',
  warn: 'text-n-amber-11',
  todo: 'text-n-slate-10',
};
</script>

<template>
  <nav
    class="px-4 py-3 border-b sm:px-6 border-n-weak bg-n-solid-1"
    :aria-label="t('OUTSIDER_ERP.STEPS.ARIA')"
    data-erp-stepper
  >
    <!-- celular: etapa atual + barrinha -->
    <div class="flex flex-col gap-2 md:hidden">
      <span class="text-sm font-medium text-n-slate-12">
        {{
          t('OUTSIDER_ERP.STEPS.OF', {
            current: current + 1,
            total: steps.length,
          })
        }}
        · {{ steps[current]?.title }}
      </span>
      <div class="flex gap-1.5">
        <button
          v-for="(step, index) in steps"
          :key="step.key"
          type="button"
          class="flex-1 h-1.5 p-0 rounded-full"
          :class="
            index <= current
              ? 'bg-n-teal-9'
              : state(index) === 'warn'
                ? 'bg-n-amber-9'
                : 'bg-n-slate-6'
          "
          :disabled="!reachable(index)"
          :aria-label="step.title"
          @click="emit('go', index)"
        />
      </div>
    </div>

    <!-- tela grande: as etapas com título e ajuda -->
    <ol class="items-center hidden gap-0 mb-0 list-none md:flex">
      <template v-for="(step, index) in steps" :key="step.key">
        <li class="flex items-center min-w-0 shrink-0">
          <button
            type="button"
            class="flex items-center gap-2.5 p-0 text-left rounded-lg disabled:cursor-default"
            :disabled="!reachable(index) || index === current"
            :aria-current="index === current ? 'step' : undefined"
            :data-erp-step="step.key"
            :data-erp-step-state="state(index)"
            @click="emit('go', index)"
          >
            <span
              class="flex items-center justify-center text-[13px] font-semibold rounded-full size-8 shrink-0"
              :class="CIRCLE[state(index)]"
            >
              <Icon
                v-if="state(index) === 'done'"
                icon="i-lucide-check"
                class="size-4"
              />
              <template v-else>{{ index + 1 }}</template>
            </span>
            <span class="flex flex-col min-w-0 leading-tight">
              <span
                class="text-sm font-semibold truncate"
                :class="TITLE[state(index)]"
              >
                {{ step.title }}
              </span>
              <span class="text-xs truncate text-n-slate-10">
                {{ step.hint }}
              </span>
            </span>
          </button>
        </li>
        <li
          v-if="index < steps.length - 1"
          class="flex-1 min-w-[1.5rem] h-0.5 mx-3 rounded-full"
          :class="
            index < current || (free && !step.missing)
              ? 'bg-n-teal-9'
              : 'bg-n-slate-6'
          "
          aria-hidden="true"
        />
      </template>
    </ol>
  </nav>
</template>
