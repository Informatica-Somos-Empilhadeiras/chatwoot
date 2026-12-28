// OUTSIDER (celular): o teclado só abre quando a pessoa toca num campo de texto. Muitas telas do Chatwoot chamam focus()
// sozinhas (abrir a conversa, responder, trocar para nota, menus com busca) e no celular isso cobre metade da tela. Num
// aparelho só de dedo, focus() num campo de texto passa a valer apenas quando:
//   - a pessoa tocou no campo ou na moldura dele;
//   - ela estava digitando nele agora mesmo (escolheu uma menção ou uma resposta pronta): o teclado continua aberto;
//   - a tela pede de propósito, porque tocar na lupa é querer digitar (openKeyboard, ou o atalho da pesquisa geral).
// Fica num lugar só, e não em cada tela, para valer também no que vier nas próximas versões do Chatwoot.
import { isFingerOnly, isTouch } from './screen';

const NOT_TEXT =
  /^(button|checkbox|color|file|hidden|image|radio|range|reset|submit)$/;
const SEARCH_LINK = 'a[href$="/search"]';
const RECENT = 1000;

const nativeFocus = HTMLElement.prototype.focus;
const nothing = { element: null, time: -RECENT };
let touched = nothing;
let left = nothing;
let installed = false;

const isRecent = ({ element, time }) =>
  !!element && performance.now() - time < RECENT;

const isTextField = element =>
  !!element &&
  (element.isContentEditable ||
    element.tagName === 'TEXTAREA' ||
    (element.tagName === 'INPUT' && !NOT_TEXT.test(element.type)));

const mayOpen = field =>
  !isFingerOnly() ||
  isTextField(document.activeElement) ||
  (isRecent(left) && left.element === field) ||
  (isRecent(touched) &&
    (touched.element.contains(field) ||
      field.contains(touched.element) ||
      !!touched.element.closest(SEARCH_LINK)));

// a janela <dialog> põe o foco sozinha no primeiro campo dela
const quietDialogs = () => {
  const dialog = window.HTMLDialogElement?.prototype;
  if (!dialog?.showModal) return;
  const { showModal } = dialog;
  dialog.showModal = function openQuietly() {
    const before = mayOpen(this);
    showModal.call(this);
    const field = document.activeElement;
    if (!before && this.contains(field) && isTextField(field)) field.blur();
  };
};

// o atributo autofocus abre o teclado sem passar por focus(), mas vale uma vez só por página, para o primeiro elemento que
// aparecer com ele: este botão invisível gasta essa vez
const spendAutofocus = () => {
  const button = document.createElement('button');
  button.autofocus = true;
  button.tabIndex = -1;
  button.style.cssText = 'position:fixed;opacity:0;pointer-events:none';
  document.body.append(button);
  setTimeout(() => button.remove(), RECENT);
};

export const keepKeyboardClosed = () => {
  if (installed || !isTouch()) return;
  installed = true;
  document.addEventListener(
    'pointerdown',
    event => {
      if (event.target instanceof Element)
        touched = { element: event.target, time: performance.now() };
    },
    { capture: true, passive: true }
  );
  document.addEventListener(
    'focusout',
    event => {
      if (isTextField(event.target))
        left = { element: event.target, time: performance.now() };
    },
    { capture: true, passive: true }
  );
  HTMLElement.prototype.focus = function focusIfTouched(...options) {
    if (!isTextField(this) || mayOpen(this)) nativeFocus.apply(this, options);
  };
  quietDialogs();
  spendAutofocus();
};

// para as buscas: tocou na lupa, o campo aparece já com o teclado
export const openKeyboard = field => {
  if (field) nativeFocus.call(field);
};
