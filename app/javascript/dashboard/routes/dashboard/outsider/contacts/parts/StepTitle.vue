<script setup>
// OUTSIDER (Contatos): o título numerado do caminho da página (1 Próxima ação, 2 Em andamento, 3 Últimos contatos).
defineProps({
  number: { type: Number, required: true },
  title: { type: String, required: true },
  hint: { type: String, default: '' },
});
</script>

<template>
  <div class="flex items-center gap-2 mb-2">
    <span
      class="inline-flex items-center justify-center text-xs font-medium rounded-full size-5 shrink-0 bg-n-slate-12 text-n-slate-1"
    >
      {{ number }}
    </span>
    <h3 class="mb-0 text-base font-medium text-n-slate-12">{{ title }}</h3>
    <span v-if="hint" class="text-xs truncate text-n-slate-11">{{ hint }}</span>
    <slot />
  </div>
</template>
