import {
  clampView,
  fitSize,
  maxZoom,
  panLimits,
  softZoom,
  stretchView,
  swipeTarget,
  zoomAround,
} from '../zoomMath';

const stage = { width: 400, height: 800 };
const photo = { width: 4000, height: 3000 };

describe('zoomMath', () => {
  it('fits the whole photo on the screen, also when turned', () => {
    expect(fitSize(stage, photo)).toEqual({ width: 400, height: 300 });
    const turned = fitSize(stage, photo, true);
    expect(turned.width).toBe(400);
    expect(Math.round(turned.height)).toBe(533);
    // ainda não carregou
    expect(fitSize(stage, { width: 0, height: 0 })).toEqual(stage);
  });

  it('lets a big photo zoom until its real detail, and a small one 4 times', () => {
    expect(maxZoom({ width: 400, height: 300 }, photo)).toBe(10);
    expect(
      maxZoom({ width: 400, height: 300 }, { width: 800, height: 600 })
    ).toBe(4);
  });

  it('only pans what is outside the screen', () => {
    const fit = fitSize(stage, photo);
    expect(panLimits(stage, fit, 1)).toEqual({ x: 0, y: 0 });
    expect(panLimits(stage, fit, 3)).toEqual({ x: 400, y: 50 });
    const limits = { x: 400, y: 50 };
    expect(clampView({ zoom: 3, x: -900, y: 20 }, limits)).toEqual({
      zoom: 3,
      x: -400,
      y: 20,
    });
    expect(stretchView({ zoom: 3, x: 500, y: 0 }, limits).x).toBe(435);
  });

  it('keeps the point under the fingers in place', () => {
    const view = zoomAround({ zoom: 1, x: 0, y: 0 }, { x: 100, y: -50 }, 2);
    expect(view).toEqual({ zoom: 2, x: -100, y: 50 });
    // e volta ao mesmo lugar
    expect(zoomAround(view, { x: 100, y: -50 }, 1)).toEqual({
      zoom: 1,
      x: 0,
      y: 0,
    });
  });

  it('resists beyond the limits of the pinch', () => {
    expect(softZoom(0.6, 4)).toBeCloseTo(0.8);
    expect(softZoom(2, 4)).toBe(2);
    expect(softZoom(5, 4)).toBeCloseTo(4.3);
  });

  it('decides if the swipe changes the photo', () => {
    const swipe = extra =>
      swipeTarget({
        moved: -30,
        speed: 0,
        width: 400,
        hasPrevious: true,
        hasNext: true,
        ...extra,
      });
    expect(swipe()).toBe(0);
    expect(swipe({ moved: -150 })).toBe(1);
    expect(swipe({ moved: 150 })).toBe(-1);
    // curto e rápido também passa; voltando no fim, não
    expect(swipe({ speed: -0.8 })).toBe(1);
    expect(swipe({ speed: 0.8 })).toBe(0);
    expect(swipe({ moved: -300, hasNext: false })).toBe(0);
  });
});
