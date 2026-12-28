// OUTSIDER: cada peça que perguntava o tamanho da janela (menu, conversa, telefone…) obrigava o navegador a calcular a página
// no meio da montagem. Aqui a medida é uma só, tirada antes de a tela ser montada, e todos acompanham a mesma.
import { ref } from 'vue';
import { useWindowSize as measureAlone } from '@vueuse/core';

const width = ref(0);
const height = ref(0);

const measure = () => {
  width.value = window.innerWidth;
  height.value = window.innerHeight;
};

measure();
window.addEventListener('resize', measure, { passive: true });
window.addEventListener('orientationchange', measure, { passive: true });

export const useWindowSize = options =>
  options ? measureAlone(options) : { width, height };
