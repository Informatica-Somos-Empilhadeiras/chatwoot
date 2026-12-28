// OUTSIDER: endereço fixo para a imagem de uma mensagem, que o navegador guarda (no servidor, Outsider::Pictures).
// O endereço do anexo é um redirecionamento que muda a cada 5 minutos: a mesma foto era baixada de novo sempre que a
// conversa era aberta. O anexo em si não muda: quem baixa ou encaminha continua usando o endereço de sempre.
const REDIRECT =
  /\/rails\/active_storage\/blobs\/redirect\/([^/]+)\/([^/?#]+)$/;

export const pictureUrl = url =>
  String(url || '').replace(REDIRECT, '/outsider/fotos/$1/original/$2');
