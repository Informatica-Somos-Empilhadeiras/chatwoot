<script setup>
// OUTSIDER (Contatos): um dado do contato que se copia com um clique (ou pelo ícone ao lado). "Copiado" aparece por um
// instante no lugar do ícone. inline: rótulo à esquerda e valor à direita (painel do contato no chat).
import { ref, computed, onBeforeUnmount } from 'vue';
import { useI18n } from 'vue-i18n';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import Icon from 'dashboard/components-next/icon/Icon.vue';

const props = defineProps({
  label: { type: String, required: true },
  value: { type: [String, Number], default: '' },
  // o que vai para a área de transferência (padrão: o valor mostrado)
  copy: { type: [String, Number], default: '' },
  inline: { type: Boolean, default: false },
});

const { t } = useI18n();
const copied = ref(false);
let timer = null;

const text = computed(() => String(props.copy || props.value || '').trim());

const copyValue = async () => {
  if (!text.value) return;
  await copyTextToClipboard(text.value);
  copied.value = true;
  clearTimeout(timer);
  timer = setTimeout(() => {
    copied.value = false;
  }, 1600);
};

onBeforeUnmount(() => clearTimeout(timer));
</script>

<template>
  <div
    class="relative min-w-0 rounded-lg group outline-none"
    :class="[
      inline
        ? 'flex items-center justify-between gap-3 px-2 py-1.5'
        : 'flex flex-col gap-0.5 px-2 py-1.5 -mx-2',
      text
        ? 'cursor-pointer hover:bg-n-alpha-2 focus-visible:bg-n-alpha-2'
        : '',
      copied ? 'bg-n-alpha-2' : '',
    ]"
    :role="text ? 'button' : undefined"
    :tabindex="text ? 0 : undefined"
    :title="text ? t('OUTSIDER_AGENDA.PERSON.COPY_HINT') : undefined"
    @click="copyValue"
    @keydown.enter.prevent="copyValue"
  >
    <span class="text-xs text-n-slate-11 shrink-0">{{ label }}</span>
    <span
      class="flex items-center min-w-0 gap-2 text-sm text-n-slate-12"
      :class="inline ? 'justify-end text-right' : ''"
    >
      <slot>
        <span class="truncate">{{ value || '—' }}</span>
      </slot>
      <span
        v-if="copied"
        class="inline-flex items-center gap-1 px-1.5 py-0.5 text-xs rounded-md shrink-0 text-n-teal-11 bg-n-teal-3"
      >
        <Icon icon="i-lucide-check" class="size-3" />
        {{ t('OUTSIDER_AGENDA.PERSON.COPIED') }}
      </span>
      <Icon
        v-else-if="text"
        icon="i-lucide-copy"
        class="size-3.5 shrink-0 text-n-slate-10 opacity-50 group-hover:opacity-100"
        :class="inline ? '' : 'ml-auto'"
      />
    </span>
    <slot name="after" />
  </div>
</template>
