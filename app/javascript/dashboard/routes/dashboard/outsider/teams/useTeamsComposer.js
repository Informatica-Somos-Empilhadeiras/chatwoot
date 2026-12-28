// OUTSIDER: o que a caixa de escrever da área Teams faz, igual no computador (TeamsComposer) e no celular
// (phone/TeamsPhoneComposer): o texto, os anexos (até 5; a partir de 5 fotos elas vão em lote, para uma pasta), emoji onde está o cursor, "@"
// com a lista de pessoas e colar imagem.
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { QUICK } from './batches/batchStore';
import { watchPresence } from './presenceStore';

export const MAX_FILES = 5;
const MAX_SIZE = 25 * 1024 * 1024;
const MAX_HEIGHT = 180;

const isMediaFile = file => /^(image|video)\//.test(file.type);
// o que vai para a pasta de fotos: elas e o relatório em PDF
const isForFolder = file =>
  isMediaFile(file) || file.type === 'application/pdf';

const fold = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();

const pad = n => String(n).padStart(2, '0');
// imagem colada (Ctrl+V / print) chega como "image.png": ganha nome com data e hora para não repetir no OneDrive
const pastedName = (file, index) => {
  const now = new Date();
  const ext = (file.type.split('/')[1] || 'png').replace('jpeg', 'jpg');
  const stamp = `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}-${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`;
  return `imagem-${stamp}${index ? `-${index + 1}` : ''}.${ext}`;
};

// input: a caixa de texto; loadMembers: quem dá para @mencionar, [{ id, name }] (pedido no primeiro "@")
// props: disabled, isSending, replyingTo e batches (a tela sabe mandar em lote)
export const useTeamsComposer = (props, emit, { input, loadMembers }) => {
  const { t } = useI18n();
  const text = ref('');
  const files = ref([]);

  const resize = () => {
    const el = input.value;
    if (!el) return;
    el.style.height = 'auto';
    el.style.height = `${Math.min(el.scrollHeight, MAX_HEIGHT)}px`;
  };
  onMounted(resize);
  // no celular não abre o teclado: só tocar no campo (responsive/keyboard.js)
  const focus = () => nextTick(() => input.value?.focus());

  // troca um pedaço do texto e deixa o cursor depois do que entrou
  const replaceRange = (start, end, value) => {
    text.value = text.value.slice(0, start) + value + text.value.slice(end);
    nextTick(() => {
      const caret = start + value.length;
      input.value?.focus();
      input.value?.setSelectionRange(caret, caret);
      resize();
    });
  };
  const insertEmoji = ({ emoji }) => {
    const el = input.value;
    const start = el ? el.selectionStart : text.value.length;
    replaceRange(start, el ? el.selectionEnd : start, emoji);
  };

  // ---------- @menção ----------
  const members = ref(null);
  const mention = ref(null); // { start, query }
  const mentionIndex = ref(0);

  const suggestions = computed(() => {
    if (!mention.value || !members.value) return [];
    const query = fold(mention.value.query);
    return members.value
      .filter(person => {
        const name = fold(person.name);
        return (
          name.startsWith(query) ||
          name.split(/\s+/).some(part => part.startsWith(query))
        );
      })
      .slice(0, 6);
  });

  const ensureMembers = async () => {
    if (members.value) return;
    members.value = [];
    try {
      members.value = (await loadMembers()) || [];
    } catch {
      members.value = [];
    }
  };
  // presença só das pessoas que aparecem na lista do "@"
  let stopPresence = null;
  watch(suggestions, list => {
    stopPresence?.();
    stopPresence = list.length
      ? watchPresence(list.map(person => person.id))
      : null;
  });
  onBeforeUnmount(() => stopPresence?.());

  // "@" no começo ou depois de espaço, sem espaço duplo até o cursor
  const findMention = () => {
    const el = input.value;
    if (!el) return null;
    const before = text.value.slice(0, el.selectionStart);
    const match = before.match(/(^|\s)@([^\s@]*(?: [^\s@]+)?)$/);
    if (!match) return null;
    return { start: before.length - match[2].length - 1, query: match[2] };
  };
  const checkMention = () => {
    mention.value = findMention();
    mentionIndex.value = 0;
    if (mention.value) ensureMembers();
  };
  const closeMention = () => {
    mention.value = null;
  };
  const pickMention = person => {
    if (!mention.value || !input.value) return;
    const { start } = mention.value;
    replaceRange(start, input.value.selectionStart, `@${person.name} `);
    closeMention();
  };
  // setas, Enter e Esc com a lista do "@" aberta; true: a tecla já foi usada
  const onMentionKey = event => {
    const list = suggestions.value;
    if (list.length) {
      if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
        const step = event.key === 'ArrowDown' ? 1 : -1;
        mentionIndex.value =
          (mentionIndex.value + step + list.length) % list.length;
        event.preventDefault();
        return true;
      }
      if ((event.key === 'Enter' || event.key === 'Tab') && !event.shiftKey) {
        pickMention(list[mentionIndex.value]);
        event.preventDefault();
        return true;
      }
    }
    if (event.key === 'Escape' && mention.value) {
      closeMention();
      event.preventDefault();
      return true;
    }
    return false;
  };

  // ---------- anexos ----------
  // miniatura das imagens escolhidas/coladas antes de mandar
  const previews = new WeakMap();
  const previewOf = file => {
    if (!file.type?.startsWith('image/')) return '';
    if (!previews.has(file)) previews.set(file, URL.createObjectURL(file));
    return previews.get(file);
  };
  const dropPreview = file => {
    if (previews.has(file)) URL.revokeObjectURL(previews.get(file));
    previews.delete(file);
  };
  const removeFile = index => {
    files.value.splice(index, 1).forEach(dropPreview);
  };
  const clear = () => {
    files.value.forEach(dropPreview);
    text.value = '';
    files.value = [];
    nextTick(resize);
  };

  // fotos e vídeos em lote: a tela abre a grade de escolha (TeamsBatchPicker), com o texto já escrito como legenda
  const sendInBatch = list => emit('photos', { files: list, text: text.value });

  // anexar pelo clipe, colando (Ctrl+V) ou soltando arquivos na conversa (addFiles é chamado pela tela do chat/canal)
  const addFiles = list => {
    if (props.disabled) return;
    const chosen = Array.from(list || []).filter(Boolean);
    if (!chosen.length) return;
    const together = [...files.value, ...chosen];
    if (
      props.batches &&
      together.length > QUICK &&
      together.every(isForFolder) &&
      together.some(isMediaFile)
    ) {
      files.value.forEach(dropPreview);
      files.value = [];
      sendInBatch(together);
      return;
    }
    const fitting = chosen.filter(file => file.size <= MAX_SIZE);
    if (fitting.length < chosen.length)
      useAlert(t('OUTSIDER_TEAMS_AREA.ERRORS.FILE_TOO_BIG'));
    if (files.value.length + fitting.length > MAX_FILES)
      useAlert(
        t('OUTSIDER_TEAMS_AREA.ERRORS.TOO_MANY_FILES', { n: MAX_FILES })
      );
    files.value = [...files.value, ...fitting].slice(0, MAX_FILES);
    focus();
  };
  const onPaste = event => {
    const pasted = Array.from(event.clipboardData?.items || [])
      .filter(item => item.kind === 'file')
      .map(item => item.getAsFile())
      .filter(Boolean);
    if (!pasted.length) return;
    event.preventDefault();
    addFiles(
      pasted.map((file, index) =>
        file.type.startsWith('image/') &&
        /^image\.\w+$/i.test(file.name || 'image.png')
          ? new File([file], pastedName(file, index), { type: file.type })
          : file
      )
    );
  };

  // ---------- resposta e envio ----------
  const quoteText = computed(() => {
    const message = props.replyingTo;
    if (!message) return '';
    if (message.subject && message.content)
      return `${message.subject} · ${message.content}`;
    return (
      message.subject ||
      message.content ||
      (message.attachments || []).map(item => item.name).join(', ')
    );
  });

  const canSend = computed(
    () =>
      !props.disabled &&
      !props.isSending &&
      (!!text.value.trim() || files.value.length > 0)
  );
  const send = () => {
    if (!canSend.value) return;
    closeMention();
    emit('send', { content: text.value.trim(), files: files.value });
    clear();
  };
  const onInput = () => {
    resize();
    checkMention();
  };

  return {
    text,
    files,
    focus,
    clear,
    insertEmoji,
    suggestions,
    mentionIndex,
    checkMention,
    closeMention,
    pickMention,
    onMentionKey,
    previewOf,
    removeFile,
    addFiles,
    sendInBatch,
    onPaste,
    quoteText,
    canSend,
    send,
    onInput,
  };
};
