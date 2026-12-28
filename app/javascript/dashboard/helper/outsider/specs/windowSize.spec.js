import { useWindowSize } from '../libs/windowSize';

const resizeTo = width => {
  window.innerWidth = width;
  window.dispatchEvent(new Event('resize'));
};

describe('useWindowSize', () => {
  it('é uma medida só para todos e acompanha a janela', () => {
    const { width } = useWindowSize();
    expect(useWindowSize().width).toBe(width);
    resizeTo(390);
    expect(width.value).toBe(390);
    resizeTo(1024);
    expect(width.value).toBe(1024);
  });

  it('com opções, mede sozinho como o original', () => {
    const { width } = useWindowSize({ initialWidth: 5 });
    expect(width).not.toBe(useWindowSize().width);
    expect(width.value).toBe(1024);
  });
});
