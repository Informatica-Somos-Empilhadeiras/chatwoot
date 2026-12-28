// OUTSIDER (Teams com jeito de WhatsApp): a foto tirada pela câmera da lista. A pessoa tira a foto, escolhe para quem é na
// própria lista e a conversa abre com ela pronta para mandar (TeamsChatView pega daqui).
import { reactive } from 'vue';

export const pendingPhotos = reactive({ files: [] });

export const takePendingPhotos = () => {
  const { files } = pendingPhotos;
  pendingPhotos.files = [];
  return files;
};
