import { keepKeyboardClosed, openKeyboard } from '../keyboard';

const add = (tag, parent = document.body, attributes = {}) => {
  const element = Object.assign(document.createElement(tag), attributes);
  parent.appendChild(element);
  return element;
};
const touch = element =>
  element.dispatchEvent(new Event('pointerdown', { bubbles: true }));

let fingerOnly = true;
let now = 0;

describe('keyboard', () => {
  beforeAll(() => {
    window.matchMedia = () => ({ matches: fingerOnly });
    keepKeyboardClosed();
  });
  beforeEach(() => {
    vi.spyOn(performance, 'now').mockImplementation(() => now);
    fingerOnly = true;
    now += 60000;
    document.activeElement?.blur();
    now += 60000;
    document.body.innerHTML = '';
  });

  it('does not open by itself', () => {
    const field = add('textarea');
    field.focus();
    expect(document.activeElement).toBe(document.body);
  });

  it('leaves buttons and computers alone', () => {
    const button = add('button');
    button.focus();
    expect(document.activeElement).toBe(button);
    fingerOnly = false;
    const field = add('textarea');
    field.focus();
    expect(document.activeElement).toBe(field);
  });

  it('opens when the field or the frame around it was touched', () => {
    const frame = add('div');
    const field = add('input', frame, { type: 'text' });
    touch(frame);
    field.focus();
    expect(document.activeElement).toBe(field);
  });

  it('stays closed when the touch was somewhere else', () => {
    const card = add('button');
    const field = add('textarea');
    touch(card);
    field.focus();
    expect(document.activeElement).not.toBe(field);
  });

  it('goes back to the field the person was typing in', () => {
    const field = add('textarea');
    const suggestion = add('button');
    openKeyboard(field);
    touch(suggestion);
    suggestion.focus();
    now += 200;
    field.focus();
    expect(document.activeElement).toBe(field);
    // outro campo, ou muito tempo depois, não
    suggestion.focus();
    now += 5000;
    field.focus();
    expect(document.activeElement).toBe(suggestion);
  });

  it('opens for a search the person asked for', () => {
    const link = add('a', document.body, { href: '/app/accounts/1/search' });
    const field = add('input', document.body, { type: 'search' });
    touch(add('span', link));
    field.focus();
    expect(document.activeElement).toBe(field);
  });
});
