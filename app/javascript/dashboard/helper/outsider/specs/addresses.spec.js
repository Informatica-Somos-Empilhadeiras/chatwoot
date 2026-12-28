import { computed } from 'vue';
import { createMemoryHistory, createRouter } from 'vue-router';
import { rememberAddresses } from '../addresses';

const Screen = { template: '<p />' };
const buildRouter = () =>
  createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/accounts/:accountId/inicio', name: 'home', component: Screen },
      {
        path: '/accounts/:accountId/conversas/:id',
        name: 'chat',
        component: Screen,
        meta: { permissions: ['agent'] },
      },
    ],
  });

describe('rememberAddresses', () => {
  it('responde igual ao roteador e calcula uma vez só', () => {
    const plain = buildRouter();
    const router = buildRouter();
    const resolve = vi.spyOn(router, 'resolve');
    rememberAddresses(router);

    const to = { name: 'chat', params: { accountId: 1, id: 7 } };
    const { matched, ...answer } = plain.resolve(to);
    expect(router.resolve(to)).toMatchObject(answer);
    expect(router.resolve({ ...to })).toBe(router.resolve(to));
    expect(matched).toHaveLength(1);
    expect(resolve).toHaveBeenCalledTimes(1);
  });

  it('completa o destino com o endereço atual', async () => {
    const router = buildRouter();
    rememberAddresses(router);
    const link = computed(() => router.resolve({ name: 'home' }).href);

    await router.push('/accounts/1/inicio');
    expect(link.value).toBe('/accounts/1/inicio');
    await router.push('/accounts/2/inicio');
    expect(link.value).toBe('/accounts/2/inicio');
  });

  it('separa destinos com busca diferente', () => {
    const router = buildRouter();
    rememberAddresses(router);
    const to = q => ({ name: 'home', params: { accountId: 1 }, query: { q } });
    expect(router.resolve(to('a')).fullPath).toBe('/accounts/1/inicio?q=a');
    expect(router.resolve(to('b')).fullPath).toBe('/accounts/1/inicio?q=b');
  });

  it('esquece as respostas quando uma tela entra ou sai', () => {
    const router = buildRouter();
    rememberAddresses(router);
    expect(router.getRoutes()).toBe(router.getRoutes());
    router.addRoute({ path: '/nova', name: 'nova', component: Screen });
    expect(router.getRoutes().map(({ name }) => name)).toContain('nova');
    expect(router.resolve({ name: 'nova' }).path).toBe('/nova');
  });
});
