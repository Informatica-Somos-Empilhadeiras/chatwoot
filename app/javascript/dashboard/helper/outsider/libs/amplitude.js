// OUTSIDER: no lugar de '@amplitude/analytics-browser' (ver vite.outsider.ts). O Chatwoot só usa a biblioteca quando há um
// código de análise configurado; sem ele, os 470 KB nem são baixados. Com ele, ela vem no init e as chamadas seguintes
// esperam na fila.
let library = null;

const later =
  name =>
  (...args) => {
    library?.then(amplitude => amplitude[name](...args));
  };

export const init = (...args) => {
  library = import('@amplitude/analytics-browser');
  later('init')(...args);
};
export const setUserId = later('setUserId');
export const setGroup = later('setGroup');
export const track = later('track');

export class Identify {
  values = [];

  set(...value) {
    this.values.push(value);
    return this;
  }

  build(amplitude) {
    const identity = new amplitude.Identify();
    this.values.forEach(value => identity.set(...value));
    return identity;
  }
}

export const identify = identity => {
  library?.then(amplitude => amplitude.identify(identity.build(amplitude)));
};
export const groupIdentify = (type, name, identity) => {
  library?.then(amplitude =>
    amplitude.groupIdentify(type, name, identity.build(amplitude))
  );
};
