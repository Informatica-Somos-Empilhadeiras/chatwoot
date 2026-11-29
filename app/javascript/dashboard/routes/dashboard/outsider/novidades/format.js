// OUTSIDER: texto das Novidades (markdown simples: negrito, itálico, listas e links, sem HTML) e datas
import MessageFormatter from 'shared/helpers/MessageFormatter';

export const formatBody = text =>
  text ? new MessageFormatter(String(text)).formattedMessage : '';

export const formatDay = iso => {
  if (!iso) return '';
  const date = new Date(iso.length === 10 ? `${iso}T12:00:00` : iso);
  return date.toLocaleDateString('pt-BR', { day: 'numeric', month: 'long' });
};

export const formatDateTime = iso =>
  iso
    ? new Date(iso).toLocaleString('pt-BR', {
        day: '2-digit',
        month: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
      })
    : '';

// cor de cada tipo (pílula e fundo da imagem quando não há imagem)
export const KIND_STYLE = {
  novidade: {
    tag: 'bg-n-teal-3 text-n-teal-11',
    hero: 'from-[#0f7a3b] via-[#1aa35a] to-[#7fd1a0]',
    icon: 'i-lucide-sparkles',
  },
  melhoria: {
    tag: 'bg-n-blue-3 text-n-blue-11',
    hero: 'from-[#3e63dd] via-[#5b7cf0] to-[#9eb1ff]',
    icon: 'i-lucide-trending-up',
  },
  correcao: {
    tag: 'bg-n-amber-3 text-n-amber-11',
    hero: 'from-[#c2410c] via-[#e0682f] to-[#ffb381]',
    icon: 'i-lucide-wrench',
  },
  aviso: {
    tag: 'bg-n-ruby-3 text-n-ruby-11',
    hero: 'from-[#c62a2f] via-[#e5484d] to-[#ff9592]',
    icon: 'i-lucide-megaphone',
  },
};

export const kindStyle = kind => KIND_STYLE[kind] || KIND_STYLE.novidade;
