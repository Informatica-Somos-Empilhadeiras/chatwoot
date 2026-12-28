<script setup>
// OUTSIDER (nova conversa): escolher uma pessoa da empresa para conversar, mesmo sem nenhuma mensagem trocada antes. Entra
// no lugar da lista de conversas, como no WhatsApp: tela inteira no celular, coluna da esquerda no computador.
import { computed, onBeforeUnmount, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TeamsColleagueRow from './TeamsColleagueRow.vue';
import { useColleagues } from './useColleagues';
import { errorText } from './helpers';
import { onAppBack } from '../app/nativeApp';

const props = defineProps({
  phone: { type: Boolean, default: false },
  // id da pessoa cujo chat está abrindo
  openingId: { type: String, default: null },
});
const emit = defineEmits(['back', 'pick']);

const { t } = useI18n();
const search = ref('');
const input = ref(null);
const { people, hasMore, isLoading, error, reload } = useColleagues(search);

const note = computed(() => {
  if (isLoading.value && !people.value.length) return '';
  if (error.value) return errorText(error.value, t);
  if (!people.value.length) return t('OUTSIDER_TEAMS_AREA.NEW_CHAT.EMPTY');
  return hasMore.value ? t('OUTSIDER_TEAMS_AREA.NEW_CHAT.MORE') : '';
});

// no celular o teclado só abre quando a pessoa toca na busca
let stopBack = null;
onMounted(() => {
  stopBack = onAppBack(() => emit('back'));
  if (!props.phone) input.value?.focus();
});
onBeforeUnmount(() => stopBack?.());
</script>

<template>
  <aside
    class="flex flex-col min-h-0"
    :class="phone ? 'tms-phone bg-n-solid-1' : 'px-2.5'"
    data-teams-new-chat
    @keydown.esc.stop="emit('back')"
  >
    <header
      :class="phone ? 'text-white shrink-0 tms-phone-top' : 'pt-3.5 pb-3'"
    >
      <div class="flex items-center gap-1" :class="phone ? 'px-2 h-14' : ''">
        <button
          type="button"
          :class="
            phone
              ? 'tms-phone-icon'
              : 'grid rounded-full size-9 place-items-center shrink-0 text-n-slate-11 hover:bg-n-alpha-2'
          "
          :aria-label="t('OUTSIDER_TEAMS_AREA.BACK')"
          data-teams-new-chat-back
          @click="emit('back')"
        >
          <Icon
            icon="i-lucide-arrow-left"
            :class="phone ? 'size-6' : 'size-5'"
          />
        </button>
        <h2
          class="flex-1 mb-0 font-semibold"
          :class="phone ? 'text-[19px] !text-white' : 'text-lg text-n-slate-12'"
        >
          {{ t('OUTSIDER_TEAMS_AREA.NEW_CHAT.TITLE') }}
        </h2>
        <Spinner
          v-if="isLoading"
          :size="16"
          class="shrink-0 me-2"
          :class="phone ? 'text-white/80' : 'text-n-slate-10'"
        />
      </div>
      <label
        class="flex items-center gap-2"
        :class="
          phone
            ? 'h-10 px-4 mx-3 mb-3 rounded-full bg-white/15 text-white/80'
            : 'px-3 py-2.5 mx-1 mt-2 rounded-2xl bg-n-alpha-2 text-n-slate-10'
        "
      >
        <Icon icon="i-lucide-search" class="size-4 shrink-0" />
        <input
          ref="input"
          v-model="search"
          type="search"
          enterkeyhint="search"
          class="!m-0 !p-0 !border-0 !bg-transparent !h-auto !shadow-none w-full !outline-none"
          :class="
            phone
              ? '!text-base !text-white placeholder:!text-white/70'
              : 'text-sm text-n-slate-12'
          "
          :placeholder="t('OUTSIDER_TEAMS_AREA.NEW_CHAT.SEARCH')"
          data-teams-new-chat-search
        />
      </label>
    </header>

    <div class="flex-1 min-h-0 pb-4 overflow-y-auto">
      <TeamsColleagueRow
        v-for="person in people"
        :key="person.id"
        :person="person"
        :phone="phone"
        :is-opening="openingId === person.id"
        @pick="emit('pick', $event)"
      />
      <div
        v-if="note"
        class="flex flex-col items-center gap-3 px-8 py-6 text-sm text-center text-n-slate-11"
        data-teams-new-chat-note
      >
        {{ note }}
        <button
          v-if="error"
          type="button"
          class="px-4 py-2 font-semibold rounded-xl tms-soft"
          @click="reload"
        >
          {{ t('OUTSIDER_TEAMS_AREA.RETRY') }}
        </button>
      </div>
    </div>
  </aside>
</template>
