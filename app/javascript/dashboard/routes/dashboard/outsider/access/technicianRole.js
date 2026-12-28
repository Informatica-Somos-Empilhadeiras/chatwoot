// OUTSIDER (conta Técnico): "Técnico" ao lado de Administrador e Agente em Configurações > Agentes. No Chatwoot o técnico é
// um agente; o que o torna técnico é o perfil de acesso e o ramal (Outsider::Access::People), por isso o tipo dele é
// guardado pelo endereço de Perfis de acesso > Pessoas em vez do cadastro de agentes.
import { reactive } from 'vue';
import AccessAPI from 'dashboard/api/outsider/access';

export const TECHNICIAN = 'technician';

export const peopleState = reactive({
  loaded: false,
  people: [],
  profiles: [],
  suggested: '',
  voice: { enabled: false, numbers: [], branches: [] },
});

export const loadPeople = async () => {
  try {
    const { data } = await AccessAPI.people();
    peopleState.people = data.people || [];
    peopleState.profiles = data.profiles || [];
    peopleState.suggested = data.suggested_extension || '';
    peopleState.voice = data.voice || peopleState.voice;
    peopleState.loaded = true;
  } catch {
    // sem resposta: a tela de agentes segue como a do Chatwoot
  }
  return peopleState;
};

export const personOf = id => peopleState.people.find(row => row.id === id);

export const isTechnicianUser = id => personOf(id)?.type === TECHNICIAN;

// depois de salvar o agente no Chatwoot: vira técnico (com filial e ramal) ou volta a ser agente
export const saveTechnicianRole = async (id, role, line) => {
  if (role === TECHNICIAN) {
    await AccessAPI.updatePerson(id, { type: TECHNICIAN, ...line });
  } else if (role === 'agent' && isTechnicianUser(id)) {
    await AccessAPI.updatePerson(id, { type: 'agent' });
  }
};

// chave do texto em OUTSIDER_ACCESS.PEOPLE.ERRORS
export const personErrorKey = error =>
  String(error?.response?.data?.error || 'invalid').toUpperCase();
