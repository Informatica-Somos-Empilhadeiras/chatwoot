// OUTSIDER: o que a lista da área Teams faz no computador (TeamsList) e no celular (phone/TeamsPhoneList): a busca, as
// citações primeiro, os canais agrupados por equipe, as equipes recolhidas e a presença de quem está na lista. A busca de
// conversas também acha as pessoas da empresa com quem ainda não há conversa (colleagues).
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { watchPresence } from './presenceStore';
import { foldText } from './helpers';
import { useColleagues } from './useColleagues';

// props.threads: a lista; search: ref com o texto da busca
export const useTeamsList = (props, search) => {
  const { t } = useI18n();
  const route = useRoute();

  // citações primeiro (mantendo a ordem entre si)
  const mentionsFirst = list =>
    [...list].sort(
      (a, b) => (b.mention_count ? 1 : 0) - (a.mention_count ? 1 : 0)
    );

  const filtered = computed(() => {
    const term = foldText(search.value.trim());
    // conversa aberta pela "Nova conversa" só entra na lista depois da primeira mensagem, como no WhatsApp
    const shown = props.threads.filter(
      thread => thread.kind === 'channel' || thread.last_message_at
    );
    const list = !term
      ? shown
      : shown.filter(thread =>
          [thread.title, thread.team_name, thread.last_message_preview].some(
            text => foldText(text).includes(term)
          )
        );
    return mentionsFirst(list);
  });

  const { people, isLoading: isSearchingPeople } = useColleagues(search, {
    min: 2,
    enabled: () => props.kind === 'chat' && props.status === 'active',
  });
  // quem já tem conversa aparece em cima, na própria conversa
  const colleagues = computed(() => {
    const listed = new Set(filtered.value.map(thread => thread.peer_id));
    return people.value.filter(person => !listed.has(person.id));
  });

  // canais: [{ team, items, unread, mentions }]; equipes com citação primeiro, depois em ordem alfabética
  const teams = computed(() => {
    const groups = {};
    filtered.value.forEach(thread => {
      const team = thread.team_name || t('OUTSIDER_TEAMS_AREA.TEAM_FALLBACK');
      (groups[team] ||= []).push(thread);
    });
    const sum = (items, key) =>
      items.reduce((total, item) => total + (item[key] || 0), 0);
    return Object.keys(groups)
      .sort((a, b) => a.localeCompare(b))
      .map(team => ({
        team,
        id: groups[team][0].team_id,
        items: mentionsFirst(
          groups[team].sort((a, b) =>
            (a.title || '').localeCompare(b.title || '')
          )
        ),
        unread: sum(groups[team], 'unread_count'),
        mentions: sum(groups[team], 'mention_count'),
      }))
      .sort((a, b) => (b.mentions ? 1 : 0) - (a.mentions ? 1 : 0));
  });

  // presença das pessoas dos chats 1:1 que estão na lista
  let stopPresence = null;
  watch(
    () =>
      props.threads
        .map(thread => thread.peer_id)
        .filter(Boolean)
        .join(','),
    () => {
      stopPresence?.();
      const ids = props.threads.map(thread => thread.peer_id).filter(Boolean);
      stopPresence = ids.length ? watchPresence(ids) : null;
    },
    { immediate: true }
  );

  // ---------- equipes recolhidas (lembradas neste navegador, por conta) ----------
  const collapsedKey = computed(
    () => `outsider_teams_collapsed_${route.params.accountId}`
  );
  const readCollapsed = () => {
    try {
      return JSON.parse(localStorage.getItem(collapsedKey.value) || '[]');
    } catch {
      return [];
    }
  };
  const collapsed = ref(readCollapsed());
  watch(collapsedKey, () => {
    collapsed.value = readCollapsed();
  });
  const saveCollapsed = () => {
    try {
      localStorage.setItem(collapsedKey.value, JSON.stringify(collapsed.value));
    } catch {
      // sem localStorage só não lembra
    }
  };
  const isCollapsed = team => collapsed.value.includes(team);
  const toggleTeam = team => {
    collapsed.value = isCollapsed(team)
      ? collapsed.value.filter(item => item !== team)
      : [...collapsed.value, team];
    saveCollapsed();
  };
  const allCollapsed = computed(
    () =>
      teams.value.length > 0 &&
      teams.value.every(group => isCollapsed(group.team))
  );
  const toggleAll = () => {
    collapsed.value = allCollapsed.value
      ? []
      : teams.value.map(group => group.team);
    saveCollapsed();
  };
  // buscando, tudo aberto (senão o resultado some dentro da equipe recolhida)
  const showItems = group => search.value.trim() || !isCollapsed(group.team);
  onBeforeUnmount(() => stopPresence?.());

  return {
    filtered,
    colleagues,
    isSearchingPeople,
    teams,
    isCollapsed,
    toggleTeam,
    allCollapsed,
    toggleAll,
    showItems,
  };
};
