import { mount, flushPromises } from '@vue/test-utils';
import { createMemoryHistory, createRouter } from 'vue-router';
import { lazyPart } from '../parts';

const Part = { props: ['name'], template: '<p>Olá, {{ name }}</p>' };
const show = Lazy =>
  mount({ components: { Lazy }, template: '<main><Lazy name="Ana" /></main>' });

describe('lazyPart', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it('guarda o espaço e mostra a peça quando ela chega', async () => {
    const load = vi.fn().mockResolvedValue(Part);
    const wrapper = show(lazyPart(load, { space: 'w-80' }));
    expect(wrapper.find('main > .w-80').exists()).toBe(true);
    await flushPromises();
    expect(wrapper.text()).toBe('Olá, Ana');
  });

  it('busca uma vez só, mesmo aparecendo em vários lugares', async () => {
    const load = vi.fn().mockResolvedValue(Part);
    const Lazy = lazyPart(load);
    show(Lazy);
    show(Lazy);
    await flushPromises();
    expect(load).toHaveBeenCalledTimes(1);
  });

  it('com o sinal ruim, continua tentando até a peça chegar', async () => {
    const missing = new TypeError(
      'Failed to fetch dynamically imported module'
    );
    vi.spyOn(window, 'fetch').mockRejectedValue(new TypeError('sem internet'));
    const load = vi.fn().mockRejectedValue(missing);
    const wrapper = show(lazyPart(load, { space: 'w-80' }));
    await vi.advanceTimersByTimeAsync(20000);
    expect(load.mock.calls.length).toBeGreaterThan(6);
    expect(wrapper.find('main > .w-80 svg').exists()).toBe(true);

    load.mockResolvedValue(Part);
    window.dispatchEvent(new Event('online'));
    await vi.advanceTimersByTimeAsync(2000);
    await flushPromises();
    expect(wrapper.text()).toBe('Olá, Ana');
  });
});

describe('lazyPart da conversa', () => {
  const openAt = (path, width) => {
    window.innerWidth = width;
    window.dispatchEvent(new Event('resize'));
    window.history.replaceState({}, '', path);
  };
  const LIST = '/app/accounts/1/dashboard';
  const CHAT = '/app/accounts/1/conversations/5';
  const mountAt = async (Lazy, path) => {
    const router = createRouter({
      history: createMemoryHistory(),
      routes: [
        { path: LIST, component: {} },
        {
          path: '/app/accounts/1/conversations/:conversation_id',
          component: {},
        },
      ],
    });
    await router.push(path);
    const wrapper = mount(
      { components: { Lazy }, template: '<main><Lazy name="Ana" /></main>' },
      { global: { plugins: [router] } }
    );
    await flushPromises();
    return { wrapper, router };
  };
  afterEach(() => openAt('/', 1024));

  it('no computador vem junto com o arquivo principal', async () => {
    openAt(LIST, 1280);
    const load = vi.fn().mockResolvedValue(Part);
    const Lazy = lazyPart(load, { when: 'chat' });
    expect(load).toHaveBeenCalledTimes(1);
    const { wrapper } = await mountAt(Lazy, LIST);
    expect(wrapper.text()).toBe('Olá, Ana');
  });

  it('no celular só é montada quando a pessoa abre uma conversa', async () => {
    openAt(LIST, 390);
    const load = vi.fn().mockResolvedValue(Part);
    const Lazy = lazyPart(load, { when: 'chat' });
    const { wrapper, router } = await mountAt(Lazy, LIST);
    expect(load).not.toHaveBeenCalled();
    expect(wrapper.text()).toBe('');

    await router.push(CHAT);
    await flushPromises();
    expect(wrapper.text()).toBe('Olá, Ana');
    await router.push(LIST);
    await flushPromises();
    expect(wrapper.text()).toBe('Olá, Ana');
  });

  it('no celular, aberto direto numa conversa, vem na hora', () => {
    openAt(CHAT, 390);
    const load = vi.fn().mockResolvedValue(Part);
    lazyPart(load, { when: 'chat' });
    expect(load).toHaveBeenCalledTimes(1);
  });
});
