<script setup>
// OUTSIDER: o que fica ativo em todas as telas do painel: avisos de transferência de conversa e a
// aparência da conta (favicon, título da aba, logo e papel de parede das conversas) e o acabamento
// das conversas no estilo WhatsApp/Telegram e o ajuste para celular e tablet.
import TransferNotices from './transfer/TransferNotices.vue';
// aviso novo (push): pede para ativar neste aparelho e abre a conversa ao clicar no aviso
import PushBanner from './push/PushBanner.vue';
// botão do telefone no canto inferior esquerdo (computador e tablet; no celular fica na barra de baixo)
import PhoneFab from './voice/PhoneFab.vue';
// as janelas que abrem por cima de qualquer tela vêm num arquivo à parte, logo depois da primeira tela
import { lazyPart } from 'dashboard/helper/outsider/parts';
import { useAccountBranding } from './branding/useAccountBranding';
// perfis de acesso: o que o perfil não abre volta para a tela inicial dele (técnico: Meu telefone)
import { useAccessGuard } from './access/useAccessGuard';
// item Teams do menu e as não lidas (só para quem conectou o próprio Teams)
import { watch } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { startTeamsUpdates } from './teams/teamsStore';
// fotos para o Teams que não acabaram de subir antes de o app fechar
import { resumeSavedPhotos } from './teams/batches/resumeSavedPhotos';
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

const OutsiderWindows = lazyPart(() => import('./OutsiderWindows.vue'));

useAccountBranding();
useOutsiderResponsive();
useAccessGuard();

const currentAccountId = useMapGetter('getCurrentAccountId');
watch(currentAccountId, id => id && startTeamsUpdates(id), { immediate: true });
watch(currentAccountId, id => id && startAppsUpdates(id), { immediate: true });
watch(currentAccountId, id => id && loadErpStatus(id), { immediate: true });

const currentUserId = useMapGetter('getCurrentUserID');
watch(
  [currentAccountId, currentUserId],
  ([accountId, userId]) =>
    accountId && userId && resumeSavedPhotos({ accountId, userId }),
  { immediate: true }
);
</script>

<template>
  <TransferNotices />
  <PushBanner />
  <PhoneFab />
  <OutsiderWindows />
</template>
