<script setup>
// OUTSIDER (visto no Teams): os ✓ de uma mensagem da própria pessoa (useTeamsSeen): relógio enquanto manda, ✓ entregue ao
// Teams, ✓✓ cinza quando parte do grupo viu e ✓✓ azul quando viram. No computador o nome de quem viu aparece ao passar o
// mouse; no celular, segurando a mensagem.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';

const props = defineProps({
  state: { type: String, default: 'sent' },
  names: { type: Array, default: () => [] },
});
const { t } = useI18n();

const icon = computed(
  () =>
    ({
      sending: 'i-lucide-clock',
      failed: 'i-lucide-circle-alert',
      sent: 'i-lucide-check',
    })[props.state] || 'i-lucide-check-check'
);
const label = computed(() => {
  if (props.state === 'sending') return t('OUTSIDER_TEAMS_AREA.SENDING');
  if (props.state === 'failed') return t('OUTSIDER_TEAMS_AREA.FAILED');
  if (props.state === 'sent') return t('OUTSIDER_TEAMS_AREA.SEEN.SENT');
  return t('OUTSIDER_TEAMS_AREA.SEEN.BY_NAMES', {
    names: props.names.join(', '),
  });
});
</script>

<template>
  <span
    class="tms-ticks"
    :class="{
      'is-seen': state === 'seen',
      '!text-n-ruby-11': state === 'failed',
    }"
    :title="label"
    :aria-label="label"
    :data-teams-ticks="state"
  >
    <Icon
      :icon="icon"
      :class="['sending', 'failed'].includes(state) ? 'size-3' : 'size-4'"
    />
  </span>
</template>
