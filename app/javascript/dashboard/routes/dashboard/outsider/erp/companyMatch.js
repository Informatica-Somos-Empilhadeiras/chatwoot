// OUTSIDER (consultores): a unidade do ERP de uma unidade do CRM pelo nome ("Pos Venda · Filial Bahia" -> o banco que
// aparece como "Filial Bahia" nas Configurações do ERP). Vale o nome mais comprido que estiver dentro do nome da
// unidade do CRM, para "Filial" não casar antes de "Filial Bahia". Sem nome parecido, nenhuma.
import { crmState } from '../crm/crmStore';
import { erpState, companyName } from './erpStore';

const plain = text =>
  String(text || '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim();

export const companyForUnitName = (
  unitName,
  companies = erpState.companies
) => {
  const text = plain(unitName);
  if (!text) return null;
  return (
    companies
      .filter(db => {
        const label = plain(companyName(db));
        return label && text.includes(label);
      })
      .sort((a, b) => companyName(b).length - companyName(a).length)[0] || null
  );
};

// a unidade do ERP de quem está logado: a primeira unidade do CRM dele que casa com uma unidade do ERP
export const myErpCompany = (companies = erpState.companies) =>
  (crmState.access.units || [])
    .map(unit => companyForUnitName(unit.name, companies))
    .find(Boolean) || null;
