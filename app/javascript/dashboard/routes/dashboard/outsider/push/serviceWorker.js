// OUTSIDER (push no celular): o endereço do service worker. O "?v=" fez o celular largar a cópia velha que o Cloudflare
// e o navegador guardavam por 1 ano (o sw.js importa o outsider-push-sw.js com o mesmo "?v="). Desde então o servidor
// manda os dois sem cache e o aviso novo chega no próximo carregamento depois do build, sem mudar o "?v=".
// O pushHelper.js do Chatwoot e o pushDevice.js registram com o mesmo endereço e o mesmo updateViaCache: com valores
// diferentes, cada carregamento trocaria o registro e o navegador voltaria a usar o arquivo guardado.
export const SERVICE_WORKER_URL = '/sw.js?v=20261203';
export const SERVICE_WORKER_OPTIONS = { updateViaCache: 'none' };
