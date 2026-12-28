// OUTSIDER (visto no Teams): os ✓✓ das mensagens da própria pessoa. O servidor diz até quando cada participante leu
// (Outsider::Teams::Graph::Seen); aqui cada mensagem vira: 'sent' (✓, entregue ao Teams), 'some' (✓✓ cinza, no grupo parte
// já viu) ou 'seen' (✓✓ azul, viram todos de quem dá para saber). Só pergunta com a conversa na tela, e só enquanto há
// mensagem da pessoa sem visto; quem lê aqui no Chatwoot avisa na hora (aviso ao vivo 'seen').
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { emitter } from 'shared/helpers/mitt';
import TeamsGraphAPI from 'dashboard/api/outsider/teamsGraph';
import { TEAMS_NOTICE } from './teamsStore';

const EVERY = 20 * 1000;
// depois de 5 minutos sem ninguém ler, pergunta uma vez por minuto
const PATIENCE = 15;
const LATER = 3;

export const useTeamsSeen = (thread, items) => {
  const active = thread.kind === 'chat';
  const people = ref([]);
  const unknown = ref([]);
  let timer = null;
  let asking = false;
  let rounds = 0;

  const time = iso => (iso ? new Date(iso).getTime() : 0);

  const bump = (id, readAt) => {
    const person = people.value.find(item => item.id === id);
    if (person) {
      if (time(readAt) > time(person.read_at)) person.read_at = readAt;
      return;
    }
    const stranger = unknown.value.find(item => item.id === id);
    if (!stranger) return;
    unknown.value = unknown.value.filter(item => item.id !== id);
    people.value = [...people.value, { ...stranger, read_at: readAt }];
  };

  const newestMine = computed(() => {
    const mine = items.value.filter(
      item => item.mine && item.status === 'sent' && !item.deleted
    );
    return mine.length ? time(mine[mine.length - 1].sent_at) : 0;
  });
  // ainda há alguém de quem dá para saber que não viu a última mensagem
  const waiting = computed(
    () =>
      newestMine.value > 0 &&
      (!people.value.length ||
        people.value.some(person => time(person.read_at) < newestMine.value))
  );

  const ask = async () => {
    if (!active || asking || document.hidden) return;
    asking = true;
    try {
      const { data } = await TeamsGraphAPI.seen(thread.id);
      people.value = data.people || [];
      unknown.value = data.unknown || [];
    } catch {
      // sem a resposta os ✓ ficam como estão
    } finally {
      asking = false;
    }
  };

  const seenBy = message => {
    const at = time(message.sent_at);
    return people.value.filter(person => time(person.read_at) >= at);
  };
  const stateOf = message => {
    if (message.status !== 'sent') return message.status;
    const seen = seenBy(message).length;
    if (!seen) return 'sent';
    return seen === people.value.length ? 'seen' : 'some';
  };
  // para o menu da mensagem: { seen: [...], waiting: [...], unknown: [...] }
  const detailsOf = message => {
    const seen = seenBy(message);
    return {
      seen,
      waiting: people.value.filter(person => !seen.includes(person)),
      unknown: unknown.value,
    };
  };

  const onNotice = data => {
    if (data?.kind !== 'teams') return;
    if (data.action === 'seen' && data.seen?.thread_id === thread.id)
      bump(data.seen.id, data.seen.read_at);
    // quem respondeu leu tudo o que veio antes
    if (
      data.action === 'message_created' &&
      data.thread?.id === thread.id &&
      data.message &&
      !data.message.mine
    )
      bump(data.message.sender_ms_id, data.message.sent_at);
  };

  if (active) {
    // primeira pergunta quando as mensagens chegam; depois, uma a cada mensagem nova da pessoa
    watch(newestMine, value => {
      rounds = 0;
      if (value) ask();
    });
    const askAgain = () => {
      rounds += 1;
      const now = rounds <= PATIENCE || rounds % LATER === 0;
      if (now && waiting.value) ask();
    };
    onMounted(() => {
      emitter.on(TEAMS_NOTICE, onNotice);
      timer = setInterval(askAgain, EVERY);
    });
    onBeforeUnmount(() => {
      emitter.off(TEAMS_NOTICE, onNotice);
      clearInterval(timer);
    });
  }

  return { active, stateOf, detailsOf };
};
