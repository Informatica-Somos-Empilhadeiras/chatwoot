// OUTSIDER: a linha embaixo do nome no topo de uma conversa do Teams: a equipe do canal, a presença da pessoa (Disponível,
// Ocupado...) ou quantas pessoas há no grupo.
import { computed, onBeforeUnmount, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { presenceOf, presenceStyle, watchPresence } from './presenceStore';

export const useThreadSubtitle = props => {
  const { t } = useI18n();

  let stopPresence = null;
  watch(
    () => props.thread.peer_id,
    id => {
      stopPresence?.();
      stopPresence = id ? watchPresence([id]) : null;
    },
    { immediate: true }
  );
  onBeforeUnmount(() => stopPresence?.());

  const presenceText = computed(() => {
    const style = presenceStyle(props.thread.peer_id);
    if (!style) return '';
    const info = presenceOf(props.thread.peer_id);
    const base = t(`OUTSIDER_TEAMS_AREA.PRESENCE.${style.key}`);
    if (info?.activity === 'InAMeeting')
      return `${base} · ${t('OUTSIDER_TEAMS_AREA.PRESENCE.IN_MEETING')}`;
    if (info?.activity === 'InACall')
      return `${base} · ${t('OUTSIDER_TEAMS_AREA.PRESENCE.IN_CALL')}`;
    return base;
  });

  const subtitle = computed(() => {
    const { thread } = props;
    if (thread.kind === 'channel')
      return t('OUTSIDER_TEAMS_AREA.CHANNEL_OF', {
        team: thread.team_name || '',
      });
    if (thread.chat_type === 'oneOnOne')
      return presenceText.value || t('OUTSIDER_TEAMS_AREA.CHAT_1_1');
    if (thread.chat_type === 'meeting')
      return t('OUTSIDER_TEAMS_AREA.CHAT_MEETING');
    return t('OUTSIDER_TEAMS_AREA.CHAT_GROUP', { count: thread.members_count });
  });

  return { presenceText, subtitle };
};
