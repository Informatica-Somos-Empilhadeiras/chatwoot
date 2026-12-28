// OUTSIDER: só o português vai no arquivo principal. Os outros 41 idiomas do Chatwoot (12 MB, mais da metade de tudo o que
// o navegador baixava para abrir o chat) são buscados quando alguém usa o painel em um deles.
import { watch } from 'vue';
import portuguese from 'dashboard/i18n/locale/pt_BR';
import { insist } from './files';

const HOME = 'pt_BR';
const FALLBACK = 'en';

// os mesmos de dashboard/i18n/index.js
const others = import.meta.glob(
  '../../i18n/locale/{ar,bg,ca,cs,da,de,el,en,es,et,fa,fi,fr,he,hi,hu,id,is,it,ja,ko,lt,lv,ml,nl,no,pl,pt,ro,ru,sk,sr,sv,ta,th,tr,uk,uz,vi,zh_CN,zh_TW}/index.js'
);
const loaded = { [HOME]: Promise.resolve() };

export default { [HOME]: portuguese };

// Em vez de { locale: 'en' } na criação do vue-i18n: abre direto no idioma da página (o do servidor), sem buscar o inglês
export const startingLanguage = () =>
  window.chatwootConfig?.selectedLocale || HOME;

export const loadLanguagesOnDemand = ({ global: i18n }) => {
  const load = language => {
    const file = others[`../../i18n/locale/${language}/index.js`];
    if (!loaded[language] && file) {
      loaded[language] = insist(file)
        .then(({ default: messages }) =>
          i18n.setLocaleMessage(language, messages)
        )
        // sem internet: fica no português e tenta de novo na próxima troca de idioma
        .catch(() => delete loaded[language]);
    }
    return loaded[language];
  };

  // o que faltar em um idioma aparece em inglês, como no Chatwoot; enquanto ele não chega, em português
  i18n.fallbackLocale.value = [FALLBACK, HOME];
  watch(
    i18n.locale,
    language => {
      if (language === HOME) return;
      load(language);
      load(FALLBACK);
    },
    { immediate: true }
  );
};
