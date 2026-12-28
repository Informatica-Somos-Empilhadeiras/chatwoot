<script setup>
// OUTSIDER (Teams com jeito de WhatsApp): o topo verde de uma conversa do Teams no celular: voltar, foto (ou # do canal),
// nome e, embaixo, a equipe, a presença ou quantas pessoas há. Procurar na conversa e as opções à direita. `title` e
// `hint` trocam o nome quando uma publicação está aberta sozinha com as respostas.
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { onClickOutside } from '@vueuse/core';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import PresenceDot from '../PresenceDot.vue';
import { useThreadSubtitle } from '../useThreadSubtitle';
import { nameColor } from './teamColors';

const props = defineProps({
  thread: { type: Object, required: true },
  title: { type: String, default: '' },
  hint: { type: String, default: '' },
});
const emit = defineEmits(['back', 'search', 'select']);

const { t } = useI18n();
const { presenceText, subtitle } = useThreadSubtitle(props);

const isChannel = computed(() => props.thread.kind === 'channel');
const isOneToOne = computed(() => props.thread.chat_type === 'oneOnOne');
const line = computed(() => {
  if (props.hint) return props.hint;
  if (isChannel.value)
    return t('OUTSIDER_TEAMS_AREA.PHONE.TEAM_OF', {
      team: props.thread.team_name || '',
    });
  return subtitle.value;
});

const menuOpen = ref(false);
const menuBox = ref(null);
onClickOutside(menuBox, () => {
  menuOpen.value = false;
});
const select = () => {
  menuOpen.value = false;
  emit('select');
};
</script>

<template>
  <header
    class="flex items-center gap-2 text-white shrink-0 tms-phone-top tms-phone-bar"
  >
    <button
      type="button"
      class="tms-phone-icon -me-1.5"
      :aria-label="t('OUTSIDER_TEAMS_AREA.BACK')"
      data-testid="teams-phone-back"
      @click="emit('back')"
    >
      <Icon icon="i-lucide-chevron-left" class="size-7" />
    </button>
    <span v-if="isChannel" class="tms-phone-face is-channel">
      <Icon icon="i-lucide-hash" class="size-5" />
    </span>
    <span v-else-if="isOneToOne" class="relative shrink-0">
      <Avatar
        :name="thread.title || '?'"
        :src="thread.peer_photo || ''"
        :size="40"
        rounded-full
      />
      <PresenceDot
        v-if="presenceText"
        :user-id="thread.peer_id"
        :size="12"
        class="absolute -end-0.5 -bottom-0.5"
      />
    </span>
    <span
      v-else
      class="tms-phone-face"
      :style="{ background: nameColor(thread.title) }"
    >
      <Icon
        :icon="
          thread.chat_type === 'meeting' ? 'i-lucide-video' : 'i-lucide-users'
        "
        class="size-5"
      />
    </span>
    <span class="flex-1 min-w-0">
      <b class="block text-[17px] font-semibold leading-tight truncate">
        {{ title || thread.title || t('OUTSIDER_TEAMS_AREA.UNTITLED') }}
      </b>
      <small class="block mt-0.5 text-[13px] truncate text-white/80">
        {{ line }}
      </small>
    </span>
    <button
      type="button"
      class="tms-phone-icon"
      :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.FIND')"
      data-testid="teams-phone-find"
      @click="emit('search')"
    >
      <Icon icon="i-lucide-search" class="size-[22px]" />
    </button>
    <span ref="menuBox" class="relative -ms-2">
      <button
        type="button"
        class="tms-phone-icon"
        :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.OPTIONS')"
        data-testid="teams-phone-chat-menu"
        @click="menuOpen = !menuOpen"
      >
        <Icon icon="i-lucide-ellipsis-vertical" class="size-[22px]" />
      </button>
      <ul v-if="menuOpen" class="tms-phone-menu">
        <li>
          <button type="button" @click="select">
            <Icon icon="i-lucide-list-checks" class="size-5" />
            {{ t('OUTSIDER_TEAMS_AREA.SELECT.BUTTON') }}
          </button>
        </li>
        <li>
          <a
            :href="thread.web_url"
            target="_blank"
            rel="noopener noreferrer"
            @click="menuOpen = false"
          >
            <Icon icon="i-lucide-external-link" class="size-5" />
            {{ t('OUTSIDER_TEAMS_AREA.OPEN_IN_TEAMS') }}
          </a>
        </li>
      </ul>
    </span>
  </header>
</template>
