<script setup>
// OUTSIDER: um bloco de uma página das Configurações do ERP (título, explicação, chave à direita e os campos)
defineProps({
  title: { type: String, required: true },
  hint: { type: String, default: '' },
});
</script>

<template>
  <section
    class="flex flex-col gap-4 p-4 sm:p-5 rounded-xl bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
  >
    <div class="flex flex-wrap items-start justify-between gap-x-4 gap-y-2">
      <div class="flex flex-col flex-1 gap-1 min-w-[14rem]">
        <h3 class="mb-0 text-base font-medium text-n-slate-12">{{ title }}</h3>
        <p v-if="hint" class="mb-0 text-sm text-n-slate-11">{{ hint }}</p>
      </div>
      <slot name="aside" />
    </div>
    <slot />
  </section>
</template>
