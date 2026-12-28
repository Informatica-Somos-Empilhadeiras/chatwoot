// OUTSIDER (técnicos): a situação que aparece no topo do telefone (Disponível, Ocupado, Conectando, Sem conexão...): junta
// a situação do Chatwoot com a linha do telefone.
import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { phone } from '../phone';

export const useLineStatus = () => {
  const availability = useMapGetter('getCurrentUserAvailability');
  // a linha manda: sem central não adianta dizer "Disponível". Dormindo (app escondido) conta como disponível.
  return computed(() => {
    if (phone.sleeping) return 'online';
    if (phone.status === 'connecting') return 'connecting';
    if (['offline', 'failed'].includes(phone.status)) return 'disconnected';
    if (phone.status === 'other_tab') return 'other_tab';
    if (availability.value === 'busy') return 'busy';
    if (availability.value === 'offline') return 'offline';
    return 'online';
  });
};
