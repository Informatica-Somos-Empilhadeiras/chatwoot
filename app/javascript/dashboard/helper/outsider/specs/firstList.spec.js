import axios from 'axios';

const FILTERS = { assigneeType: 'me', status: 'open', page: 1 };
const HOME = '/app/accounts/1/dashboard';

// cada teste é uma abertura do painel: os módulos começam do zero
const openPanel = async (path, { isLogged = true } = {}) => {
  window.history.replaceState({}, '', path);
  vi.resetModules();
  vi.doMock('dashboard/api/auth', () => ({
    default: { hasAuthCookie: () => isLogged },
  }));
  const sent = [];
  const waiting = [];
  const http = axios.create({
    adapter: config =>
      new Promise(resolve => {
        sent.push(config.url);
        waiting.push(() => resolve({ data: config.url, status: 200, config }));
      }),
  });
  window.axios = http;
  const firstList = await import('../firstList');
  firstList.setupFirstList(http);
  await vi.advanceTimersByTimeAsync(0);
  const answer = () => waiting.splice(0).forEach(reply => reply());
  return { ...firstList, http, sent, answer };
};

describe('firstList', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    localStorage.clear();
  });
  afterEach(() => vi.useRealTimers());

  it('os pedidos que podem esperar só saem depois da lista', async () => {
    const { http, sent, announceList } = await openPanel(HOME);
    http.get('/api/v1/accounts/1/conversations');
    http.get('/api/v1/accounts/1/agents');
    http.get('/enterprise/api/v1/accounts/1/limits');
    http.get('/api/v1/accounts/1/outsider/crm/access');
    http.get('/api/v1/accounts/1/outsider/access');
    http.post('/api/v1/accounts/1/agents');
    await vi.advanceTimersByTimeAsync(100);
    expect(sent).toEqual([
      '/api/v1/accounts/1/conversations',
      '/api/v1/accounts/1/outsider/access',
      '/api/v1/accounts/1/agents',
    ]);
    announceList();
    await vi.advanceTimersByTimeAsync(0);
    expect(sent).toHaveLength(6);
    http.get('/api/v1/accounts/1/portals');
    await vi.advanceTimersByTimeAsync(0);
    expect(sent).toHaveLength(7);
  });

  it('não segura ninguém se a lista demorar, nem fora das conversas', async () => {
    const slow = await openPanel(HOME);
    slow.http.get('/api/v1/accounts/1/agents');
    await vi.advanceTimersByTimeAsync(2500);
    expect(slow.sent).toHaveLength(1);

    const reports = await openPanel('/app/accounts/1/reports/overview');
    reports.http.get('/api/v1/accounts/1/agents');
    await vi.advanceTimersByTimeAsync(0);
    expect(reports.sent).toHaveLength(1);
  });

  it('na próxima abertura pede a mesma lista antes de tudo e usa essa resposta', async () => {
    const first = await openPanel(HOME);
    expect(first.sent).toHaveLength(0);
    first.fetchList(FILTERS);
    await vi.advanceTimersByTimeAsync(0);
    expect(first.sent).toHaveLength(1);

    const second = await openPanel(HOME);
    expect(second.sent).toHaveLength(1);
    const list = second.fetchList({ ...FILTERS });
    second.answer();
    expect((await list).status).toBe(200);
    expect(second.sent).toHaveLength(1);
    second.fetchList({ ...FILTERS });
    await vi.advanceTimersByTimeAsync(0);
    expect(second.sent).toHaveLength(2);
  });

  it('não usa a resposta de outra lista, antiga ou de outro endereço', async () => {
    const first = await openPanel(HOME);
    first.fetchList(FILTERS);

    const other = await openPanel(HOME);
    other.fetchList({ ...FILTERS, status: 'resolved' });
    await vi.advanceTimersByTimeAsync(0);
    expect(other.sent).toHaveLength(2);

    const old = await openPanel(HOME);
    await vi.advanceTimersByTimeAsync(11000);
    old.fetchList({ ...FILTERS, status: 'resolved' });
    await vi.advanceTimersByTimeAsync(0);
    expect(old.sent).toHaveLength(2);

    const inbox = await openPanel('/app/accounts/1/inbox/3');
    expect(inbox.sent).toHaveLength(0);
  });

  it('sem login não pede nada', async () => {
    const first = await openPanel(HOME);
    first.fetchList(FILTERS);
    const { sent } = await openPanel(HOME, { isLogged: false });
    expect(sent).toHaveLength(0);
  });

  it('caixas, etiquetas e times dividem a mesma pergunta', async () => {
    const { http, sent, answer } = await openPanel(HOME);
    const url = '/api/v1/accounts/1/cache_keys';
    const asked = [http.get(url), http.get(url), http.get(url)];
    await vi.advanceTimersByTimeAsync(0);
    expect(sent).toEqual([url]);
    answer();
    expect((await Promise.all(asked)).map(({ data }) => data)).toEqual([
      url,
      url,
      url,
    ]);
    http.get(url);
    await vi.advanceTimersByTimeAsync(0);
    expect(sent).toHaveLength(2);
  });
});
