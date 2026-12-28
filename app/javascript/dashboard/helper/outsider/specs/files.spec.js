import { goToNewVersion, insist, isMissingFile, tryLater } from '../files';

const missing = () =>
  new TypeError(
    'Failed to fetch dynamically imported module: https://chat/vite/assets/Tela-a1.js'
  );

beforeEach(() => {
  vi.useFakeTimers();
  sessionStorage.clear();
});
afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
  document.head.innerHTML = '';
});

describe('insist', () => {
  it('pede de novo o arquivo que não veio', async () => {
    const load = vi
      .fn()
      .mockRejectedValueOnce(missing())
      .mockRejectedValueOnce(missing())
      .mockResolvedValue('tela');
    const result = insist(load);
    await vi.advanceTimersByTimeAsync(2000);
    expect(await result).toBe('tela');
    expect(load).toHaveBeenCalledTimes(3);
  });

  it('desiste depois de três pedidos, e na hora se o erro for outro', async () => {
    const load = vi.fn().mockRejectedValue(missing());
    const result = insist(load).catch(error => error);
    await vi.advanceTimersByTimeAsync(5000);
    expect(isMissingFile(await result)).toBe(true);
    expect(load).toHaveBeenCalledTimes(3);

    const broken = vi.fn().mockRejectedValue(new Error('defeito na tela'));
    await expect(insist(broken)).rejects.toThrow('defeito na tela');
    expect(broken).toHaveBeenCalledTimes(1);
  });

  it('pede de novo também o estilo que falhou', async () => {
    const link = document.createElement('link');
    link.rel = 'stylesheet';
    link.href = '/vite/assets/tela.css';
    document.head.append(link);
    link.dispatchEvent(new Event('error'));

    const load = vi.fn().mockResolvedValue('tela');
    const result = insist(load);
    const again = document.querySelector('link');
    expect(again).not.toBe(link);
    expect(load).not.toHaveBeenCalled();
    again.dispatchEvent(new Event('load'));
    expect(await result).toBe('tela');
  });

  it('não espera por um estilo de fora, que um bloqueador pode ter barrado', async () => {
    const link = document.createElement('link');
    link.rel = 'stylesheet';
    link.href = 'https://extensao.exemplo/tema.css';
    document.head.append(link);
    link.dispatchEvent(new Event('error'));

    expect(await insist(vi.fn().mockResolvedValue('tela'))).toBe('tela');
    expect(document.querySelector('link')).toBe(link);
  });
});

describe('tryLater', () => {
  it('tenta quando a internet volta, uma vez só', async () => {
    const callback = vi.fn();
    tryLater(callback, 5);
    await vi.advanceTimersByTimeAsync(1000);
    expect(callback).not.toHaveBeenCalled();
    window.dispatchEvent(new Event('online'));
    await vi.advanceTimersByTimeAsync(60000);
    expect(callback).toHaveBeenCalledTimes(1);
  });
});

describe('goToNewVersion', () => {
  const served = file =>
    vi.spyOn(window, 'fetch').mockResolvedValue({
      text: () => Promise.resolve(`<script src="/vite/assets/${file}">`),
    });
  const openPage = file => {
    const script = document.createElement('script');
    script.type = 'text/plain';
    script.setAttribute('src', `/vite/assets/${file}`);
    document.head.append(script);
  };

  it('não recarrega quando a versão é a mesma ou não há internet', async () => {
    openPage('dashboard-a1.js');
    served('dashboard-a1.js');
    expect(await goToNewVersion('/app')).toBe(false);
    window.fetch.mockRejectedValue(new TypeError('Failed to fetch'));
    expect(await goToNewVersion('/app')).toBe(false);
  });

  it('recarrega na versão nova, uma vez só', async () => {
    openPage('dashboard-a1.js');
    served('dashboard-b2.js');
    const address = `${window.location.href}#tela`;
    expect(await goToNewVersion(address)).toBe(true);
    expect(window.location.href).toBe(address);
    expect(await goToNewVersion(address)).toBe(false);
  });
});
