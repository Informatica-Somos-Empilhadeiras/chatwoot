<script setup>
// OUTSIDER (fotos em lote): a tela escura de escolher as fotos, como a do WhatsApp: todas de uma vez, numeradas na ordem em
// que vão, com uma legenda só. Tocar numa foto tira (ou devolve) ela do envio; "+" abre a galeria de novo. As fotos já vão
// sendo preparadas (photoPrep) enquanto a pessoa escolhe e escreve; mandar não espera por isso.
// Mais de 4 vão para uma pasta do Teams (aba "Compartilhado"): a pessoa dá o nome dela aqui. O relatório em PDF pode ir junto.
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { onAppBack } from '../../app/nativeApp';
import { isFingerOnly } from '../../responsive/screen';
import { forgetPick, pickInApp } from './appQueue';
import { QUICK } from './batchStore';
import { preparePhotoInTurn, viewPhotoInTurn } from './photoPrep';

const props = defineProps({
  files: { type: Array, required: true },
  // para quem vai: "# Entrega técnica · Técnicos de campo"
  target: { type: String, default: '' },
  // o que já estava escrito na conversa vira a legenda
  text: { type: String, default: '' },
  // as últimas pastas usadas na conversa
  folders: { type: Array, default: () => [] },
});
const emit = defineEmits(['send', 'close']);

const MAX_PHOTOS = 100;
const MAX_SIZE = 25 * 1024 * 1024;
const CARD_THUMBS = 4;

const { t } = useI18n();
const onPhone = isFingerOnly();
const entries = ref([]);
const caption = ref(props.text);
const fileInput = ref(null);
const pdfInput = ref(null);
const folder = ref('');
const folderInput = ref(null);
const folderMissing = ref(false);
let counter = 0;
let leaving = false;

const release = entry => {
  if (entry.thumb) URL.revokeObjectURL(entry.thumb);
  if (entry.large) URL.revokeObjectURL(entry.large);
};

// source: onde a foto está no app ({ pick, index }), quando foi ele que a pegou da galeria
const newEntry = (file, source) => {
  counter += 1;
  const entry = reactive({
    key: counter,
    name: file.name,
    isVideo: file.type.startsWith('video/'),
    isPdf: file.type === 'application/pdf',
    chosen: true,
    prepared: false,
    thumb: '',
    large: '',
    kept: false,
  });
  entry.source = source;
  entry.info = { name: file.name, size: file.size, type: file.type };
  entry.prepare = () => preparePhotoInTurn(file, { shrink: onPhone });
  entry.ready = (source ? viewPhotoInTurn(file) : entry.prepare()).then(
    result => {
      entry.prepared = true;
      entry.thumb = result.thumb;
      if (result.thumb && !leaving)
        entry.large = URL.createObjectURL(result.file);
      if (leaving && !entry.kept) release(entry);
      return result;
    }
  );
  return entry;
};

const picks = [];
const add = list => {
  const files = Array.from(list || []);
  const pick = pickInApp(files);
  if (pick) picks.push(pick);
  const tooBig = files.filter(
    file => file.size > MAX_SIZE && !file.type.startsWith('image/')
  );
  if (tooBig.length)
    useAlert(t('OUTSIDER_TEAMS_AREA.BATCH.TOO_BIG', { name: tooBig[0].name }));
  const fitting = files.filter(file => !tooBig.includes(file));
  const room = MAX_PHOTOS - entries.value.length;
  if (fitting.length > room)
    useAlert(t('OUTSIDER_TEAMS_AREA.BATCH.MAX', { count: MAX_PHOTOS }));
  entries.value.push(
    ...fitting
      .slice(0, room)
      .map(file =>
        newEntry(file, pick ? { pick, index: files.indexOf(file) } : null)
      )
  );
};
const onPick = event => {
  add(event.target.files);
  event.target.value = '';
};

const chosen = computed(() => entries.value.filter(entry => entry.chosen));
const numbers = computed(
  () => new Map(chosen.value.map((entry, index) => [entry.key, index + 1]))
);
const single = computed(() =>
  entries.value.length === 1 ? entries.value[0] : null
);
const title = computed(() => {
  const count = chosen.value.length;
  const key = chosen.value.some(entry => entry.isVideo || entry.isPdf)
    ? 'ITEMS'
    : 'PHOTOS';
  return t(`OUTSIDER_TEAMS_AREA.BATCH.CHOSEN_${key}`, { count }, count);
});

const needsFolder = computed(() => chosen.value.length > QUICK);
const today = new Date().toLocaleDateString('pt-BR').replaceAll('/', '-');
const useFolder = name => {
  folder.value = name;
  folderMissing.value = false;
};

const close = () => {
  if (leaving) return;
  leaving = true;
  picks.forEach(forgetPick);
  emit('close');
};
const send = () => {
  if (leaving || !chosen.value.length) return;
  if (needsFolder.value && !folder.value.trim()) {
    folderMissing.value = true;
    folderInput.value?.focus();
    return;
  }
  leaving = true;
  // as miniaturas do cartão de andamento (batchStore) continuam valendo
  chosen.value.slice(0, CARD_THUMBS).forEach(entry => {
    entry.kept = true;
  });
  emit('send', {
    photos: chosen.value.map(({ ready, prepare, source, info }) => ({
      ready,
      prepare,
      source,
      info,
    })),
    picks,
    caption: caption.value.trim(),
    folder: needsFolder.value ? folder.value.trim() : undefined,
  });
};

// no computador Enter manda; no celular quebra a linha, como no WhatsApp
const onEnter = event => {
  if (onPhone || event.shiftKey || event.isComposing) return;
  event.preventDefault();
  send();
};
const onKeydown = event => {
  if (event.key === 'Escape') close();
};

let stopBack = null;
onMounted(() => {
  add(props.files);
  if (!entries.value.length) close();
  stopBack = onAppBack(close);
  document.addEventListener('keydown', onKeydown);
});
onBeforeUnmount(() => {
  leaving = true;
  stopBack?.();
  document.removeEventListener('keydown', onKeydown);
  entries.value.forEach(entry => {
    if (entry.large) URL.revokeObjectURL(entry.large);
    if (entry.thumb && !entry.kept) URL.revokeObjectURL(entry.thumb);
  });
});
</script>

<template>
  <Teleport to="body">
    <div class="tms-picker" data-teams-batch-picker>
      <header class="tms-picker__top">
        <button
          type="button"
          class="tms-picker__icon"
          :aria-label="t('OUTSIDER_TEAMS_AREA.BATCH.CANCEL')"
          @click="close"
        >
          <Icon icon="i-lucide-x" class="size-6" />
        </button>
        <span class="flex-1 text-lg font-semibold truncate">{{ title }}</span>
        <button
          type="button"
          class="tms-picker__pdf"
          data-teams-batch-pdf
          @click="pdfInput?.click()"
        >
          <Icon icon="i-lucide-file-plus" class="size-5" />
          {{ t('OUTSIDER_TEAMS_AREA.BATCH.ADD_PDF') }}
        </button>
        <button
          type="button"
          class="tms-picker__icon"
          :aria-label="t('OUTSIDER_TEAMS_AREA.BATCH.ADD')"
          @click="fileInput?.click()"
        >
          <Icon icon="i-lucide-plus" class="size-6" />
        </button>
        <input
          ref="fileInput"
          type="file"
          multiple
          accept="image/*,video/*"
          class="hidden"
          data-teams-batch-more
          @change="onPick"
        />
        <input
          ref="pdfInput"
          type="file"
          multiple
          accept="application/pdf"
          class="hidden"
          data-teams-batch-pdf-input
          @change="onPick"
        />
      </header>

      <div v-if="single" class="tms-picker__single">
        <img
          v-if="single.large && !single.isVideo"
          :src="single.large"
          :alt="single.name"
        />
        <span v-else class="flex flex-col items-center gap-3 text-sm">
          <Icon
            :icon="
              single.prepared ? 'i-lucide-image' : 'i-lucide-loader-circle'
            "
            class="size-10"
            :class="{ 'animate-spin': !single.prepared }"
          />
          <span v-if="single.prepared">{{ single.name }}</span>
        </span>
      </div>
      <div v-else class="tms-picker__grid">
        <button
          v-for="entry in entries"
          :key="entry.key"
          type="button"
          class="tms-picker__photo"
          :class="{ 'is-out': !entry.chosen }"
          :aria-pressed="entry.chosen"
          :aria-label="entry.name"
          data-teams-batch-photo
          @click="entry.chosen = !entry.chosen"
        >
          <img v-if="entry.thumb" :src="entry.thumb" alt="" />
          <span v-else class="tms-picker__waiting">
            <Icon
              :icon="
                entry.isVideo
                  ? 'i-lucide-film'
                  : entry.isPdf
                    ? 'i-lucide-file-text'
                    : entry.prepared
                      ? 'i-lucide-image'
                      : 'i-lucide-loader-circle'
              "
              class="size-6"
              :class="{
                'animate-spin':
                  !entry.prepared && !entry.isVideo && !entry.isPdf,
              }"
            />
            <span
              v-if="entry.prepared || entry.isVideo || entry.isPdf"
              class="truncate"
            >
              {{ entry.name }}
            </span>
          </span>
          <span class="tms-picker__number">{{
            numbers.get(entry.key) || ''
          }}</span>
        </button>
      </div>

      <footer class="tms-picker__bottom">
        <div v-if="needsFolder" class="mb-3" data-teams-batch-folder-box>
          <label
            class="tms-picker__folder"
            :class="{ 'is-missing': folderMissing }"
          >
            <Icon icon="i-lucide-folder" class="size-5 shrink-0" />
            <input
              ref="folderInput"
              v-model="folder"
              type="text"
              maxlength="120"
              enterkeyhint="done"
              :aria-label="t('OUTSIDER_TEAMS_AREA.BATCH.FOLDER')"
              :placeholder="
                t('OUTSIDER_TEAMS_AREA.BATCH.FOLDER_EXAMPLE', { date: today })
              "
              data-teams-batch-folder-name
              @input="folderMissing = false"
              @keydown.enter="onEnter"
            />
          </label>
          <p
            class="mt-1.5 mb-0 text-xs"
            :class="
              folderMissing ? 'text-[#ff9b90] font-semibold' : 'text-white/65'
            "
          >
            {{
              t(
                folderMissing
                  ? 'OUTSIDER_TEAMS_AREA.BATCH.FOLDER_MISSING'
                  : 'OUTSIDER_TEAMS_AREA.BATCH.FOLDER_HELP'
              )
            }}
          </p>
          <div
            v-if="folders.length && !folder"
            class="flex flex-wrap gap-1.5 mt-2"
          >
            <button
              v-for="name in folders"
              :key="name"
              type="button"
              class="tms-picker__recent"
              data-teams-batch-recent
              @click="useFolder(name)"
            >
              {{ name }}
            </button>
          </div>
        </div>
        <p class="mb-0 text-sm truncate text-white/65">
          {{ t('OUTSIDER_TEAMS_AREA.BATCH.TO', { name: target }) }}
        </p>
        <div class="flex items-end gap-3 mt-2.5">
          <textarea
            v-model="caption"
            rows="1"
            class="tms-picker__caption"
            :placeholder="
              t(
                needsFolder
                  ? 'OUTSIDER_TEAMS_AREA.BATCH.POST_TEXT'
                  : 'OUTSIDER_TEAMS_AREA.BATCH.CAPTION'
              )
            "
            data-teams-batch-caption
            @keydown.enter="onEnter"
          />
          <button
            type="button"
            class="tms-picker__send"
            :disabled="!chosen.length"
            :aria-label="t('OUTSIDER_TEAMS_AREA.SEND')"
            data-teams-batch-send
            @click="send"
          >
            <Icon icon="i-lucide-send" class="size-6" />
            <span v-if="chosen.length">{{ chosen.length }}</span>
          </button>
        </div>
      </footer>
    </div>
  </Teleport>
</template>

<style scoped>
.tms-picker {
  position: fixed;
  z-index: 70;
  top: 0;
  right: 0;
  left: 0;
  display: flex;
  height: var(--outsider-app-height, 100vh);
  flex-direction: column;
  background: #0b141a;
  color: #fff;
}

.tms-picker__top {
  display: flex;
  height: calc(3.75rem + env(safe-area-inset-top, 0px));
  flex: none;
  align-items: center;
  gap: 0.25rem;
  padding: env(safe-area-inset-top, 0px) 0.375rem 0;
}

.tms-picker__icon {
  display: grid;
  width: 2.75rem;
  height: 2.75rem;
  flex: none;
  padding: 0;
  place-items: center;
  border-radius: 999px;
}

.tms-picker__icon:active {
  background: rgba(255, 255, 255, 0.14);
}

.tms-picker__grid {
  display: grid;
  min-height: 0;
  flex: 1;
  align-content: start;
  gap: 3px;
  /* sem isto as fileiras encolhem para caber na tela em vez de rolar */
  grid-auto-rows: max-content;
  grid-template-columns: repeat(auto-fill, minmax(7.25rem, 1fr));
  overflow-y: auto;
}

.tms-picker__photo {
  position: relative;
  overflow: hidden;
  padding: 0;
  border-radius: 0;
  aspect-ratio: 1;
  background: #1f2c33;
}

.tms-picker__photo img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  transition: transform 0.15s;
}

.tms-picker__photo.is-out img {
  opacity: 0.45;
  transform: scale(0.88);
}

.tms-picker__waiting {
  display: grid;
  height: 100%;
  align-content: center;
  justify-items: center;
  gap: 0.375rem;
  padding: 0.5rem;
  color: rgba(255, 255, 255, 0.65);
  font-size: 0.6875rem;
}

.tms-picker__waiting span:last-child {
  max-width: 100%;
}

.tms-picker__number {
  position: absolute;
  top: 0.375rem;
  right: 0.375rem;
  display: grid;
  min-width: 1.625rem;
  height: 1.625rem;
  padding: 0 0.25rem;
  place-items: center;
  border: 2px solid #fff;
  border-radius: 999px;
  background: #1fa855;
  font-size: 0.75rem;
  font-weight: 700;
}

.is-out .tms-picker__number {
  background: rgba(11, 20, 26, 0.45);
}

.tms-picker__single {
  display: grid;
  min-height: 0;
  flex: 1;
  place-items: center;
  color: rgba(255, 255, 255, 0.65);
}

.tms-picker__single img {
  max-width: 100%;
  max-height: 100%;
  min-height: 0;
  object-fit: contain;
}

.tms-picker__bottom {
  width: 100%;
  max-width: 44rem;
  flex: none;
  padding: 0.875rem 0.75rem calc(0.875rem + env(safe-area-inset-bottom, 0px));
  margin: 0 auto;
}

.tms-picker__pdf {
  display: flex;
  height: 2.25rem;
  flex: none;
  align-items: center;
  gap: 0.375rem;
  padding: 0 0.75rem;
  border-radius: 999px;
  background: #1f2c33;
  font-size: 0.875rem;
  font-weight: 600;
}

.tms-picker__folder {
  display: flex;
  height: 3rem;
  align-items: center;
  gap: 0.625rem;
  padding: 0 1rem;
  margin: 0;
  border: 2px solid transparent;
  border-radius: 0.875rem;
  background: #1f2c33;
  color: #ffc83d;
}

.tms-picker__folder.is-missing {
  border-color: #ff6b5e;
}

.tms-picker__folder input {
  min-width: 0;
  height: 100% !important;
  flex: 1;
  padding: 0 !important;
  margin: 0 !important;
  border: 0 !important;
  background: transparent !important;
  box-shadow: none !important;
  color: #fff !important;
  font-size: 1rem !important;
  outline: none !important;
}

.tms-picker__folder input::placeholder {
  color: rgba(255, 255, 255, 0.55);
}

.tms-picker__recent {
  max-width: 100%;
  overflow: hidden;
  padding: 0.375rem 0.75rem;
  border-radius: 999px;
  background: #1f2c33;
  font-size: 0.8125rem;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.tms-picker__caption {
  min-width: 0;
  height: auto !important;
  max-height: 7rem;
  min-height: 3rem !important;
  flex: 1;
  padding: 0.75rem 1rem !important;
  margin: 0 !important;
  border: 0 !important;
  border-radius: 1.5rem !important;
  background: #1f2c33 !important;
  box-shadow: none !important;
  color: #fff !important;
  field-sizing: content;
  font-size: 1rem !important;
  line-height: 1.5rem;
  outline: none !important;
  resize: none;
}

.tms-picker__caption::placeholder {
  color: rgba(255, 255, 255, 0.55);
}

.tms-picker__send {
  position: relative;
  display: grid;
  width: 3.25rem;
  height: 3.25rem;
  flex: none;
  padding: 0;
  place-items: center;
  border-radius: 999px;
  background: #1fa855;
}

.tms-picker__send:disabled {
  opacity: 0.5;
}

.tms-picker__send > span:last-child:not(:first-child) {
  position: absolute;
  top: -0.375rem;
  right: -0.25rem;
  min-width: 1.5rem;
  padding: 0 0.375rem;
  border-radius: 999px;
  background: #fff;
  color: #00663b;
  font-size: 0.75rem;
  font-weight: 700;
  line-height: 1.375rem;
}
</style>
