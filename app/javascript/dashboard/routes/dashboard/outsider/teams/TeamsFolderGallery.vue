<script setup>
// OUTSIDER (fotos em lote): a pasta de fotos do Teams aberta aqui dentro (computador, celular e app da Somos), em vez de uma
// aba do navegador. Os documentos em cima (o relatório) e as fotos em grade; tocar abre o visualizador de sempre, já com
// todas as da pasta. O que está na pasta vem da Microsoft na hora, com o acesso da própria pessoa.
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEventListener } from '@vueuse/core';
import TeamsGraphAPI from 'dashboard/api/outsider/teamsGraph';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';
import MediaViewer from 'dashboard/components-next/outsider/mediaViewer/MediaViewer.vue';
import { formatSize } from 'dashboard/components-next/outsider/mediaViewer/mediaHelpers';
import { docColor } from 'dashboard/helper/outsider/documentFile';
import {
  fileViewer,
  openFileViewer,
  openFileViewerWith,
} from 'dashboard/components-next/outsider/fileViewer/fileViewerStore';
import { needsPdfReader } from 'dashboard/components-next/outsider/fileViewer/pdfReading';
import { onAppBack } from '../app/nativeApp';
import { isMedia, startDownload, viewerItem } from './teamsMedia';

const props = defineProps({
  folder: { type: Object, required: true },
  message: { type: Object, required: true },
});
const emit = defineEmits(['close']);
const { t } = useI18n();

const items = ref([]);
const loading = ref(true);
const error = ref('');
const broken = reactive({});
const viewing = ref(null);

const place = () => [
  props.message.thread_id,
  props.message.id,
  props.folder.index,
];

const load = async () => {
  loading.value = true;
  error.value = '';
  try {
    const { data } = await TeamsGraphAPI.folder(...place());
    items.value = data.payload;
  } catch (failure) {
    error.value =
      {
        forbidden: t('OUTSIDER_TEAMS_AREA.FOLDER.FORBIDDEN'),
        gone: t('OUTSIDER_TEAMS_AREA.FOLDER.GONE'),
      }[failure?.response?.data?.error] ||
      t('OUTSIDER_TEAMS_AREA.FOLDER.ERROR');
  } finally {
    loading.value = false;
  }
};

const media = computed(() => items.value.filter(isMedia));
const documents = computed(() => items.value.filter(item => !isMedia(item)));
const toViewer = item =>
  viewerItem(props.message, item, t('OUTSIDER_TEAMS_AREA.YOU'));
const viewerList = computed(() => media.value.map(toViewer));
const viewerActions = {
  download: item => startDownload(item.download_url),
  jump: null,
  forward: null,
};

const meta = file =>
  [String(file.extension || '').toUpperCase(), formatSize(file.size)]
    .filter(Boolean)
    .join(' · ');

const openDocument = file => {
  const base = {
    name: file.name,
    extension: file.extension,
    size: file.size,
    kind: 'none',
    viewUrl: '',
    downloadUrl: file.download_url,
    editUrl: file.edit_url,
  };
  if (file.extension === 'pdf' && needsPdfReader()) {
    openFileViewer({ ...base, pdfUrl: file.download_url });
    return;
  }
  openFileViewerWith(base, async () => {
    const token = new URL(file.download_url, window.location.origin)
      .searchParams;
    const { data } = await TeamsGraphAPI.folderPreview(
      ...place(),
      token.get('t')
    );
    return { kind: data.kind, reason: data.reason, viewUrl: data.view_url };
  });
};

// Esc fecha primeiro o que está por cima (a foto ou o documento). Na captura, para olhar antes de eles se fecharem
useEventListener(
  window,
  'keydown',
  event => {
    if (event.key === 'Escape' && !viewing.value && !fileViewer.open)
      emit('close');
  },
  { capture: true }
);
let stopBack = null;
onMounted(() => {
  stopBack = onAppBack(() => emit('close'));
  load();
});
onBeforeUnmount(() => stopBack?.());
</script>

<template>
  <TeleportWithDirection>
    <div
      class="fixed inset-0 z-[9990] flex flex-col bg-n-surface-1"
      role="dialog"
      aria-modal="true"
      :aria-label="folder.name"
      data-teams-folder-gallery
    >
      <header
        class="flex items-center gap-1 px-2 border-b h-14 shrink-0 border-n-weak"
      >
        <Button
          variant="ghost"
          color="slate"
          icon="i-lucide-arrow-left"
          :aria-label="t('OUTSIDER_TEAMS_AREA.FOLDER.BACK')"
          data-teams-folder-close
          @click="emit('close')"
        />
        <div class="flex flex-col flex-1 min-w-0">
          <span class="text-sm font-semibold truncate text-n-slate-12">
            {{ folder.name }}
          </span>
          <span class="text-xs truncate text-n-slate-11">
            {{ folder.summary }}
          </span>
        </div>
        <a
          :href="folder.folder_url"
          target="_blank"
          rel="noopener noreferrer"
          class="grid rounded-lg size-10 place-items-center shrink-0 text-n-slate-11 hover:bg-n-alpha-2"
          :title="t('OUTSIDER_TEAMS_AREA.FOLDER.OUTSIDE')"
          :aria-label="t('OUTSIDER_TEAMS_AREA.FOLDER.OUTSIDE')"
        >
          <span class="i-lucide-external-link size-5" />
        </a>
      </header>

      <div
        v-if="loading || error || !items.length"
        class="flex flex-col items-center justify-center flex-1 gap-4 px-8 text-sm text-center text-n-slate-11"
      >
        <template v-if="loading">
          <Spinner class="text-n-slate-10" />
          {{ t('OUTSIDER_TEAMS_AREA.FOLDER.LOADING') }}
        </template>
        <template v-else-if="error">
          <span data-teams-folder-error>{{ error }}</span>
          <Button
            size="sm"
            :label="t('OUTSIDER_TEAMS_AREA.FOLDER.RETRY')"
            @click="load"
          />
        </template>
        <template v-else>
          {{ t('OUTSIDER_TEAMS_AREA.FOLDER.EMPTY') }}
        </template>
      </div>

      <div v-else class="flex-1 min-h-0 overflow-y-auto overscroll-contain">
        <div class="flex flex-col w-full max-w-5xl gap-2 p-2 mx-auto sm:p-4">
          <button
            v-for="file in documents"
            :key="file.index"
            type="button"
            class="flex items-center w-full gap-3 px-3 py-2.5 border rounded-xl text-start border-n-weak bg-n-alpha-1 hover:bg-n-alpha-2"
            data-teams-folder-document
            @click="openDocument(file)"
          >
            <span
              class="grid w-9 h-11 rounded-md text-[10px] font-bold text-white uppercase place-items-center shrink-0"
              :style="{ background: docColor(file.extension) }"
            >
              {{ (file.extension || 'doc').slice(0, 4) }}
            </span>
            <span class="flex flex-col min-w-0">
              <span class="text-sm font-medium break-words text-n-slate-12">
                {{ file.name }}
              </span>
              <span class="text-xs text-n-slate-11">{{ meta(file) }}</span>
            </span>
          </button>
          <div
            v-if="media.length"
            class="grid grid-cols-3 gap-1 sm:grid-cols-[repeat(auto-fill,minmax(10rem,1fr))] sm:gap-2"
          >
            <button
              v-for="item in media"
              :key="item.index"
              type="button"
              class="relative p-0 overflow-hidden rounded-md aspect-square bg-n-alpha-2"
              :title="item.name"
              data-teams-folder-media
              @click="viewing = toViewer(item)"
            >
              <img
                v-if="!broken[item.index]"
                :src="item.thumb_url"
                :alt="item.name"
                class="object-cover size-full"
                loading="lazy"
                decoding="async"
                @error="broken[item.index] = true"
              />
              <span
                v-else
                class="flex flex-col items-center justify-center gap-1 p-2 text-xs size-full text-n-slate-11"
              >
                <span
                  :class="
                    item.kind === 'video' ? 'i-lucide-film' : 'i-lucide-image'
                  "
                  class="size-5"
                />
                <span class="w-full truncate">{{ item.name }}</span>
              </span>
              <span
                v-if="item.kind === 'video'"
                class="absolute inset-0 grid m-auto text-white rounded-full size-10 place-items-center bg-n-black/50"
              >
                <span class="i-lucide-play size-5" />
              </span>
            </button>
          </div>
        </div>
      </div>
    </div>
    <MediaViewer
      v-if="viewing"
      show
      :attachment="viewing"
      :all-attachments="viewerList"
      :actions="viewerActions"
      @close="viewing = null"
    />
  </TeleportWithDirection>
</template>
