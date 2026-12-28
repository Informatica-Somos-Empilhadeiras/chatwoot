<script setup>
// OUTSIDER (nova conversa): uma pessoa da empresa, na busca da lista e na tela "Nova conversa". Tocar abre o chat com ela.
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';

defineProps({
  // { id, name, email, photo }
  person: { type: Object, required: true },
  phone: { type: Boolean, default: false },
  isOpening: { type: Boolean, default: false },
});
const emit = defineEmits(['pick']);
</script>

<template>
  <button
    type="button"
    :class="
      phone
        ? 'tms-phone-row'
        : 'flex items-center w-full gap-3 p-2.5 text-start rounded-2xl hover:bg-n-alpha-1'
    "
    data-teams-colleague
    @click="emit('pick', person)"
  >
    <Avatar
      :name="person.name"
      :src="person.photo || ''"
      :size="phone ? 46 : 38"
      rounded-full
      class="shrink-0"
    />
    <span
      class="flex items-center gap-2"
      :class="phone ? 'tms-phone-row__main !flex' : 'flex-1 min-w-0'"
    >
      <span class="flex-1 min-w-0">
        <span
          class="block truncate text-n-slate-12"
          :class="phone ? 'text-base font-semibold' : 'text-sm font-semibold'"
        >
          {{ person.name }}
        </span>
        <span
          class="block truncate text-n-slate-11"
          :class="phone ? 'text-sm' : 'text-xs'"
        >
          {{ person.email }}
        </span>
      </span>
      <Spinner v-if="isOpening" :size="18" class="shrink-0 text-n-slate-10" />
    </span>
  </button>
</template>
