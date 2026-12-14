// OUTSIDER (Agenda e contatos): as ações que se repetem na Agenda, na página da pessoa e da empresa e no painel do
// contato no chat: Ligar (com o Registrar depois), Abrir conversa (abre, reabre ou cria), Avisar no WhatsApp (mensagem
// pronta que a pessoa confere e envia; nunca sai sozinha) e os links para a pessoa, a empresa e o documento do ERP.
import { reactive } from 'vue';
import { useRouter, useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { callWithContext, DOC_KINDS } from './contactLog';

export const PEOPLE_ROUTE = 'outsider_people';
export const PERSON_ROUTE = 'outsider_person';
export const COMPANIES_ROUTE = 'outsider_companies';
export const COMPANY_ROUTE = 'outsider_company';

// "Avisar no WhatsApp" (WhatsappNoticeDialog, montado em OutsiderGlobal.vue)
export const whatsappNotice = reactive({ request: null });
export const askWhatsappNotice = contact => {
  whatsappNotice.request = { contact, at: Date.now() };
};

export const useContactActions = () => {
  const router = useRouter();
  const route = useRoute();
  const { t } = useI18n();
  const accountId = () => route.params.accountId;

  const call = (number, context = {}) => {
    const error = callWithContext(number, context);
    if (error) useAlert(t(`OUTSIDER_VOICE.PHONE.ERRORS.${error}`));
    return !error;
  };

  const openConversation = async contact => {
    if (!contact?.id) return;
    try {
      const { data } = await AgendaAPI.openConversation(contact.id);
      if (data.action !== 'opened')
        useAlert(
          t(`OUTSIDER_AGENDA.CONVERSATION.${data.action.toUpperCase()}`)
        );
      router.push(
        frontendURL(`accounts/${accountId()}/conversations/${data.display_id}`)
      );
    } catch (error) {
      useAlert(
        error?.response?.data?.error === 'no_inbox'
          ? t('OUTSIDER_AGENDA.CONVERSATION.NO_INBOX')
          : t('OUTSIDER_AGENDA.CONVERSATION.FAILED')
      );
    }
  };

  const personRoute = (id, query) => ({
    name: PERSON_ROUTE,
    params: { accountId: accountId(), contactId: id },
    query,
  });

  // from: a pessoa de onde veio (botão "Voltar para <pessoa>" na empresa)
  const companyRoute = (empresa, codigo, from) => ({
    name: COMPANY_ROUTE,
    params: { accountId: accountId(), company: empresa, code: codigo },
    query: from ? { from: from.id, from_name: from.name } : undefined,
  });

  const docRoute = (kind, empresa, numero) => ({
    name: 'outsider_erp',
    params: {
      accountId: accountId(),
      tab: DOC_KINDS[kind]?.tab || 'orcamentos',
    },
    query: { open: `${empresa}:${numero}` },
  });

  // ?negocio= abre o negócio na lista do CRM (OpportunityList)
  const dealRoute = id => ({
    name: 'outsider_crm',
    params: { accountId: accountId(), tab: 'opportunities' },
    query: id ? { negocio: id } : undefined,
  });

  return {
    call,
    openConversation,
    askWhatsappNotice,
    personRoute,
    companyRoute,
    docRoute,
    dealRoute,
  };
};
