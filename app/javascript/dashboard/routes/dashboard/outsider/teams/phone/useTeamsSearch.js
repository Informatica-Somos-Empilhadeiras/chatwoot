// OUTSIDER (Teams com jeito de WhatsApp): procurar dentro da conversa aberta. Começa pela mensagem mais nova; a seta para
// cima vai para as mais antigas e, quando acabam as que estão na tela, busca as páginas anteriores.
import { computed, ref, watch } from 'vue';

const MIN = 2;

const fold = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();

const searchable = message =>
  fold(
    [
      message.subject,
      message.content,
      ...(message.attachments || []).map(item => item.name),
    ].join(' ')
  );

export const useTeamsSearch = ({ items, loadUntil, highlight }) => {
  const isSearching = ref(false);
  const query = ref('');
  const current = ref(null);
  const isLooking = ref(false);

  // da mais nova para a mais antiga
  const matches = computed(() => {
    const text = fold(query.value.trim());
    if (text.length < MIN) return [];
    return items.value
      .filter(message => !message.deleted && searchable(message).includes(text))
      .map(message => message.id)
      .reverse();
  });
  const position = computed(() => matches.value.indexOf(current.value));

  const goTo = index => {
    const id = matches.value[index];
    if (!id) return;
    current.value = id;
    highlight(id);
  };
  const goNewer = () => goTo(position.value - 1);
  const goOlder = async () => {
    if (isLooking.value) return;
    const next = position.value + 1;
    if (next >= matches.value.length && query.value.trim().length >= MIN) {
      isLooking.value = true;
      await loadUntil(() => matches.value.length > next);
      isLooking.value = false;
    }
    goTo(next);
  };

  // enquanto digita, mostra a mais nova que combina
  let timer = null;
  watch(query, () => {
    clearTimeout(timer);
    timer = setTimeout(() => goTo(0), 350);
  });

  const openSearch = () => {
    isSearching.value = true;
  };
  const closeSearch = () => {
    clearTimeout(timer);
    isSearching.value = false;
    query.value = '';
    current.value = null;
  };

  return {
    isSearching,
    isLooking,
    query,
    matches,
    position,
    goNewer,
    goOlder,
    openSearch,
    closeSearch,
  };
};
