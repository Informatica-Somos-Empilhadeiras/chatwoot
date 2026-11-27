<script setup>
// OUTSIDER: um bloco com título das telas por etapas do ERP (Cliente, Contato e referência, Venda, Pagamento...). Slot
// "action": um link no canto do título (ex.: "Alterar" na revisão, "Editar esta parte" nas abas de um registro gravado).
import Icon from 'dashboard/components-next/icon/Icon.vue';

defineProps({
  icon: { type: String, default: '' },
  title: { type: String, required: true },
  hint: { type: String, default: '' },
  // cor do ícone: revisão com a parte completa (ok) ou faltando algo (warn)
  tone: { type: String, default: '' },
});

const TONES = {
  ok: 'text-n-teal-10',
  warn: 'text-n-ruby-10',
};
</script>

<template>
  <section
    class="flex flex-col gap-3 p-4 border rounded-xl border-n-weak bg-n-solid-1"
  >
    <header class="flex items-start gap-2">
      <div class="flex flex-col flex-1 min-w-0 gap-0.5">
        <h4
          class="flex items-center gap-2 mb-0 text-[15px] font-semibold text-n-slate-12"
        >
          <Icon
            v-if="icon"
            :icon="icon"
            class="size-4"
            :class="TONES[tone] || 'text-n-slate-11'"
          />
          {{ title }}
        </h4>
        <p v-if="hint" class="mb-0 text-xs text-n-slate-10">{{ hint }}</p>
      </div>
      <slot name="action" />
    </header>
    <slot />
  </section>
</template>
