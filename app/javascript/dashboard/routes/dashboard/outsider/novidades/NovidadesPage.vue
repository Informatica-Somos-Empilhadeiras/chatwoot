<script setup>
// OUTSIDER: página Novidades (menu Atendimento). Todos veem o histórico do próprio perfil, com as novas marcadas, os
// filtros por tipo e os passos a passo para rever. O administrador também vê os rascunhos, quantos viram e edita.
import { computed, onMounted, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import Icon from 'next/icon/Icon.vue';
import NovidadeMedia from './NovidadeMedia.vue';
import {
  API,
  KINDS,
  NOVIDADES_EDIT_ROUTE,
  novidadesState,
  loadNovidades,
  markSeen,
  startTour,
} from './novidadesStore';
import { formatBody, formatDay, kindStyle } from './format';
import { absolutePath } from './anchors';
import { useStepAccess } from './useStepAccess';

const props = defineProps({
  accountId: { type: [String, Number], required: true },
});

const { t } = useI18n();
const router = useRouter();
const { allowedSteps } = useStepAccess();

const filter = ref('all');
const managed = ref([]);
const loading = ref(false);
const expanded = ref(null);

const admin = computed(() => novidadesState.admin);

const load = async () => {
  loading.value = true;
  await loadNovidades(Number(props.accountId), { force: true });
  if (novidadesState.admin) {
    try {
      const { data } = await API.list({ manage: true });
      managed.value = data.items || [];
    } catch {
      managed.value = [];
    }
  }
  loading.value = false;
};
onMounted(load);
watch(() => props.accountId, load);

// administrador: os rascunhos também (com o "visto por"); os outros, a própria lista
const source = computed(() => {
  if (!admin.value) return novidadesState.items;
  const own = Object.fromEntries(
    novidadesState.items.map(row => [row.id, row])
  );
  return managed.value.map(row => ({ ...row, ...(own[row.id] || {}) }));
});

const items = computed(() =>
  source.value.filter(row => {
    if (filter.value === 'all') return true;
    if (filter.value === 'fresh') return row.fresh;
    return row.kind === filter.value;
  })
);
const withTours = computed(() =>
  source.value.filter(
    row => allowedSteps(row).length && row.status === 'published'
  )
);
const freshCount = computed(() => novidadesState.unseen);

const edit = id =>
  router.push({
    name: NOVIDADES_EDIT_ROUTE,
    params: { accountId: props.accountId, id: id || 'nova' },
  });

const open = row => {
  expanded.value = expanded.value === row.id ? null : row.id;
  if (row.fresh && row.status === 'published') markSeen(row);
};

const showWhere = row => {
  markSeen(row);
  startTour(row);
};

const openAction = row =>
  router.push(absolutePath(props.accountId, row.action_path)).catch(() => {});
</script>

<template>
  <section class="flex flex-col w-full h-full overflow-y-auto bg-n-background">
    <div class="w-full max-w-6xl px-4 py-6 mx-auto sm:px-8">
      <header class="flex flex-wrap items-end gap-3 mb-5">
        <div class="me-auto">
          <p class="mb-0 text-sm text-n-slate-11">
            {{ t('OUTSIDER_NOVIDADES.PAGE.KICKER') }}
          </p>
          <h1 class="mb-0 text-2xl font-semibold text-n-slate-12">
            {{ t('OUTSIDER_NOVIDADES.PAGE.TITLE') }}
          </h1>
        </div>
        <div class="flex flex-wrap gap-2">
          <button
            type="button"
            class="onov-chip"
            :class="{ 'is-on': filter === 'all' }"
            @click="filter = 'all'"
          >
            {{ t('OUTSIDER_NOVIDADES.PAGE.ALL') }}
          </button>
          <button
            type="button"
            class="onov-chip"
            :class="{ 'is-on': filter === 'fresh' }"
            @click="filter = 'fresh'"
          >
            {{ t('OUTSIDER_NOVIDADES.PAGE.FRESH', { count: freshCount }) }}
          </button>
          <button
            v-for="kind in KINDS"
            :key="kind"
            type="button"
            class="onov-chip"
            :class="{ 'is-on': filter === kind }"
            @click="filter = kind"
          >
            {{ t(`OUTSIDER_NOVIDADES.KINDS.${kind.toUpperCase()}`) }}
          </button>
        </div>
        <button
          v-if="admin"
          type="button"
          class="onov-btn onov-btn--primary"
          @click="edit()"
        >
          <Icon icon="i-lucide-plus" class="size-4" />
          {{ t('OUTSIDER_NOVIDADES.PAGE.NEW') }}
        </button>
      </header>

      <div class="grid gap-6 lg:grid-cols-[minmax(0,1fr)_20rem]">
        <div class="flex flex-col gap-3">
          <p
            v-if="!loading && !items.length"
            class="p-8 mb-0 text-center rounded-xl text-n-slate-11 bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
          >
            {{ t('OUTSIDER_NOVIDADES.PAGE.EMPTY') }}
          </p>
          <article
            v-for="row in items"
            :key="row.id"
            class="flex flex-col gap-4 p-3 sm:flex-row rounded-xl bg-n-solid-1 outline outline-1 -outline-offset-1"
            :class="row.fresh ? 'outline-n-teal-6' : 'outline-n-weak'"
          >
            <button
              type="button"
              class="p-0 overflow-hidden rounded-lg shrink-0 w-full sm:w-44 h-36 sm:h-28"
              @click="open(row)"
            >
              <NovidadeMedia
                :url="row.media_url"
                :media-kind="row.media_kind"
                :kind="row.kind"
                fit="cover"
              />
            </button>
            <div class="flex flex-col flex-1 min-w-0 gap-1">
              <div class="flex flex-wrap items-center gap-2">
                <span
                  class="px-2 py-0.5 text-xs font-semibold rounded-full"
                  :class="kindStyle(row.kind).tag"
                >
                  {{ t(`OUTSIDER_NOVIDADES.KINDS.${row.kind.toUpperCase()}`) }}
                </span>
                <span
                  v-if="row.status === 'draft'"
                  class="px-2 py-0.5 text-xs font-semibold rounded-full bg-n-alpha-2 text-n-slate-11"
                >
                  {{ t('OUTSIDER_NOVIDADES.PAGE.DRAFT') }}
                </span>
                <span
                  v-else-if="row.fresh"
                  class="px-2 py-0.5 text-xs font-semibold text-white rounded-full bg-n-ruby-9"
                >
                  {{ t('OUTSIDER_NOVIDADES.PAGE.NEW_TAG') }}
                </span>
                <Icon
                  v-if="row.pinned"
                  icon="i-lucide-pin"
                  class="size-3.5 text-n-slate-10"
                />
                <span class="text-xs ms-auto text-n-slate-10">
                  {{ formatDay(row.published_at || row.created_at) }}
                </span>
              </div>
              <button
                type="button"
                class="p-0 text-start text-base font-semibold text-n-slate-12 hover:underline"
                @click="open(row)"
              >
                {{ row.title }}
              </button>
              <div
                class="text-sm text-n-slate-11 onov-body"
                :class="{ 'line-clamp-2': expanded !== row.id }"
                v-html="formatBody(row.body)"
              />
              <div class="flex flex-wrap items-center gap-2 pt-1">
                <button
                  v-if="allowedSteps(row).length"
                  type="button"
                  class="onov-btn onov-btn--sm"
                  @click="showWhere(row)"
                >
                  <Icon icon="i-lucide-play" class="size-3.5" />
                  {{ t('OUTSIDER_NOVIDADES.SHOW_WHERE') }}
                </button>
                <button
                  v-if="row.action_path"
                  type="button"
                  class="onov-btn onov-btn--sm"
                  @click="openAction(row)"
                >
                  {{ row.action_label || t('OUTSIDER_NOVIDADES.OPEN_SCREEN') }}
                </button>
                <span
                  v-if="admin && row.seen_count !== undefined"
                  class="flex items-center gap-1 text-xs ms-auto text-n-slate-10"
                >
                  <Icon icon="i-lucide-eye" class="size-3.5" />
                  {{
                    t('OUTSIDER_NOVIDADES.PAGE.SEEN_BY', {
                      count: row.seen_count,
                    })
                  }}
                </span>
                <button
                  v-if="admin"
                  type="button"
                  class="onov-btn onov-btn--sm"
                  :class="{ 'ms-auto': row.seen_count === undefined }"
                  @click="edit(row.id)"
                >
                  <Icon icon="i-lucide-pencil" class="size-3.5" />
                  {{ t('OUTSIDER_NOVIDADES.PAGE.EDIT') }}
                </button>
              </div>
            </div>
          </article>
        </div>

        <aside class="flex flex-col gap-3">
          <div
            class="p-4 rounded-xl bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
          >
            <h2 class="mb-2 text-sm font-semibold text-n-slate-12">
              {{ t('OUTSIDER_NOVIDADES.PAGE.TOURS') }}
            </h2>
            <p v-if="!withTours.length" class="mb-0 text-sm text-n-slate-11">
              {{ t('OUTSIDER_NOVIDADES.PAGE.NO_TOURS') }}
            </p>
            <button
              v-for="row in withTours"
              :key="row.id"
              type="button"
              class="flex items-center w-full gap-2 px-0 py-2 text-sm border-b text-start text-n-slate-12 border-n-weak last:border-b-0 hover:text-n-teal-11"
              @click="showWhere(row)"
            >
              <span class="flex-1 min-w-0">
                {{ row.title }}
                <span class="text-n-slate-10">
                  ·
                  {{
                    t('OUTSIDER_NOVIDADES.PAGE.STEPS', {
                      count: allowedSteps(row).length,
                    })
                  }}
                </span>
              </span>
              <Icon
                :icon="
                  row.tour_done ? 'i-lucide-circle-check' : 'i-lucide-play'
                "
                class="size-4 shrink-0 text-n-teal-11"
              />
            </button>
            <p class="mt-2 mb-0 text-xs text-n-slate-10">
              {{ t('OUTSIDER_NOVIDADES.PAGE.TOURS_HINT') }}
            </p>
          </div>
        </aside>
      </div>
    </div>
  </section>
</template>
