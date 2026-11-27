// OUTSIDER: as cores dos itens do orçamento e da OS, como a legenda do Mais Prático: a linha pinta pela situação da peça
// (com estoque, estoque parcial, sem estoque; na OS gravada, convertido em pedido e conferido pelo estoque, que valem
// mais que o estoque) e o valor unitário fica rosa quando está abaixo do preço mínimo que o ERP calculou para a linha.
// Serviço não tem estoque e fica sem cor.
const qty = value => Number(value) || 0;

export const KINDS = {
  IN_STOCK: { row: 'bg-n-amber-2', swatch: 'bg-n-amber-2 outline-n-amber-7' },
  PARTIAL: { row: 'bg-n-amber-4', swatch: 'bg-n-amber-4 outline-n-amber-8' },
  NO_STOCK: { row: 'bg-n-ruby-3', swatch: 'bg-n-ruby-3 outline-n-ruby-7' },
  CONVERTED: { row: 'bg-n-teal-3', swatch: 'bg-n-teal-3 outline-n-teal-7' },
  CONFERRED: {
    row: 'bg-n-violet-3',
    swatch: 'bg-n-violet-3 outline-n-violet-7',
  },
  BELOW_MIN: { row: '', swatch: 'bg-n-ruby-9 outline-n-ruby-9' },
};

export const BELOW_MIN_CELL = '!bg-n-ruby-9 !text-white';

// stock: o disponível da peça na unidade (null quando não se sabe)
export const stockKind = (item, stock) => {
  if (item.servico || Number(item.tipo) === 1) return null;
  if (stock === null || stock === undefined || stock === '') return null;
  const available = qty(stock);
  if (available <= 0) return 'NO_STOCK';
  return available < qty(item.quantidade) ? 'PARTIAL' : 'IN_STOCK';
};

// o valor que vale na linha (com o desconto %) abaixo do mínimo do ERP; sem mínimo, nunca
export const belowMin = (item, price = item.unitario) => {
  const minimum = qty(item.minimo);
  if (minimum <= 0) return false;
  const net = qty(price) * (1 - qty(item.desconto) / 100);
  return net < minimum - 0.005;
};

// quantos itens de cada cor, na ordem da legenda
export const legendCounts = (kinds, list) =>
  kinds.map(key => ({ key, count: list.filter(k => k === key).length }));
