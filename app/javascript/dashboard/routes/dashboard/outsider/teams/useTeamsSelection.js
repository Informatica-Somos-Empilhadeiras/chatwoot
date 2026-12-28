// OUTSIDER: selecionar mensagens de uma conversa do Teams para encaminhar (TeamsForwardDialog) ou baixar os arquivos delas
// num .zip. Vale para a conversa no computador e no celular (useTeamsChat).
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { downloadZip, startDownload } from './teamsMedia';

export const canForward = message =>
  !!message?.graph_id && !message.deleted && message.status === 'sent';

export const useTeamsSelection = (thread, items) => {
  const { t } = useI18n();
  const selecting = ref(false);
  const selected = ref([]);
  const forwardIds = ref(null);
  const zipping = ref(false);

  // um álbum tem várias mensagens numa linha só: marca e desmarca todas juntas
  const groupIds = row =>
    row.group.filter(canForward).map(message => message.id);
  const isSelected = row => {
    const ids = groupIds(row);
    return ids.length > 0 && ids.every(id => selected.value.includes(id));
  };
  const toggleSelect = row => {
    const ids = groupIds(row);
    if (!ids.length) return;
    selected.value = isSelected(row)
      ? selected.value.filter(id => !ids.includes(id))
      : [...new Set([...selected.value, ...ids])];
  };
  const startSelect = row => {
    selecting.value = true;
    selected.value = [];
    if (row) toggleSelect(row);
  };
  const cancelSelect = () => {
    selecting.value = false;
    selected.value = [];
  };
  // no modo seleção, clicar no balão marca/desmarca (e não abre foto, link, citação...)
  const onRowClick = (event, row) => {
    if (!selecting.value) return;
    event.preventDefault();
    event.stopPropagation();
    toggleSelect(row);
  };

  const filesOf = messages =>
    messages.flatMap(message =>
      (message.attachments || [])
        .filter(item => item.download_url)
        .map(item => ({
          message_id: message.id,
          index: item.index,
          url: item.download_url,
        }))
    );
  const selectedFiles = computed(() =>
    filesOf(items.value.filter(({ id }) => selected.value.includes(id)))
  );

  const downloadFiles = async list => {
    if (!list.length || zipping.value) return;
    if (list.length === 1) {
      startDownload(list[0].url);
      return;
    }
    zipping.value = true;
    try {
      await downloadZip(
        thread.id,
        list.map(({ message_id, index }) => ({ message_id, index }))
      );
      useAlert(
        t('OUTSIDER_TEAMS_AREA.SELECT.ZIP_STARTED', { count: list.length })
      );
    } catch {
      useAlert(t('OUTSIDER_TEAMS_AREA.ZIP_ERROR'));
    } finally {
      zipping.value = false;
    }
  };

  const downloadSelected = () => downloadFiles(selectedFiles.value);

  const openForward = ids => {
    const list = ids.filter(id =>
      canForward(items.value.find(item => item.id === id))
    );
    if (list.length) forwardIds.value = list;
  };
  const onForwarded = () => {
    forwardIds.value = null;
    cancelSelect();
  };

  return {
    selecting,
    selected,
    selectedFiles,
    forwardIds,
    zipping,
    groupIds,
    isSelected,
    startSelect,
    cancelSelect,
    onRowClick,
    filesOf,
    downloadFiles,
    downloadSelected,
    openForward,
    onForwarded,
  };
};
