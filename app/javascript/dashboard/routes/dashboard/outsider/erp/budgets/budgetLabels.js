// OUTSIDER: nomes que o resumo e a revisão do orçamento por etapas mostram no lugar dos códigos (vendedor, forma de
// pagamento, frete e gênero), a partir das listas do ERP que a gaveta já carregou (Outsider::Erp::BudgetForm#options).
const pick = (list, code, field = 'descricao') => {
  const found = (list || []).find(item => String(item.codigo) === String(code));
  return found ? found[field] || String(code) : '';
};

export const budgetLabels = (terms, options) => ({
  seller: terms.vendedor
    ? pick(options.sellers, terms.vendedor, 'nome') || `#${terms.vendedor}`
    : '',
  payment: terms.forma_pagto
    ? pick(options.payment_terms, terms.forma_pagto) || `#${terms.forma_pagto}`
    : '',
  freight: pick(options.fretes, terms.tipo_frete),
  genero:
    (options.generos || []).length === 1
      ? options.generos[0].descricao
      : pick(options.generos, terms.genero),
});
