<script setup>
// OUTSIDER: os Canais (caixas de entrada) no painel de Conversas: o logo de cada um (WhatsApp, site, e-mail...), o nome e
// as não lidas, com o atalho para configurar os canais no título. Muitos canais: os primeiros e "Ver todos".
// Os itens vêm do grupo "Channels" do menu de Conversas do Chatwoot (menuItems do Sidebar.vue).
import { computed } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { channelBadge } from 'dashboard/helper/outsider/channelBadge';
import { isShowingAll, toggleShowAll } from './navState';
import { shortCount } from './navCounts';

const props = defineProps({
  group: { type: Object, required: true },
  activeItem: { type: Object, default: null },
  countOf: { type: Function, required: true },
  // Configurações > Caixas de entrada, quando a pessoa pode abrir
  manageTo: { type: Object, default: null },
});

const emit = defineEmits(['navigate']);

const LIMIT = 6;

const { t } = useI18n();
const store = useStore();

const inboxOf = item => {
  const id = Number(item.to?.params?.inbox_id);
  return id ? store.getters['inboxes/getInbox'](id) : null;
};

const channels = computed(() =>
  props.group.items.map(item => {
    const badge = channelBadge(inboxOf(item)) || channelBadge({});
    const white = badge?.kind === 'whatsapp';
    return {
      item,
      icon: badge?.icon || 'i-lucide-inbox',
      white,
      style: white
        ? { background: '#fff', color: badge.color }
        : { background: badge?.color || '#64748B', color: '#fff' },
    };
  })
);

const isActive = channel => channel.item === props.activeItem;
const long = computed(() => channels.value.length > LIMIT + 1);
const showAll = computed(() => isShowingAll(props.group.name));
const shown = computed(() => {
  if (showAll.value || !long.value) return channels.value;
  const first = channels.value.slice(0, LIMIT);
  const active = channels.value.find(isActive);
  if (active && !first.includes(active)) first.push(active);
  return first;
});
</script>

<template>
  <section class="min-w-0" data-nav-group="Channels">
    <h3 class="onav-sec">
      <span class="onav-label">{{ group.label }}</span>
      <RouterLink
        v-if="manageTo"
        v-tooltip.top="t('OUTSIDER_NAV.MANAGE_CHANNELS')"
        :to="manageTo"
        class="onav-sec-btn"
        :aria-label="t('OUTSIDER_NAV.MANAGE_CHANNELS')"
        @click="emit('navigate')"
      >
        <span class="i-lucide-sliders-horizontal size-3.5" />
      </RouterLink>
    </h3>
    <ul class="onav-gl">
      <li v-for="channel in shown" :key="channel.item.name" class="onav-li">
        <RouterLink
          :to="channel.item.to"
          :title="channel.item.label"
          class="onav-leaf onav-ch"
          :class="{ on: isActive(channel) }"
          :aria-current="isActive(channel) ? 'page' : undefined"
          @click="emit('navigate')"
        >
          <span
            class="onav-logo"
            :class="{ 'is-white': channel.white }"
            :style="channel.style"
          >
            <span :class="channel.icon" />
          </span>
          <span class="onav-label">{{ channel.item.label }}</span>
          <span v-if="countOf(channel.item)" class="onav-n">
            {{ shortCount(countOf(channel.item)) }}
          </span>
        </RouterLink>
      </li>
      <li v-if="long" class="onav-li">
        <button
          type="button"
          class="onav-more"
          @click="toggleShowAll(group.name)"
        >
          {{
            showAll
              ? t('OUTSIDER_NAV.SHOW_LESS')
              : t('OUTSIDER_NAV.SHOW_ALL', { count: channels.length })
          }}
        </button>
      </li>
    </ul>
  </section>
</template>
