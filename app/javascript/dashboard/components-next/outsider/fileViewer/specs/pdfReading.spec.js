import { clampZoom, drawScale, pageAt, softZoom, zoomAt } from '../pdfReading';

describe('pdfReading', () => {
  it('aproxima sem tirar do lugar o ponto que está embaixo do dedo', () => {
    const view = { zoom: 1, left: 0, top: 600 };
    const finger = { x: 100, y: 200 };
    const next = zoomAt(view, finger, finger, 2.5);
    expect(next).toEqual({ zoom: 2.5, left: 150, top: 1800 });
    // o ponto do papel (100, 800) continua embaixo do dedo
    expect((next.left + finger.x) / 2.5).toBe(100);
    expect((next.top + finger.y) / 2.5).toBe(800);
  });

  it('acompanha os dedos que andaram durante a pinça e não passa do começo da folha', () => {
    expect(
      zoomAt(
        { zoom: 2, left: 100, top: 100 },
        { x: 50, y: 50 },
        { x: 90, y: 20 },
        2
      )
    ).toEqual({ zoom: 2, left: 60, top: 130 });
    expect(
      zoomAt(
        { zoom: 2, left: 0, top: 0 },
        { x: 10, y: 10 },
        { x: 10, y: 10 },
        1
      )
    ).toEqual({ zoom: 1, left: 0, top: 0 });
  });

  it('segura o zoom entre 1 e 5, com folga durante o gesto', () => {
    expect(clampZoom(0.4)).toBe(1);
    expect(clampZoom(9)).toBe(5);
    expect(softZoom(0.5)).toBeCloseTo(0.8);
    expect(softZoom(6)).toBeCloseTo(5.2);
  });

  it('desenha na resolução da tela, sem estourar a memória', () => {
    const a4 = { width: 600, height: 800 };
    expect(drawScale(a4, 300, 2)).toBe(1);
    const zoomed = drawScale(a4, 1500, 3);
    expect(zoomed).toBeLessThan(7.5);
    expect(600 * zoomed * 800 * zoomed).toBeLessThanOrEqual(5e6 + 1);
  });

  it('diz qual página está no meio da tela', () => {
    expect(pageAt([0, 500, 1000], 200)).toBe(1);
    expect(pageAt([0, 500, 1000], 500)).toBe(2);
    expect(pageAt([0, 500, 1000], 9999)).toBe(3);
  });
});
