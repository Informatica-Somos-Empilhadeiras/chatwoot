<script setup>
// OUTSIDER: editor de uma novidade (só administrador). Abas Conteúdo, Passo a passo e Quem viu.
// - Conteúdo: título, tipo, texto (markdown simples com botões), imagem/GIF/vídeo curto (arrastar, escolher ou colar
//   um print com Ctrl+V), botão "Abrir a tela" opcional; ao lado, quem vê (perfis de acesso), período e como aparece.
// - Passo a passo: cada passo tem o ponto da tela ("Escolher na tela" ou um item do menu), título e texto; reordena,
//   apaga e testa antes de publicar.
// - Quem viu: quantos do público já viram, quem falta e "Mostrar de novo para todos".
// O rascunho fica em novidadesState.editor enquanto o administrador escolhe um ponto em outra tela (PickBar.vue).
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useRouter, useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useEventListener } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import Icon from 'next/icon/Icon.vue';
import NovidadeMedia from './NovidadeMedia.vue';
import {
  API,
  KINDS,
  NOVIDADES_ROUTE,
  NOVIDADES_EDIT_ROUTE,
  editorKey,
  novidadesState,
  loadNovidades,
  previewPopup,
  startTour,
} from './novidadesStore';
import { menuAnchors } from './anchors';
import { formatDateTime } from './format';

const props = defineProps({
  accountId: { type: [String, Number], required: true },
  id: { type: String, default: 'nova' },
});

const { t } = useI18n();
const router = useRouter();
const route = useRoute();

const MEDIA_TYPES = [
  'image/png',
  'image/jpeg',
  'image/gif',
  'image/webp',
  'video/mp4',
  'video/webm',
];
const MAX_MEDIA = 15 * 1024 * 1024;

const emptyForm = () => ({
  title: '',
  kind: 'novidade',
  body: '',
  status: 'draft',
  show_popup: true,
  pinned: false,
  audience_profile_ids: [],
  steps: [],
  action_label: '',
  action_path: '',
  starts_on: new Date().toISOString().slice(0, 10),
  ends_on: '',
});

const fromItem = item => ({
  ...emptyForm(),
  ...Object.fromEntries(
    Object.keys(emptyForm()).map(key => [key, item[key] ?? emptyForm()[key]])
  ),
  steps: (item.steps || []).map(step => ({ ...step })),
  audience_profile_ids: [...(item.audience_profile_ids || [])],
});

const draft = computed(() => novidadesState.editor);
const form = computed(() => draft.value?.form || emptyForm());
const isNew = computed(() => !draft.value?.savedId);
const profiles = ref([]);
const saving = ref(false);
const confirmDelete = ref(false);
const dragging = ref(false);
const menuChoices = ref([]);
const menuFor = ref(null);
const bodyInput = ref(null);
const fileInput = ref(null);

const startDraft = async () => {
  const key = editorKey(props.id);
  if (draft.value?.key === key) return;
  novidadesState.editor = {
    key,
    savedId: props.id === 'nova' ? null : Number(props.id),
    form: emptyForm(),
    tab: 'content',
    mediaFile: null,
    mediaPreview: '',
    mediaKind: '',
    mediaUrl: '',
    removeMedia: false,
    detail: null,
    loading: props.id !== 'nova',
  };
  if (props.id === 'nova') return;
  try {
    const { data } = await API.show(props.id);
    Object.assign(novidadesState.editor, {
      form: fromItem(data.item),
      mediaUrl: data.item.media_url || '',
      mediaKind: data.item.media_kind || '',
      detail: data.item,
      loading: false,
    });
  } catch {
    useAlert(t('OUTSIDER_NOVIDADES.EDITOR.LOAD_ERROR'));
    router.push({
      name: NOVIDADES_ROUTE,
      params: { accountId: props.accountId },
    });
  }
};

onMounted(async () => {
  startDraft();
  try {
    const { data } = await API.profiles();
    profiles.value = data.profiles || [];
  } catch {
    profiles.value = [];
  }
});
watch(() => props.id, startDraft);

// saiu do editor sem ser para escolher um ponto na tela: descarta o rascunho
onBeforeUnmount(() => {
  if (!novidadesState.picker && !novidadesState.tour.active)
    novidadesState.editor = null;
});

const tab = computed({
  get: () => draft.value?.tab || 'content',
  set: value => {
    if (draft.value) draft.value.tab = value;
  },
});

// ---------- texto ----------
const wrap = (before, after = before, placeholder = '') => {
  const el = bodyInput.value;
  if (!el) return;
  const { selectionStart: start, selectionEnd: end, value } = el;
  const chosen = value.slice(start, end) || placeholder;
  form.value.body =
    value.slice(0, start) + before + chosen + after + value.slice(end);
  requestAnimationFrame(() => {
    el.focus();
    el.setSelectionRange(
      start + before.length,
      start + before.length + chosen.length
    );
  });
};
const prefixLines = numbered => {
  const el = bodyInput.value;
  if (!el) return;
  const { selectionStart: start, selectionEnd: end, value } = el;
  const lineStart = value.lastIndexOf('\n', start - 1) + 1;
  const block = value.slice(lineStart, end) || '';
  const lines = block
    .split('\n')
    .map((line, index) => (numbered ? `${index + 1}. ${line}` : `- ${line}`));
  form.value.body =
    value.slice(0, lineStart) + lines.join('\n') + value.slice(end);
  requestAnimationFrame(() => el.focus());
};
const tools = [
  {
    icon: 'i-lucide-bold',
    label: 'BOLD',
    run: () => wrap('**', '**', 'texto'),
  },
  {
    icon: 'i-lucide-italic',
    label: 'ITALIC',
    run: () => wrap('_', '_', 'texto'),
  },
  { icon: 'i-lucide-list', label: 'LIST', run: () => prefixLines(false) },
  {
    icon: 'i-lucide-list-ordered',
    label: 'NUMBERED',
    run: () => prefixLines(true),
  },
  {
    icon: 'i-lucide-link',
    label: 'LINK',
    run: () => wrap('[', '](https://)', 'texto do link'),
  },
];

// ---------- imagem, GIF ou vídeo ----------
const shownMedia = computed(() => {
  if (!draft.value) return { url: '', kind: '' };
  if (draft.value.mediaPreview)
    return { url: draft.value.mediaPreview, kind: draft.value.mediaKind };
  if (draft.value.removeMedia) return { url: '', kind: '' };
  return { url: draft.value.mediaUrl, kind: draft.value.mediaKind };
});

const takeFile = file => {
  if (!file || !draft.value) return;
  if (!MEDIA_TYPES.includes(file.type)) {
    useAlert(t('OUTSIDER_NOVIDADES.EDITOR.MEDIA_TYPE'));
    return;
  }
  if (file.size > MAX_MEDIA) {
    useAlert(t('OUTSIDER_NOVIDADES.EDITOR.MEDIA_SIZE'));
    return;
  }
  if (draft.value.mediaPreview) URL.revokeObjectURL(draft.value.mediaPreview);
  Object.assign(draft.value, {
    mediaFile: file,
    mediaPreview: URL.createObjectURL(file),
    mediaKind: file.type.startsWith('video/') ? 'video' : 'image',
    removeMedia: false,
  });
};
const removeMedia = () => {
  if (!draft.value) return;
  if (draft.value.mediaPreview) URL.revokeObjectURL(draft.value.mediaPreview);
  Object.assign(draft.value, {
    mediaFile: null,
    mediaPreview: '',
    removeMedia: true,
  });
};
const onDrop = event => {
  dragging.value = false;
  takeFile(event.dataTransfer?.files?.[0]);
};
useEventListener(document, 'paste', event => {
  if (tab.value !== 'content') return;
  const file = [...(event.clipboardData?.files || [])].find(row =>
    MEDIA_TYPES.includes(row.type)
  );
  if (!file) return;
  event.preventDefault();
  takeFile(file);
});

// ---------- quem vê ----------
const everyone = computed(() => !form.value.audience_profile_ids.length);
const toggleProfile = id => {
  const list = form.value.audience_profile_ids;
  const index = list.indexOf(id);
  if (index >= 0) list.splice(index, 1);
  else list.push(id);
};

// ---------- passos ----------
const addStep = () => {
  form.value.steps.push({ title: '', text: '', route: '', anchor: null });
};
const moveStep = (index, delta) => {
  const list = form.value.steps;
  const to = index + delta;
  if (to < 0 || to >= list.length) return;
  const [row] = list.splice(index, 1);
  list.splice(to, 0, row);
};
const removeStep = index => form.value.steps.splice(index, 1);

const pick = (stepIndex, mode = 'anchor') => {
  novidadesState.picker = {
    stepIndex,
    mode,
    returnTo: route.fullPath,
  };
};
const openMenuChoices = index => {
  menuChoices.value = menuAnchors();
  menuFor.value = menuFor.value === index ? null : index;
};
const chooseMenu = (index, choice) => {
  Object.assign(form.value.steps[index], {
    anchor: choice.anchor,
    route: '',
  });
  if (!form.value.steps[index].title)
    form.value.steps[index].title = choice.label;
  menuFor.value = null;
};
const clearAnchor = index =>
  Object.assign(form.value.steps[index], { anchor: null, route: '' });

// ---------- salvar ----------
const payload = status => ({
  ...form.value,
  status,
  steps: form.value.steps.filter(
    step => step.title || step.text || step.anchor
  ),
});

const previewItem = computed(() => ({
  ...payload(form.value.status),
  id: null,
  media_url: shownMedia.value.url,
  media_kind: shownMedia.value.kind,
  published_at: new Date().toISOString(),
}));

const valid = computed(() => form.value.title.trim().length > 0);

const save = async status => {
  if (!valid.value || saving.value) return;
  saving.value = true;
  try {
    const attrs = payload(status);
    const { mediaFile, removeMedia: dropMedia, savedId } = draft.value;
    const { data } = savedId
      ? await API.update(savedId, attrs, mediaFile, dropMedia)
      : await API.create(attrs, mediaFile);
    const item = data.item;
    Object.assign(draft.value, {
      savedId: item.id,
      key: editorKey(item.id),
      form: fromItem(item),
      mediaFile: null,
      mediaPreview: '',
      mediaUrl: item.media_url || '',
      mediaKind: item.media_kind || '',
      removeMedia: false,
      detail: item,
    });
    useAlert(
      status === 'published'
        ? t('OUTSIDER_NOVIDADES.EDITOR.PUBLISHED')
        : t('OUTSIDER_NOVIDADES.EDITOR.SAVED')
    );
    loadNovidades(Number(props.accountId), { force: true });
    if (props.id === 'nova')
      router.replace({
        name: NOVIDADES_EDIT_ROUTE,
        params: { accountId: props.accountId, id: String(item.id) },
      });
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('OUTSIDER_NOVIDADES.EDITOR.SAVE_ERROR')
    );
  } finally {
    saving.value = false;
  }
};

const destroy = async () => {
  if (!draft.value?.savedId) return;
  try {
    await API.remove(draft.value.savedId);
    novidadesState.editor = null;
    loadNovidades(Number(props.accountId), { force: true });
    router.push({
      name: NOVIDADES_ROUTE,
      params: { accountId: props.accountId },
    });
  } catch {
    useAlert(t('OUTSIDER_NOVIDADES.EDITOR.SAVE_ERROR'));
  }
};

const resetViews = async () => {
  if (!draft.value?.savedId) return;
  try {
    const { data } = await API.reset(draft.value.savedId);
    draft.value.detail = data.item;
    useAlert(t('OUTSIDER_NOVIDADES.EDITOR.RESET_DONE'));
  } catch {
    useAlert(t('OUTSIDER_NOVIDADES.EDITOR.SAVE_ERROR'));
  }
};

const preview = () => previewPopup(previewItem.value);
const testTour = () =>
  startTour(previewItem.value, { preview: true, returnTo: route.fullPath });

const people = computed(() => draft.value?.detail?.people || []);
const seenCount = computed(() => people.value.filter(row => row.seen).length);
const seenPct = computed(() =>
  people.value.length
    ? Math.round((seenCount.value / people.value.length) * 100)
    : 0
);

const backToList = () =>
  router.push({
    name: NOVIDADES_ROUTE,
    params: { accountId: props.accountId },
  });
</script>

<template>
  <section class="flex flex-col w-full h-full overflow-y-auto bg-n-background">
    <div v-if="draft" class="w-full max-w-6xl px-4 py-6 mx-auto sm:px-8">
      <button
        type="button"
        class="flex items-center gap-1 p-0 mb-1 text-sm text-n-slate-11 hover:text-n-slate-12"
        @click="backToList"
      >
        <Icon icon="i-lucide-chevron-left" class="size-4" />
        {{ t('OUTSIDER_NOVIDADES.PAGE.TITLE') }}
      </button>
      <header class="flex flex-wrap items-center gap-3 mb-4">
        <h1 class="mb-0 text-2xl font-semibold text-n-slate-12 me-1">
          {{ form.title || t('OUTSIDER_NOVIDADES.EDITOR.NEW_TITLE') }}
        </h1>
        <span
          v-if="!isNew"
          class="px-2 py-0.5 text-xs font-semibold rounded-full"
          :class="
            draft.detail?.status === 'published'
              ? 'bg-n-teal-3 text-n-teal-11'
              : 'bg-n-alpha-2 text-n-slate-11'
          "
        >
          {{
            draft.detail?.status === 'published'
              ? t('OUTSIDER_NOVIDADES.EDITOR.STATUS_PUBLISHED')
              : t('OUTSIDER_NOVIDADES.PAGE.DRAFT')
          }}
        </span>
        <div class="flex flex-wrap gap-2 ms-auto">
          <button
            type="button"
            class="onov-btn"
            :disabled="!valid"
            @click="preview"
          >
            <Icon icon="i-lucide-eye" class="size-4" />
            {{ t('OUTSIDER_NOVIDADES.EDITOR.PREVIEW') }}
          </button>
          <button
            type="button"
            class="onov-btn"
            :disabled="!form.steps.length"
            @click="testTour"
          >
            <Icon icon="i-lucide-play" class="size-4" />
            {{ t('OUTSIDER_NOVIDADES.EDITOR.TEST_TOUR') }}
          </button>
          <button
            type="button"
            class="onov-btn"
            :disabled="!valid || saving"
            @click="save('draft')"
          >
            {{
              draft.detail?.status === 'published'
                ? t('OUTSIDER_NOVIDADES.EDITOR.UNPUBLISH')
                : t('OUTSIDER_NOVIDADES.EDITOR.SAVE_DRAFT')
            }}
          </button>
          <button
            type="button"
            class="onov-btn onov-btn--primary"
            :disabled="!valid || saving"
            @click="save('published')"
          >
            {{
              draft.detail?.status === 'published'
                ? t('OUTSIDER_NOVIDADES.EDITOR.SAVE')
                : t('OUTSIDER_NOVIDADES.EDITOR.PUBLISH')
            }}
          </button>
        </div>
      </header>

      <nav class="flex gap-6 mb-4 border-b border-n-weak">
        <button
          v-for="row in ['content', 'steps', 'views']"
          :key="row"
          type="button"
          class="px-0 pb-2.5 -mb-px text-sm font-medium border-b-2"
          :class="
            tab === row
              ? 'border-n-brand text-n-slate-12'
              : 'border-transparent text-n-slate-11 hover:text-n-slate-12'
          "
          @click="tab = row"
        >
          {{
            row === 'steps'
              ? t('OUTSIDER_NOVIDADES.EDITOR.TAB_STEPS', {
                  count: form.steps.length,
                })
              : row === 'views'
                ? t('OUTSIDER_NOVIDADES.EDITOR.TAB_VIEWS', {
                    seen: seenCount,
                    total: people.length,
                  })
                : t('OUTSIDER_NOVIDADES.EDITOR.TAB_CONTENT')
          }}
        </button>
      </nav>

      <!-- ===== Conteúdo ===== -->
      <div
        v-if="tab === 'content'"
        class="grid gap-5 lg:grid-cols-[minmax(0,1fr)_22rem]"
      >
        <div
          class="flex flex-col gap-4 p-4 sm:p-5 rounded-xl bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
        >
          <div class="grid gap-3 sm:grid-cols-[minmax(0,1fr)_12rem]">
            <label class="flex flex-col gap-1">
              <span class="text-xs font-semibold text-n-slate-11">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.TITLE') }}
              </span>
              <input
                v-model="form.title"
                type="text"
                maxlength="120"
                class="!mb-0"
                :placeholder="t('OUTSIDER_NOVIDADES.EDITOR.TITLE_PLACEHOLDER')"
              />
            </label>
            <label class="flex flex-col gap-1">
              <span class="text-xs font-semibold text-n-slate-11">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.KIND') }}
              </span>
              <select
                v-model="form.kind"
                class="pl-2.5 !pr-8 !mb-0 bg-[right_-1.25rem_center]"
              >
                <option v-for="kind in KINDS" :key="kind" :value="kind">
                  {{ t(`OUTSIDER_NOVIDADES.KINDS.${kind.toUpperCase()}`) }}
                </option>
              </select>
            </label>
          </div>

          <div class="flex flex-col gap-1">
            <span class="text-xs font-semibold text-n-slate-11">
              {{ t('OUTSIDER_NOVIDADES.EDITOR.BODY') }}
            </span>
            <div
              class="overflow-hidden rounded-lg outline outline-1 -outline-offset-1 outline-n-weak"
            >
              <div
                class="flex gap-1 px-2 py-1 border-b border-n-weak bg-n-alpha-1"
              >
                <button
                  v-for="tool in tools"
                  :key="tool.label"
                  type="button"
                  class="flex items-center justify-center p-0 rounded size-8 text-n-slate-11 hover:bg-n-alpha-2"
                  :title="t(`OUTSIDER_NOVIDADES.EDITOR.TOOLS.${tool.label}`)"
                  @click="tool.run"
                >
                  <Icon :icon="tool.icon" class="size-4" />
                </button>
              </div>
              <textarea
                ref="bodyInput"
                v-model="form.body"
                rows="6"
                maxlength="5000"
                class="!h-auto !mb-0 !rounded-none !outline-none border-0 reset-base w-full p-3 text-sm bg-transparent text-n-slate-12"
                :placeholder="t('OUTSIDER_NOVIDADES.EDITOR.BODY_PLACEHOLDER')"
              />
            </div>
          </div>

          <div class="flex flex-col gap-1">
            <span class="text-xs font-semibold text-n-slate-11">
              {{ t('OUTSIDER_NOVIDADES.EDITOR.MEDIA') }}
            </span>
            <div class="flex flex-col gap-3 sm:flex-row">
              <div
                v-if="shownMedia.url"
                class="relative overflow-hidden rounded-lg w-full sm:w-52 h-32 shrink-0"
              >
                <NovidadeMedia
                  :url="shownMedia.url"
                  :media-kind="shownMedia.kind"
                  :kind="form.kind"
                  fit="cover"
                />
                <button
                  type="button"
                  class="absolute flex items-center justify-center p-0 text-white rounded-full top-1.5 end-1.5 size-7 bg-[rgba(10,12,16,0.50)] hover:bg-[rgba(10,12,16,0.70)]"
                  :title="t('OUTSIDER_NOVIDADES.EDITOR.MEDIA_REMOVE')"
                  @click="removeMedia"
                >
                  <Icon icon="i-lucide-trash-2" class="size-3.5" />
                </button>
              </div>
              <button
                type="button"
                class="flex flex-col items-center justify-center flex-1 gap-1 p-4 text-sm border-2 border-dashed rounded-lg min-h-[8rem] text-n-slate-11"
                :class="
                  dragging ? 'border-n-teal-9 bg-n-teal-3' : 'border-n-slate-6'
                "
                @click="fileInput?.click()"
                @dragover.prevent="dragging = true"
                @dragleave="dragging = false"
                @drop.prevent="onDrop"
              >
                <Icon icon="i-lucide-image-plus" class="size-5" />
                {{ t('OUTSIDER_NOVIDADES.EDITOR.MEDIA_DROP') }}
                <span class="text-xs text-n-slate-10">
                  {{ t('OUTSIDER_NOVIDADES.EDITOR.MEDIA_HINT') }}
                </span>
              </button>
              <input
                ref="fileInput"
                type="file"
                class="hidden"
                :accept="MEDIA_TYPES.join(',')"
                @change="
                  takeFile($event.target.files?.[0]);
                  $event.target.value = '';
                "
              />
            </div>
          </div>

          <div class="flex flex-col gap-1">
            <span class="text-xs font-semibold text-n-slate-11">
              {{ t('OUTSIDER_NOVIDADES.EDITOR.ACTION') }}
            </span>
            <div class="grid gap-3 sm:grid-cols-[12rem_minmax(0,1fr)]">
              <input
                v-model="form.action_label"
                type="text"
                maxlength="40"
                class="!mb-0"
                :placeholder="t('OUTSIDER_NOVIDADES.OPEN_SCREEN')"
              />
              <div class="flex items-center gap-2">
                <span
                  class="flex-1 min-w-0 px-3 py-2 text-sm truncate rounded-lg bg-n-alpha-1 text-n-slate-11"
                >
                  {{
                    form.action_path ||
                    t('OUTSIDER_NOVIDADES.EDITOR.ACTION_NONE')
                  }}
                </span>
                <button
                  type="button"
                  class="onov-btn onov-btn--sm"
                  @click="pick(null, 'route')"
                >
                  <Icon icon="i-lucide-crosshair" class="size-3.5" />
                  {{ t('OUTSIDER_NOVIDADES.EDITOR.ACTION_PICK') }}
                </button>
                <button
                  v-if="form.action_path"
                  type="button"
                  class="onov-btn onov-btn--sm"
                  @click="form.action_path = ''"
                >
                  <Icon icon="i-lucide-x" class="size-3.5" />
                </button>
              </div>
            </div>
          </div>
        </div>

        <div class="flex flex-col gap-4">
          <div
            class="flex flex-col gap-3 p-4 rounded-xl bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
          >
            <span class="text-xs font-semibold text-n-slate-11">
              {{ t('OUTSIDER_NOVIDADES.EDITOR.AUDIENCE') }}
            </span>
            <div class="flex flex-wrap gap-2">
              <button
                type="button"
                class="onov-chip"
                :class="{ 'is-on': everyone }"
                @click="form.audience_profile_ids = []"
              >
                {{ t('OUTSIDER_NOVIDADES.EDITOR.EVERYONE') }}
              </button>
              <button
                v-for="profile in profiles"
                :key="profile.id"
                type="button"
                class="onov-chip"
                :class="{
                  'is-on': form.audience_profile_ids.includes(profile.id),
                }"
                @click="toggleProfile(profile.id)"
              >
                <Icon
                  v-if="form.audience_profile_ids.includes(profile.id)"
                  icon="i-lucide-check"
                  class="size-3.5"
                />
                {{ profile.name }}
              </button>
            </div>

            <span class="pt-1 text-xs font-semibold text-n-slate-11">
              {{ t('OUTSIDER_NOVIDADES.EDITOR.PERIOD') }}
            </span>
            <div class="grid grid-cols-2 gap-2">
              <label class="flex flex-col gap-1 text-xs text-n-slate-10">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.FROM') }}
                <input v-model="form.starts_on" type="date" class="!mb-0" />
              </label>
              <label class="flex flex-col gap-1 text-xs text-n-slate-10">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.UNTIL') }}
                <input v-model="form.ends_on" type="date" class="!mb-0" />
              </label>
            </div>
            <p class="mb-0 text-xs text-n-slate-10">
              {{ t('OUTSIDER_NOVIDADES.EDITOR.PERIOD_HINT') }}
            </p>

            <span class="pt-1 text-xs font-semibold text-n-slate-11">
              {{ t('OUTSIDER_NOVIDADES.EDITOR.HOW') }}
            </span>
            <label class="flex items-start gap-2 text-sm text-n-slate-12">
              <input
                v-model="form.show_popup"
                type="radio"
                :value="true"
                class="mt-1"
              />
              {{ t('OUTSIDER_NOVIDADES.EDITOR.HOW_POPUP') }}
            </label>
            <label class="flex items-start gap-2 text-sm text-n-slate-12">
              <input
                v-model="form.show_popup"
                type="radio"
                :value="false"
                class="mt-1"
              />
              {{ t('OUTSIDER_NOVIDADES.EDITOR.HOW_PAGE') }}
            </label>
            <label class="flex items-start gap-2 text-sm text-n-slate-12">
              <input v-model="form.pinned" type="checkbox" class="mt-1" />
              {{ t('OUTSIDER_NOVIDADES.EDITOR.PINNED') }}
            </label>
          </div>

          <div
            v-if="!isNew"
            class="flex flex-col gap-2 p-4 rounded-xl bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
          >
            <button
              v-if="!confirmDelete"
              type="button"
              class="onov-btn onov-btn--danger"
              @click="confirmDelete = true"
            >
              <Icon icon="i-lucide-trash-2" class="size-4" />
              {{ t('OUTSIDER_NOVIDADES.EDITOR.DELETE') }}
            </button>
            <template v-else>
              <p class="mb-0 text-sm text-n-slate-11">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.DELETE_CONFIRM') }}
              </p>
              <div class="flex gap-2">
                <button
                  type="button"
                  class="onov-btn"
                  @click="confirmDelete = false"
                >
                  {{ t('OUTSIDER_NOVIDADES.PICKER.CANCEL') }}
                </button>
                <button
                  type="button"
                  class="onov-btn onov-btn--danger"
                  @click="destroy"
                >
                  {{ t('OUTSIDER_NOVIDADES.EDITOR.DELETE') }}
                </button>
              </div>
            </template>
          </div>
        </div>
      </div>

      <!-- ===== Passo a passo ===== -->
      <div v-else-if="tab === 'steps'" class="flex flex-col max-w-4xl gap-3">
        <p class="mb-0 text-sm text-n-slate-11">
          {{ t('OUTSIDER_NOVIDADES.EDITOR.STEPS_HINT') }}
        </p>
        <div
          v-for="(step, index) in form.steps"
          :key="index"
          class="flex gap-3 p-4 rounded-xl bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
        >
          <span
            class="flex items-center justify-center text-sm font-semibold text-white rounded-full size-8 shrink-0 bg-n-brand"
          >
            {{ index + 1 }}
          </span>
          <div class="flex flex-col flex-1 min-w-0 gap-3">
            <div class="flex flex-col gap-1">
              <span class="text-xs font-semibold text-n-slate-11">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.STEP_WHERE') }}
              </span>
              <div class="flex flex-wrap items-center gap-2">
                <span
                  class="flex items-center flex-1 min-w-[12rem] gap-1.5 px-3 py-2 text-sm rounded-lg bg-n-alpha-1"
                  :class="step.anchor ? 'text-n-slate-12' : 'text-n-slate-10'"
                >
                  <Icon
                    :icon="
                      step.anchor ? 'i-lucide-target' : 'i-lucide-square-dashed'
                    "
                    class="size-4 shrink-0"
                  />
                  <span class="truncate">
                    {{
                      step.anchor?.label ||
                      t('OUTSIDER_NOVIDADES.EDITOR.STEP_NO_ANCHOR')
                    }}
                  </span>
                  <span
                    v-if="step.route"
                    class="truncate text-xs text-n-slate-10 ms-auto"
                  >
                    {{
                      t('OUTSIDER_NOVIDADES.EDITOR.STEP_SCREEN', {
                        path: step.route,
                      })
                    }}
                  </span>
                </span>
                <button
                  type="button"
                  class="onov-btn onov-btn--sm"
                  @click="pick(index)"
                >
                  <Icon icon="i-lucide-crosshair" class="size-3.5" />
                  {{ t('OUTSIDER_NOVIDADES.EDITOR.STEP_PICK') }}
                </button>
                <div class="relative">
                  <button
                    type="button"
                    class="onov-btn onov-btn--sm"
                    @click="openMenuChoices(index)"
                  >
                    <Icon icon="i-lucide-menu" class="size-3.5" />
                    {{ t('OUTSIDER_NOVIDADES.EDITOR.STEP_MENU') }}
                  </button>
                  <div
                    v-if="menuFor === index"
                    class="absolute z-20 flex flex-col py-1 mt-1 overflow-y-auto shadow-lg end-0 w-60 max-h-72 rounded-xl bg-n-solid-2 outline outline-1 outline-n-weak"
                  >
                    <p
                      v-if="!menuChoices.length"
                      class="p-3 mb-0 text-xs text-n-slate-10"
                    >
                      {{ t('OUTSIDER_NOVIDADES.EDITOR.STEP_MENU_EMPTY') }}
                    </p>
                    <button
                      v-for="choice in menuChoices"
                      :key="choice.anchor.selector"
                      type="button"
                      class="px-3 py-2 text-sm text-start text-n-slate-12 hover:bg-n-alpha-2"
                      @click="chooseMenu(index, choice)"
                    >
                      {{ choice.label }}
                    </button>
                  </div>
                </div>
                <button
                  v-if="step.anchor"
                  type="button"
                  class="onov-btn onov-btn--sm"
                  :title="t('OUTSIDER_NOVIDADES.EDITOR.STEP_CLEAR')"
                  @click="clearAnchor(index)"
                >
                  <Icon icon="i-lucide-x" class="size-3.5" />
                </button>
              </div>
            </div>
            <label class="flex flex-col gap-1">
              <span class="text-xs font-semibold text-n-slate-11">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.STEP_TITLE') }}
              </span>
              <input
                v-model="step.title"
                type="text"
                maxlength="120"
                class="!mb-0"
              />
            </label>
            <label class="flex flex-col gap-1">
              <span class="text-xs font-semibold text-n-slate-11">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.STEP_TEXT') }}
              </span>
              <textarea
                v-model="step.text"
                rows="2"
                maxlength="1000"
                class="!h-auto !mb-0"
              />
            </label>
          </div>
          <div class="flex flex-col gap-1">
            <button
              type="button"
              class="flex items-center justify-center p-0 rounded size-8 text-n-slate-11 hover:bg-n-alpha-2 disabled:opacity-30"
              :disabled="index === 0"
              @click="moveStep(index, -1)"
            >
              <Icon icon="i-lucide-arrow-up" class="size-4" />
            </button>
            <button
              type="button"
              class="flex items-center justify-center p-0 rounded size-8 text-n-slate-11 hover:bg-n-alpha-2 disabled:opacity-30"
              :disabled="index === form.steps.length - 1"
              @click="moveStep(index, 1)"
            >
              <Icon icon="i-lucide-arrow-down" class="size-4" />
            </button>
            <button
              type="button"
              class="flex items-center justify-center p-0 rounded size-8 text-n-ruby-11 hover:bg-n-ruby-3"
              @click="removeStep(index)"
            >
              <Icon icon="i-lucide-trash-2" class="size-4" />
            </button>
          </div>
        </div>
        <button
          type="button"
          class="self-start onov-btn"
          :disabled="form.steps.length >= 15"
          @click="addStep"
        >
          <Icon icon="i-lucide-plus" class="size-4" />
          {{ t('OUTSIDER_NOVIDADES.EDITOR.STEP_ADD') }}
        </button>
      </div>

      <!-- ===== Quem viu ===== -->
      <div v-else class="flex flex-col max-w-3xl gap-4">
        <p v-if="isNew" class="mb-0 text-sm text-n-slate-11">
          {{ t('OUTSIDER_NOVIDADES.EDITOR.VIEWS_UNSAVED') }}
        </p>
        <template v-else>
          <div
            class="flex flex-col gap-3 p-4 rounded-xl bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
          >
            <div class="flex items-center">
              <span class="font-semibold text-n-slate-12">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.VIEWS_TITLE') }}
              </span>
              <span class="text-sm ms-auto text-n-slate-11">
                {{
                  t('OUTSIDER_NOVIDADES.EDITOR.VIEWS_COUNT', {
                    seen: seenCount,
                    total: people.length,
                  })
                }}
              </span>
            </div>
            <div class="h-2 overflow-hidden rounded-full bg-n-alpha-2">
              <div
                class="h-full rounded-full bg-n-brand"
                :style="{ width: `${seenPct}%` }"
              />
            </div>
            <button
              type="button"
              class="self-start onov-btn onov-btn--sm"
              :disabled="draft.detail?.status !== 'published'"
              @click="resetViews"
            >
              <Icon icon="i-lucide-rotate-ccw" class="size-3.5" />
              {{ t('OUTSIDER_NOVIDADES.EDITOR.RESET') }}
            </button>
            <p class="mb-0 text-xs text-n-slate-10">
              {{ t('OUTSIDER_NOVIDADES.EDITOR.RESET_HINT') }}
            </p>
          </div>
          <ul
            class="flex flex-col p-0 m-0 list-none rounded-xl bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
          >
            <li
              v-for="person in people"
              :key="person.id"
              class="flex items-center gap-3 px-4 py-2.5 text-sm border-b border-n-weak last:border-b-0"
            >
              <Icon
                :icon="
                  person.seen
                    ? 'i-lucide-circle-check'
                    : 'i-lucide-circle-dashed'
                "
                class="size-4 shrink-0"
                :class="person.seen ? 'text-n-teal-11' : 'text-n-slate-9'"
              />
              <span class="flex-1 min-w-0 truncate text-n-slate-12">{{
                person.name
              }}</span>
              <span v-if="person.tour_done" class="text-xs text-n-teal-11">
                {{ t('OUTSIDER_NOVIDADES.EDITOR.VIEWS_TOUR') }}
              </span>
              <span class="text-xs text-n-slate-10">
                {{
                  person.seen
                    ? formatDateTime(person.seen_at)
                    : t('OUTSIDER_NOVIDADES.EDITOR.VIEWS_MISSING')
                }}
              </span>
            </li>
          </ul>
        </template>
      </div>
    </div>
  </section>
</template>
