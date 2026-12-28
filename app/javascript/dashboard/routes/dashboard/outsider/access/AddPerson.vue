<script setup>
// OUTSIDER (conta Técnico): "Adicionar agente" em Configurações > Agentes abre a mesma janela de Perfis de acesso >
// Pessoas, com os três tipos de conta (Administrador, Agente e Técnico), a filial e o ramal. Fica no lugar de
// settings/agents/AddAgent.vue, que segue como veio do Chatwoot; as funções personalizadas de lá também aparecem aqui.
import { nextTick, onMounted, ref } from 'vue';
import { useStore } from 'dashboard/composables/store';
import AccessPersonDialog from './AccessPersonDialog.vue';
import { loadPeople, peopleState } from './technicianRole';

defineProps({
  customRoles: { type: Array, default: () => [] },
});
const emit = defineEmits(['close']);

const store = useStore();
const dialog = ref(null);

onMounted(async () => {
  // a lista já veio com a tela; sem ela (abriu rápido demais), espera
  if (!peopleState.loaded) await loadPeople();
  await nextTick();
  dialog.value?.open(null, 'agent');
});

const saved = () => {
  store.dispatch('agents/get');
  loadPeople();
};
</script>

<template>
  <AccessPersonDialog
    ref="dialog"
    :profiles="peopleState.profiles"
    :voice="peopleState.voice"
    :suggested="peopleState.suggested"
    :custom-roles="customRoles"
    @saved="saved"
    @close="emit('close')"
  />
</template>
