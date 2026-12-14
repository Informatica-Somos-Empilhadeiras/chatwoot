<script setup>
// OUTSIDER: o que fica ativo em todas as telas do painel: avisos de transferência de conversa e a
// aparência da conta (favicon, título da aba, logo e papel de parede das conversas) e o acabamento
// das conversas no estilo WhatsApp/Telegram e o ajuste para celular e tablet.
import TransferNotices from './transfer/TransferNotices.vue';
// visualizador de documentos (PDF, Word, Excel, PowerPoint) dentro do Chatwoot
import FileViewer from 'dashboard/components-next/outsider/fileViewer/FileViewer.vue';
// aviso novo (push): pede para ativar neste aparelho e abre a conversa ao clicar no aviso
import PushBanner from './push/PushBanner.vue';
// OUTSIDER (push no celular): os passos para liberar as notificações neste aparelho (abre quando a ativação falha)
import PushHelp from './push/PushHelp.vue';
// botão do telefone no canto inferior esquerdo (computador e tablet; no celular fica na barra de baixo)
import PhoneFab from './voice/PhoneFab.vue';
// Novidades: janela ao entrar, passo a passo com foco e o "Escolher na tela" do editor
import NovidadesGlobal from './novidades/NovidadesGlobal.vue';
// CRM: negócio ganho ou perdido com orçamento do ERP pergunta o que fazer com o orçamento (fechar, converter, perder)
import ErpDealCloseDialog from './crm/components/ErpDealCloseDialog.vue';
// Agenda: "Registrar este contato" (abre sozinho quando acaba uma ligação feita pela Agenda, pessoa ou negócio) e
// "Avisar no WhatsApp" (mensagem pronta antes de ligar do número da central)
import ContactLogDialog from './agenda/ContactLogDialog.vue';
import WhatsappNoticeDialog from './agenda/WhatsappNoticeDialog.vue';
import { useAccountBranding } from './branding/useAccountBranding';
// perfis de acesso: o que o perfil não abre volta para a tela inicial dele (técnico: Meu telefone)
import { useAccessGuard } from './access/useAccessGuard';
// item Teams do menu e as não lidas (só para quem conectou o próprio Teams)
import { watch } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { startTeamsUpdates } from './teams/teamsStore';
// blocos Microsoft e Google do menu (Outlook, OneDrive, Agenda): quem está conectado e as não lidas do e-mail
import { startAppsUpdates } from './apps/appsStore';
// o que a pessoa pode fazer com o ERP (menu Ordens de serviço e bloco ERP na conversa)
import { loadErpStatus } from './erp/erpStore';
// visual das conversas no estilo WhatsApp/Telegram (balões com rabinho, modo seleção)
import 'dashboard/components-next/outsider/whatsappLook/whatsappLook.css';
// celular e tablet: altura real da tela com o teclado, painel do contato e arrastar no toque
import { useOutsiderResponsive } from './responsive/useOutsiderResponsive';
import './responsive/responsive.css';
// cores da identidade visual da Somos Empilhadeiras
import './responsive/brand.css';

useAccountBranding();
useOutsiderResponsive();
useAccessGuard();

const currentAccountId = useMapGetter('getCurrentAccountId');
watch(currentAccountId, id => id && startTeamsUpdates(id), { immediate: true });
watch(currentAccountId, id => id && startAppsUpdates(id), { immediate: true });
watch(currentAccountId, id => id && loadErpStatus(id), { immediate: true });
</script>

<template>
  <TransferNotices />
  <FileViewer />
  <PushBanner />
  <PushHelp />
  <PhoneFab />
  <NovidadesGlobal />
  <ErpDealCloseDialog />
  <ContactLogDialog />
  <WhatsappNoticeDialog />
</template>
