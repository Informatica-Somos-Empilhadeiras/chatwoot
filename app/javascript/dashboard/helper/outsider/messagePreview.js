// OUTSIDER: prévia da lista de conversas para contato, localização e edição do WhatsApp:
// "👤 Daniel", "📍 Somos - Matriz" e "✏️ texto novo" no lugar de "Contato: Nome: ...",
// "Localização: Latitude: ..." e "`Mensagem editada:` ...".
// Recebe a mensagem como vem da lista (snake_case).
import { contactCardsOf } from './contactCard';
import { locationPreview } from './location';

// edição que a Evolution manda como mensagem ("`Mensagem editada:` texto"), Entrega 21
const EDIT_PREFIX =
  /^\s*`(?:Mensagem editada|Edited Message|Mensaje editado):`\s*/;

export const outsiderPreview = message => {
  if (!message?.content || message.private) return null;
  const attributes = message.content_attributes || {};
  if (EDIT_PREFIX.test(message.content)) {
    return `✏️ ${message.content.replace(EDIT_PREFIX, '').trim()}`;
  }
  const location = locationPreview({
    content: message.content,
    contentAttributes: { outsiderLocation: attributes.outsider_location },
  });
  if (location) return location;

  const contacts = contactCardsOf({
    content: message.content,
    contentAttributes: { outsiderContacts: attributes.outsider_contacts },
  });
  if (!contacts?.cards.length) return null;
  const [first, ...others] = contacts.cards;
  return `👤 ${first.name}${others.length ? ` +${others.length}` : ''}`;
};

// as marcas de formatação do texto
const FENCE = /```[\w-]*/g;
const IMAGE = /!\[[^\]]*\]\([^)]*\)/g;
const LINK = /\[([^\]]+)\]\([^)\s]*\)/g;
const LINE_START = /^[ \t]*(?:#{1,6}|>|[-*+])[ \t]+/gm;
const CODE = /`([^`\n]+)`/g;
const EMPHASIS =
  /(^|[^\p{L}\p{N}*_~\\])([*_~]{1,2})(\S(?:[^\n]*?\S)?)\2(?![\p{L}\p{N}*_~])/gu;
const ESCAPED = /\\([\\`*_{}[\]()#+\-.!~>])/g;

// o texto da mensagem numa linha só, sem negrito, itálico, links e listas. É feito para cada linha da lista de conversas:
// não usa o leitor de markdown do balão, que pesa 280 KB e é lento para isso
export const plainPreview = text =>
  String(text || '')
    .replace(FENCE, '')
    .replace(IMAGE, '')
    .replace(LINK, '$1')
    .replace(LINE_START, '')
    .replace(CODE, '$1')
    .replace(EMPHASIS, '$1$3')
    .replace(EMPHASIS, '$1$3') // negrito com itálico dentro
    .replace(ESCAPED, '$1')
    .replace(/\s+/g, ' ')
    .trim();
