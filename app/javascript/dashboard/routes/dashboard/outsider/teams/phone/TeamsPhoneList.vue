<script setup>
// OUTSIDER (Teams com jeito de WhatsApp): a lista da área Teams no celular. Topo verde com câmera, busca e opções, e as
// abas Conversas (pessoas e grupos) e Equipes. Cada equipe é um bloco com a cor e a borda dela, e os canais ficam dentro,
// como os grupos de uma comunidade do WhatsApp. Câmera: tira a foto e escolhe para quem é tocando na conversa.
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { onClickOutside } from '@vueuse/core';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PresenceDot from '../PresenceDot.vue';
import TeamsColleagueRow from '../TeamsColleagueRow.vue';
import { presenceStyle } from '../presenceStore';
import { TEAMS_ROUTE } from '../teamsStore';
import { listTime } from '../helpers';
import { useTeamsList } from '../useTeamsList';
import { onAppBack } from '../../app/nativeApp';
import { openKeyboard } from '../../responsive/keyboard';
import { initials, nameColor, teamColors, teamStyle } from './teamColors';
import { pendingPhotos, takePendingPhotos } from './pendingPhotos';

const props = defineProps({
  threads: { type: Array, default: () => [] },
  kind: { type: String, default: 'chat' },
  routeKind: { type: String, default: 'chats' },
  isLoading: { type: Boolean, default: false },
  status: { type: String, default: null },
  unreadChats: { type: Number, default: 0 },
  unreadChannels: { type: Number, default: 0 },
  // { id da equipe: quantas pessoas }
  teamSizes: { type: Object, default: () => ({}) },
  // id da pessoa da empresa cujo chat está abrindo
  openingId: { type: String, default: null },
});
const emit = defineEmits(['open', 'settings', 'newChat', 'start']);

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const search = ref('');
const searching = ref(false);
const searchInput = ref(null);
const {
  filtered,
  colleagues,
  isSearchingPeople,
  teams,
  toggleTeam,
  allCollapsed,
  toggleAll,
  showItems,
} = useTeamsList(props, search);

const colors = computed(() => teamColors(teams.value.map(({ team }) => team)));

const tabs = computed(() => [
  {
    key: 'chats',
    icon: 'i-lucide-message-circle',
    label: t('OUTSIDER_TEAMS_AREA.PHONE.CHATS'),
    count: props.unreadChats,
  },
  {
    key: 'channels',
    icon: 'i-lucide-users',
    label: t('OUTSIDER_TEAMS_AREA.PHONE.TEAMS'),
    count: props.unreadChannels,
  },
]);
const goTab = routeKind =>
  router.push({
    name: TEAMS_ROUTE,
    params: { accountId: route.params.accountId, kind: routeKind },
  });

// ---------- busca ----------
const openSearch = () => {
  searching.value = true;
  nextTick(() => openKeyboard(searchInput.value));
};
const closeSearch = () => {
  searching.value = false;
  search.value = '';
};

// ---------- opções ----------
const menuOpen = ref(false);
const menuBox = ref(null);
onClickOutside(menuBox, () => {
  menuOpen.value = false;
});
const menuItems = computed(() =>
  [
    props.kind === 'channel' &&
      teams.value.length > 1 && {
        key: 'toggle',
        label: allCollapsed.value
          ? t('OUTSIDER_TEAMS_AREA.EXPAND_ALL')
          : t('OUTSIDER_TEAMS_AREA.COLLAPSE_ALL'),
        run: toggleAll,
      },
    {
      key: 'settings',
      label:
        props.kind === 'channel'
          ? t('OUTSIDER_TEAMS_AREA.PICK_CHANNELS')
          : t('OUTSIDER_TEAMS_AREA.PHONE.SETTINGS'),
      run: () => emit('settings'),
    },
  ].filter(Boolean)
);
const runMenu = item => {
  menuOpen.value = false;
  item.run();
};

// ---------- câmera: a foto espera a pessoa escolher a conversa ----------
const cameraInput = ref(null);
const choosing = computed(() => pendingPhotos.files.length > 0);
const onPhoto = event => {
  pendingPhotos.files = Array.from(event.target.files || []);
  event.target.value = '';
};
const cancelPhoto = () => takePendingPhotos();

// voltar do celular: fecha a busca, a escolha ou o menu antes de sair da tela
let stopBack = null;
const closeMenu = () => {
  menuOpen.value = false;
};
const layer = computed(() => {
  if (menuOpen.value) return closeMenu;
  if (searching.value) return closeSearch;
  if (choosing.value) return cancelPhoto;
  return null;
});
watch(layer, close => {
  stopBack?.();
  stopBack = close ? onAppBack(close) : null;
});
onBeforeUnmount(() => stopBack?.());

// "Ana: chegou a peça" -> nome em destaque; "Você: ..." no chat com uma pessoa vira o ✓ do WhatsApp
const previewOf = thread => {
  const text = thread.last_message_preview || '';
  const match = text.match(/^([^:]{1,40}): (.*)$/s);
  if (!match) return { text };
  const mine = match[1] === t('OUTSIDER_TEAMS_AREA.YOU');
  if (thread.chat_type === 'oneOnOne')
    return mine ? { mine: true, text: match[2] } : { text };
  return { who: match[1], text: match[2] };
};

const teamInfo = group =>
  [
    t(
      'OUTSIDER_TEAMS_AREA.PHONE.CHANNELS_COUNT',
      { count: group.items.length },
      group.items.length
    ),
    props.teamSizes[group.id]
      ? t(
          'OUTSIDER_TEAMS_AREA.PHONE.PEOPLE_COUNT',
          { count: props.teamSizes[group.id] },
          props.teamSizes[group.id]
        )
      : '',
  ]
    .filter(Boolean)
    .join(' · ');
</script>

<template>
  <aside class="relative flex flex-col min-h-0 tms-phone">
    <header class="text-white shrink-0 tms-phone-top">
      <div
        v-if="searching"
        class="flex items-center gap-1 px-2 h-14"
        data-testid="teams-phone-search"
      >
        <button
          type="button"
          class="tms-phone-icon"
          :aria-label="t('OUTSIDER_TEAMS_AREA.BACK')"
          @click="closeSearch"
        >
          <Icon icon="i-lucide-arrow-left" class="size-6" />
        </button>
        <input
          ref="searchInput"
          v-model="search"
          type="search"
          enterkeyhint="search"
          class="flex-1 min-w-0 !m-0 !px-4 !h-10 !border-0 !rounded-full !bg-white/15 !text-base !text-white placeholder:!text-white/70 !outline-none !shadow-none"
          :placeholder="t('OUTSIDER_TEAMS_AREA.SEARCH')"
        />
      </div>
      <div v-else-if="choosing" class="flex items-center gap-2 px-2 h-14">
        <button
          type="button"
          class="tms-phone-icon"
          :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.CANCEL')"
          @click="cancelPhoto"
        >
          <Icon icon="i-lucide-x" class="size-6" />
        </button>
        <span class="flex-1 text-lg font-semibold">
          {{ t('OUTSIDER_TEAMS_AREA.PHONE.SEND_PHOTO_TO') }}
        </span>
      </div>
      <div v-else class="flex items-center h-14 ps-4 pe-1">
        <h1
          class="flex items-center flex-1 gap-2 mb-0 text-[21px] font-bold !text-white"
        >
          {{ t('OUTSIDER_TEAMS_AREA.TITLE') }}
          <Spinner v-if="isLoading" :size="16" class="text-white/80" />
        </h1>
        <button
          v-if="status === 'active'"
          type="button"
          class="tms-phone-icon"
          :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.CAMERA')"
          @click="cameraInput?.click()"
        >
          <Icon icon="i-lucide-camera" class="size-6" />
        </button>
        <input
          ref="cameraInput"
          type="file"
          accept="image/*"
          capture="environment"
          class="hidden"
          @change="onPhoto"
        />
        <button
          type="button"
          class="tms-phone-icon"
          :aria-label="t('OUTSIDER_TEAMS_AREA.SEARCH')"
          data-testid="teams-phone-open-search"
          @click="openSearch"
        >
          <Icon icon="i-lucide-search" class="size-6" />
        </button>
        <span ref="menuBox" class="relative">
          <button
            type="button"
            class="tms-phone-icon"
            :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.OPTIONS')"
            data-testid="teams-phone-menu"
            @click="menuOpen = !menuOpen"
          >
            <Icon icon="i-lucide-ellipsis-vertical" class="size-6" />
          </button>
          <ul v-if="menuOpen" class="tms-phone-menu">
            <li v-for="item in menuItems" :key="item.key">
              <button type="button" @click="runMenu(item)">
                {{ item.label }}
              </button>
            </li>
          </ul>
        </span>
      </div>
      <nav class="flex">
        <button
          v-for="tab in tabs"
          :key="tab.key"
          type="button"
          class="tms-phone-tab"
          :class="{ 'is-on': routeKind === tab.key }"
          :data-testid="`teams-phone-tab-${tab.key}`"
          @click="goTab(tab.key)"
        >
          <Icon :icon="tab.icon" class="size-[18px]" />
          {{ tab.label }}
          <span v-if="tab.count">{{ tab.count > 99 ? '99+' : tab.count }}</span>
        </button>
      </nav>
    </header>

    <button
      v-if="status && status !== 'active'"
      type="button"
      class="flex items-center gap-2 px-4 py-2.5 text-sm text-start bg-n-amber-3 text-n-amber-11 shrink-0"
      @click="emit('settings')"
    >
      <Icon icon="i-lucide-refresh-cw" class="size-4 shrink-0" />
      {{
        status === 'reconnect'
          ? t('OUTSIDER_TEAMS_AREA.NEEDS_RECONNECT')
          : t('OUTSIDER_TEAMS_AREA.DISCONNECTED')
      }}
    </button>

    <div
      class="flex-1 min-h-0 overflow-y-auto"
      :class="
        kind === 'channel'
          ? 'bg-[#f4f6f5] dark:bg-n-background pb-3'
          : 'bg-n-solid-1 pt-1.5 pb-24'
      "
    >
      <template v-if="kind === 'chat'">
        <button
          v-for="thread in filtered"
          :key="thread.id"
          type="button"
          class="tms-phone-row"
          data-testid="teams-thread"
          @click="emit('open', thread)"
        >
          <span class="relative shrink-0">
            <Avatar
              v-if="thread.chat_type === 'oneOnOne'"
              :name="thread.title || '?'"
              :src="thread.peer_photo || ''"
              :size="50"
              rounded-full
            />
            <span
              v-else
              class="grid text-white rounded-full size-[50px] place-items-center"
              :style="{ background: nameColor(thread.title) }"
            >
              <Icon
                :icon="
                  thread.chat_type === 'meeting'
                    ? 'i-lucide-video'
                    : 'i-lucide-users'
                "
                class="size-6"
              />
            </span>
            <PresenceDot
              v-if="thread.peer_id && presenceStyle(thread.peer_id)"
              :user-id="thread.peer_id"
              :size="13"
              class="absolute -end-0.5 -bottom-0.5"
            />
          </span>
          <span class="tms-phone-row__main">
            <span class="flex items-baseline gap-2">
              <span class="tms-phone-row__name">
                {{ thread.title || t('OUTSIDER_TEAMS_AREA.UNTITLED') }}
              </span>
              <span
                class="tms-phone-row__time"
                :class="{ 'is-new': thread.unread_count }"
              >
                {{ listTime(thread.last_message_at, t) }}
              </span>
            </span>
            <span class="flex items-center gap-1.5 mt-0.5">
              <Icon
                v-if="previewOf(thread).mine"
                icon="i-lucide-check"
                class="size-4 shrink-0 text-n-slate-10"
              />
              <span class="tms-phone-row__text">
                <b v-if="previewOf(thread).who">{{
                  `${previewOf(thread).who}: `
                }}</b>
                {{ previewOf(thread).text }}
              </span>
              <span v-if="thread.mention_count" class="tms-phone-count">@</span>
              <span v-if="thread.unread_count" class="tms-phone-count">
                {{ thread.unread_count }}
              </span>
            </span>
          </span>
        </button>
        <template v-if="colleagues.length">
          <h2 class="px-4 pt-5 pb-1 mb-0 text-sm font-semibold text-n-slate-11">
            {{ t('OUTSIDER_TEAMS_AREA.NEW_CHAT.OTHERS') }}
          </h2>
          <TeamsColleagueRow
            v-for="person in colleagues"
            :key="person.id"
            phone
            :person="person"
            :is-opening="openingId === person.id"
            @pick="emit('start', $event)"
          />
        </template>
      </template>

      <template v-else>
        <section
          v-for="group in teams"
          :key="group.team"
          class="tms-team"
          :style="teamStyle(colors[group.team])"
          data-testid="teams-phone-team"
        >
          <button
            type="button"
            class="tms-team__head"
            :aria-expanded="!!showItems(group)"
            @click="toggleTeam(group.team)"
          >
            <span class="tms-team__logo">{{ initials(group.team) }}</span>
            <span class="flex-1 min-w-0">
              <b class="block text-base leading-tight truncate">
                {{ group.team }}
              </b>
              <small class="block mt-0.5 text-xs opacity-85">
                {{ teamInfo(group) }}
              </small>
            </span>
            <template v-if="!showItems(group)">
              <span v-if="group.mentions" class="tms-phone-count">@</span>
              <span v-if="group.unread" class="tms-phone-count">
                {{ group.unread }}
              </span>
            </template>
            <Icon
              icon="i-lucide-chevron-down"
              class="transition-transform size-5 shrink-0"
              :class="{ '-rotate-90': !showItems(group) }"
            />
          </button>
          <button
            v-for="thread in showItems(group) ? group.items : []"
            :key="thread.id"
            type="button"
            class="tms-phone-row"
            data-testid="teams-thread"
            @click="emit('open', thread)"
          >
            <span class="tms-team__hash">
              <Icon icon="i-lucide-hash" class="size-5" />
            </span>
            <span class="tms-phone-row__main">
              <span class="flex items-baseline gap-2">
                <span class="tms-phone-row__name">{{ thread.title }}</span>
                <span
                  class="tms-phone-row__time"
                  :class="{ 'is-new': thread.unread_count }"
                >
                  {{ listTime(thread.last_message_at, t) }}
                </span>
              </span>
              <span class="flex items-center gap-1.5 mt-0.5">
                <span class="tms-phone-row__text">
                  <b v-if="previewOf(thread).who">{{
                    `${previewOf(thread).who}: `
                  }}</b>
                  {{ previewOf(thread).text }}
                </span>
                <span v-if="thread.mention_count" class="tms-phone-count"
                  >@</span
                >
                <span v-if="thread.unread_count" class="tms-phone-count">
                  {{ thread.unread_count }}
                </span>
              </span>
            </span>
          </button>
        </section>
      </template>

      <p
        v-if="
          !isLoading &&
          !filtered.length &&
          !colleagues.length &&
          !isSearchingPeople
        "
        class="px-8 py-14 mb-0 text-sm text-center text-n-slate-11"
      >
        {{
          search
            ? t('OUTSIDER_TEAMS_AREA.NOTHING_FOUND')
            : kind === 'chat'
              ? t('OUTSIDER_TEAMS_AREA.EMPTY_CHATS')
              : t('OUTSIDER_TEAMS_AREA.EMPTY_CHANNELS')
        }}
      </p>
    </div>

    <button
      v-if="kind === 'chat' && status === 'active' && !searching"
      type="button"
      class="tms-phone-fab"
      :aria-label="t('OUTSIDER_TEAMS_AREA.NEW_CHAT.TITLE')"
      data-teams-new-chat-open
      @click="emit('newChat')"
    >
      <Icon icon="i-lucide-message-square-plus" class="size-6" />
    </button>
  </aside>
</template>
