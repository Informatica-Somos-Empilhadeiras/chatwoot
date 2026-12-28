<script setup>
// OUTSIDER: as janelas do módulo que abrem por cima de qualquer tela. Ficam juntas num arquivo que vem logo depois da
// primeira tela (OutsiderGlobal.vue), para não pesar na abertura do painel.
// visualizador de documentos (PDF, Word, Excel, PowerPoint) dentro do Chatwoot
import FileViewer from 'dashboard/components-next/outsider/fileViewer/FileViewer.vue';
// push no celular: os passos para liberar as notificações neste aparelho (abre quando a ativação falha)
import PushHelp from './push/PushHelp.vue';
// Novidades: janela ao entrar, passo a passo com foco e o "Escolher na tela" do editor
import NovidadesGlobal from './novidades/NovidadesGlobal.vue';
// CRM: negócio ganho ou perdido com orçamento do ERP pergunta o que fazer com o orçamento (fechar, converter, perder)
import ErpDealCloseDialog from './crm/components/ErpDealCloseDialog.vue';
// Agenda: "Registrar este contato" (abre sozinho quando acaba uma ligação feita pela Agenda, pessoa ou negócio) e
// "Avisar no WhatsApp" (mensagem pronta antes de ligar do número da central)
import ContactLogDialog from './agenda/ContactLogDialog.vue';
import WhatsappNoticeDialog from './agenda/WhatsappNoticeDialog.vue';
</script>

<template>
  <FileViewer />
  <PushHelp />
  <NovidadesGlobal />
  <ErpDealCloseDialog />
  <ContactLogDialog />
  <WhatsappNoticeDialog />
</template>
