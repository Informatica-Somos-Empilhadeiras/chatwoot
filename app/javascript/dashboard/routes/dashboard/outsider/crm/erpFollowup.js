// OUTSIDER (consultores): negócio marcado como ganho ou perdido que tem orçamento do ERP dando o valor (erp_source)
// pergunta o que fazer com o orçamento no Mais Prático (ErpDealCloseDialog, montada em OutsiderGlobal.vue). Tudo é
// opcional: sem escolher, nada muda no ERP. Só aparece para quem pode gravar orçamento (gravação ligada) ou converter
// em OS na unidade do orçamento.
import { reactive } from 'vue';
import { erpState } from '../erp/erpStore';

export const erpFollowup = reactive({ request: null });

// o que a pessoa pode fazer no ERP: FECHADO, PERDIDO e CANCELADO pedem gravar orçamento; converter, a conversão
// liberada nesta unidade (Configurações > ERP e perfil de acesso)
export const erpFollowupActions = (status, company) => {
  const write = erpState.quoteWriteEnabled && erpState.canCreateQuote;
  if (status === 'lost') return write ? ['lost', 'cancel'] : [];
  const convert =
    erpState.canConvertQuote && erpState.orderCompanies.includes(company);
  return [write && 'close', convert && 'convert'].filter(Boolean);
};

export const askErpFollowup = opportunity => {
  const status = opportunity?.status;
  const source = opportunity?.erp_source;
  if (!['won', 'lost'].includes(status)) return false;
  if (source?.kind !== 'quote' || !source.number || !source.company)
    return false;
  if (!erpState.enabled) return false;
  if (!erpFollowupActions(status, source.company).length) return false;

  erpFollowup.request = {
    status,
    company: source.company,
    number: source.number,
    title: opportunity.title,
    contactId: opportunity.contact?.id || null,
    // o número que o Chatwoot mostra (o servidor acha a conversa do contato por ele)
    conversationId: opportunity.conversation_display_id || null,
    at: Date.now(),
  };
  return true;
};
