import MessageFormatter from 'shared/helpers/MessageFormatter';
import { outsiderPreview, plainPreview } from '../messagePreview';

describe('outsiderPreview', () => {
  it('shows the place and contact names in the conversation list', () => {
    expect(
      outsiderPreview({
        content:
          '**Localização:**\n\n*Latitude:* 1 \n*Longitude:* 2 \n*Nome:* Matriz\n',
      })
    ).toBe('📍 Matriz');
    expect(
      outsiderPreview({
        content:
          '**Contato:**\n\n*Nome:* Daniel\n*Número (1):* +55 62 9183-4188\n\n**Contato:**\n\n*Nome:* Ana\n*Número (1):* +55 11 98888-7777',
      })
    ).toBe('👤 Daniel +1');
    expect(outsiderPreview({ content: 'Bom dia' })).toBeNull();
    expect(
      outsiderPreview({ content: '\n\n`Mensagem editada:`\n\nBom dia a todos' })
    ).toBe('✏️ Bom dia a todos');
    expect(
      outsiderPreview({
        content: '*Contato:*\n\n_Nome:_ X\n_Número (1):_ 1',
        private: true,
      })
    ).toBeNull();
  });
});

const asBubble = text =>
  new MessageFormatter(text).plainText.replace(/\s+/g, ' ').trim();

describe('plainPreview', () => {
  it.each([
    ['Bom dia, tudo bem?'],
    ['Olá *João*, o orçamento **1234** ficou _pronto_'],
    ['*_Urgente_*: ligar hoje'],
    ['Veja https://somos.com.br/orc_2024_final?a=1&b=2 por favor'],
    ['Veja [o orçamento](https://somos.com.br/orc/1) por favor'],
    ['# Aviso\nA máquina *GLP 2.5* voltou'],
    ['- pneu\n- garfo\n- bateria'],
    ['> pode ser amanhã?\n\npode sim'],
    ['Use o código `ABC_123`'],
    ['2 * 3 = 6 e 4 * 5 = 20'],
    ['arquivo_final_v2.pdf'],
    ['Preço R$ 1.500,00 (50% de entrada) 👍'],
    ['linha um\nlinha dois'],
    ['\\*não é negrito\\*'],
    [''],
  ])('mostra o mesmo texto do balão: %s', text => {
    expect(plainPreview(text)).toBe(asBubble(text));
  });

  it('tira o riscado do WhatsApp e mantém o número da lista', () => {
    expect(plainPreview('~R$ 900~ R$ 800')).toBe('R$ 900 R$ 800');
    expect(plainPreview('1. pneu\n2. garfo')).toBe('1. pneu 2. garfo');
  });

  it('aceita mensagem sem texto', () => {
    expect(plainPreview(null)).toBe('');
  });
});
