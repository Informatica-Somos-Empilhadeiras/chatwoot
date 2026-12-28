<script setup>
// OUTSIDER (fotos em lote): a pasta de fotos de uma mensagem do Teams, como o cartão que aparece no Teams oficial: a capa (a
// primeira foto ou a primeira página do relatório), o nome, quantas são e "Abrir pasta", que mostra as fotos aqui dentro
// (TeamsFolderGallery).
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TeamsFolderGallery from './TeamsFolderGallery.vue';

defineProps({
  folder: { type: Object, required: true },
  message: { type: Object, required: true },
});
const { t } = useI18n();
const broken = ref(false);
const isOpen = ref(false);
</script>

<template>
  <button
    type="button"
    class="block w-72 max-w-full p-0 overflow-hidden border text-start rounded-xl tms-border bg-n-surface-1"
    data-teams-folder
    @click="isOpen = true"
  >
    <img
      v-if="folder.thumb_url && !broken"
      :src="folder.thumb_url"
      alt=""
      class="object-cover object-top w-full bg-white border-b h-36 tms-border"
      loading="lazy"
      @error="broken = true"
    />
    <span class="flex items-center gap-2.5 px-3 pt-2.5">
      <Icon icon="i-lucide-folder" class="size-6 shrink-0 text-n-amber-9" />
      <span class="flex flex-col min-w-0">
        <span class="text-sm font-semibold break-words text-n-slate-12">
          {{ folder.name }}
        </span>
        <span class="text-xs text-n-slate-11">{{ folder.summary }}</span>
      </span>
    </span>
    <span
      class="flex items-center justify-center gap-1.5 mt-2.5 py-2.5 text-sm font-semibold border-t tms-border tms-text"
    >
      {{ t('OUTSIDER_TEAMS_AREA.FOLDER.OPEN') }}
    </span>
  </button>
  <TeamsFolderGallery
    v-if="isOpen"
    :folder="folder"
    :message="message"
    @close="isOpen = false"
  />
</template>
