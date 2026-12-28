import ConversationApi from 'dashboard/api/inbox/conversation';
import {
  conversationListActions as actions,
  conversationTabState,
} from '../conversationListLoader';

vi.mock('dashboard/api/inbox/conversation', () => ({
  default: { get: vi.fn(), filter: vi.fn() },
}));

const page = (ids, meta = {}) => ({
  data: {
    data: { payload: ids.map(id => ({ id, meta: { sender: { id } } })), meta },
  },
});
const failure = status =>
  Object.assign(new Error('x'), { response: { status } });

const buildContext = filters => ({
  commit: vi.fn(),
  dispatch: vi.fn(),
  state: { conversationFilters: filters },
  rootState: { conversationPage: { hasEndReached: {} } },
});
const pages = context =>
  context.dispatch.mock.calls.filter(([name]) =>
    name.startsWith('conversationPage/')
  );

describe('conversationListLoader', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.clearAllMocks();
    actions.emptyAllConversations({ commit: vi.fn() });
  });
  afterEach(() => vi.useRealTimers());

  it('marca a aba como pronta e reconhece a última página pelo total', async () => {
    const context = buildContext({ assigneeType: 'me', page: 1 });
    ConversationApi.get.mockResolvedValue(page([1, 2], { mine_count: 2 }));
    await actions.fetchAllConversations(context);

    expect(conversationTabState('me')).toMatchObject({
      ready: true,
      loading: false,
      failed: false,
    });
    expect(pages(context).map(([name]) => name)).toContain(
      'conversationPage/setEndReached'
    );
  });

  it('tenta de novo quando o servidor falha e mostra a falha se não adiantar', async () => {
    const context = buildContext({ assigneeType: 'unassigned', page: 1 });
    ConversationApi.get.mockRejectedValueOnce(failure(500));
    ConversationApi.get.mockResolvedValueOnce(page([1]));
    let loading = actions.fetchAllConversations(context);
    await vi.runAllTimersAsync();
    await loading;
    expect(conversationTabState('unassigned').ready).toBe(true);

    ConversationApi.get.mockRejectedValue(failure(500));
    const other = buildContext({ assigneeType: 'all', page: 1 });
    loading = actions.fetchAllConversations(other);
    await vi.runAllTimersAsync();
    await loading;
    expect(ConversationApi.get).toHaveBeenCalledTimes(5);
    expect(conversationTabState('all')).toMatchObject({
      failed: true,
      loading: false,
    });
    expect(other.commit).toHaveBeenLastCalledWith('CLEAR_LIST_LOADING_STATUS');
  });

  it('não insiste quando o servidor recusa', async () => {
    const context = buildContext({ assigneeType: 'me', page: 1 });
    ConversationApi.get.mockRejectedValue(failure(403));
    await actions.fetchAllConversations(context);
    expect(ConversationApi.get).toHaveBeenCalledTimes(1);
    expect(conversationTabState('me').failed).toBe(true);
  });

  it('descarta a resposta de uma lista que já foi trocada', async () => {
    let answer;
    ConversationApi.get.mockReturnValueOnce(
      new Promise(resolve => {
        answer = resolve;
      })
    );
    const old = buildContext({ assigneeType: 'me', page: 1, inboxId: 1 });
    const loading = actions.fetchAllConversations(old);
    actions.emptyAllConversations({ commit: vi.fn() });
    answer(page([1]));
    await loading;

    expect(old.commit).not.toHaveBeenCalledWith(
      'SET_ALL_CONVERSATION',
      expect.anything()
    );
    expect(conversationTabState('me')).toEqual({});
  });

  it('usa uma busca só quando o mouse chega antes do clique', async () => {
    const context = buildContext({ assigneeType: 'all', page: 1 });
    ConversationApi.get.mockResolvedValue(page([1]));
    actions.prefetchConversationTab(context, { assigneeType: 'all', page: 1 });
    await actions.fetchAllConversations(context);
    actions.prefetchConversationTab(context, { assigneeType: 'all', page: 1 });
    expect(ConversationApi.get).toHaveBeenCalledTimes(1);
  });

  it('ao reconectar busca o que mudou em qualquer aba, sem mexer nas páginas', async () => {
    const context = buildContext({
      assigneeType: 'me',
      status: 'open',
      page: null,
      updatedWithin: 30,
    });
    ConversationApi.get.mockResolvedValue(page([]));
    await actions.fetchAllConversations(context);
    expect(ConversationApi.get).toHaveBeenCalledWith(
      expect.objectContaining({
        assigneeType: 'all',
        status: 'all',
        updatedWithin: 30,
      })
    );
    expect(pages(context)).toEqual([]);
  });
});
