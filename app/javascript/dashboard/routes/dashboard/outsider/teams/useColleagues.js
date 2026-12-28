// OUTSIDER (nova conversa): procura uma pessoa da empresa enquanto a pessoa digita. O servidor guarda a lista da empresa,
// então cada busca é rápida; aqui só espera a pessoa parar de digitar e descarta a resposta que chegou atrasada.
import { onScopeDispose, ref, toValue, watch } from 'vue';
import TeamsGraphAPI from 'dashboard/api/outsider/teamsGraph';

const WAIT = 200;

// query: ref com o texto; min: a partir de quantas letras procura; enabled: função que diz se procura agora
export const useColleagues = (
  query,
  { min = 0, enabled = () => true } = {}
) => {
  const people = ref([]);
  const hasMore = ref(false);
  const isLoading = ref(false);
  const error = ref(null);
  let timer = null;
  let request = 0;

  const text = () => String(toValue(query) || '').trim();

  const load = async () => {
    request += 1;
    const mine = request;
    isLoading.value = true;
    try {
      const { data } = await TeamsGraphAPI.colleagues(text());
      if (mine !== request) return;
      people.value = data.payload;
      hasMore.value = data.more;
      error.value = null;
    } catch (failure) {
      if (mine !== request) return;
      people.value = [];
      hasMore.value = false;
      error.value = failure;
    } finally {
      if (mine === request) isLoading.value = false;
    }
  };

  watch(
    () => (enabled() && text().length >= min ? text() : null),
    (value, before) => {
      clearTimeout(timer);
      if (value === null) {
        request += 1;
        people.value = [];
        hasMore.value = false;
        isLoading.value = false;
        return;
      }
      isLoading.value = true;
      timer = setTimeout(load, before === undefined ? 0 : WAIT);
    },
    { immediate: true }
  );
  onScopeDispose(() => {
    request += 1;
    clearTimeout(timer);
  });

  return { people, hasMore, isLoading, error, reload: load };
};
