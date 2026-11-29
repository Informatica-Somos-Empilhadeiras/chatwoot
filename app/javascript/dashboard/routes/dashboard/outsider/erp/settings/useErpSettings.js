// OUTSIDER: o formulário das Configurações do ERP é um só (ErpSettings.vue) e cada página pega a parte dela daqui.
import { inject, provide } from 'vue';

const KEY = Symbol('outsider-erp-settings');

export const INPUT =
  '!mb-0 h-8 px-2 text-sm rounded-lg reset-base bg-n-solid-1 text-n-slate-12 outline outline-1 -outline-offset-1 outline-n-slate-6';
// !h-auto: o textarea global tem altura fixa (h-16) e ignorava o rows
export const TEXTAREA =
  '!mb-0 !h-auto px-2 py-1.5 text-sm rounded-lg reset-base bg-n-solid-1 text-n-slate-12 outline outline-1 -outline-offset-1 outline-n-slate-6';
export const INVALID = '!outline-n-ruby-9';

export const provideErpSettings = context => provide(KEY, context);
export const useErpSettings = () => inject(KEY);
