// OUTSIDER: passos do passo a passo que a pessoa pode ver. Passo cuja tela (ou opção do menu) o perfil de acesso dela
// não abre, ou que o papel dela no Chatwoot não abre (ex.: Configurações só de administrador), fica de fora: ela nem
// sabe que ele existe e a contagem "Passo 1 de N" já sai certa.
import { useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { canOpenPath } from '../access/accessStore';
import { absolutePath } from './anchors';

export const useStepAccess = () => {
  const router = useRouter();
  const role = useMapGetter('getCurrentRole');
  const accountId = useMapGetter('getCurrentAccountId');

  const pathAllowed = relative => {
    if (!relative) return true;
    const path = absolutePath(accountId.value, relative);
    if (!canOpenPath(path)) return false;
    let resolved;
    try {
      resolved = router.resolve(path);
    } catch {
      return true;
    }
    if (!resolved.matched.length) return false;
    const permissions = resolved.meta?.permissions;
    if (!permissions?.length || role.value === 'administrator') return true;
    return permissions.includes(role.value);
  };

  const stepAllowed = step =>
    pathAllowed(step?.route) && pathAllowed(step?.anchor?.path);

  const allowedSteps = item => (item?.steps || []).filter(stepAllowed);

  return { allowedSteps, stepAllowed };
};
