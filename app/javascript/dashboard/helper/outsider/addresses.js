// OUTSIDER: para cada item do menu o Chatwoot pergunta ao roteador, três vezes por desenho, o endereço e as permissões da tela.
// As telas não mudam com o painel aberto, então a resposta fica guardada e o roteador só calcula uma vez.
const MANY = 1000;

export const rememberAddresses = router => {
  const { resolve, getRoutes } = router;
  const answers = new Map();
  let routes = null;

  // o que falta no destino vem do endereço atual, por isso ele faz parte da pergunta
  const questionOf = to =>
    JSON.stringify([to, router.currentRoute.value.params]);

  router.resolve = (to, from) => {
    if (from || !to?.name) return resolve(to, from);

    const question = questionOf(to);
    if (!answers.has(question)) {
      if (answers.size >= MANY) answers.clear();
      answers.set(question, resolve(to));
    }
    return answers.get(question);
  };
  router.getRoutes = () => {
    routes ||= getRoutes();
    return routes;
  };

  ['addRoute', 'removeRoute'].forEach(name => {
    const change = router[name];
    router[name] = (...args) => {
      answers.clear();
      routes = null;
      return change(...args);
    };
  });
};
