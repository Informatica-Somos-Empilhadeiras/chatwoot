// OUTSIDER (fotos em lote): prepara cada foto escolhida, uma por vez para não encher a memória do celular: a miniatura da
// grade e, no celular, uma cópia mais leve (lado maior até 2048 px: dá para ler uma placa), para subir rápido no 4G. A foto que
// o aparelho não consegue abrir (HEIC, por exemplo), a animada e a que já é leve vão como estão.
// O que vai é sempre uma cópia: o arquivo da galeria do Android pode mudar ou deixar de abrir depois de escolhido, e aí o
// navegador recusa o envio como se fosse falta de sinal.
const MAX_SIDE = 2048;
const THUMB_SIDE = 360;
const LIGHT = 500 * 1024;
// quando é o app que manda a foto inteira, a tela só precisa mostrar
const VIEW_SIDE = 1280;

const toJpeg = async (source, side, quality) => {
  const scale = Math.min(1, side / Math.max(source.width, source.height));
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(source.width * scale));
  canvas.height = Math.max(1, Math.round(source.height * scale));
  const context = canvas.getContext('2d');
  context.fillStyle = '#fff';
  context.fillRect(0, 0, canvas.width, canvas.height);
  context.imageSmoothingQuality = 'high';
  context.drawImage(source, 0, 0, canvas.width, canvas.height);
  const blob = await new Promise(resolve => {
    canvas.toBlob(resolve, 'image/jpeg', quality);
  });
  // devolve a memória da tela sem esperar o navegador limpar
  canvas.width = 0;
  canvas.height = 0;
  return blob;
};

// o que nem dá para ler segue como veio, e o envio avisa (batchStore)
const copyOf = async file => {
  try {
    return new File([await file.arrayBuffer()], file.name, {
      type: file.type,
      lastModified: file.lastModified,
    });
  } catch {
    return file;
  }
};

const jpegName = name => `${name.replace(/\.[^.]+$/, '') || 'foto'}.jpg`;

const lighter = async (file, bitmap) => {
  const small =
    file.size <= LIGHT && Math.max(bitmap.width, bitmap.height) <= MAX_SIDE;
  if (small || file.type === 'image/gif') return file;
  const blob = await toJpeg(bitmap, MAX_SIDE, 0.8);
  if (!blob || blob.size >= file.size) return file;
  return new File([blob], jpegName(file.name), {
    type: 'image/jpeg',
    lastModified: file.lastModified,
  });
};

// só para a tela: { file, thumb } com a foto reduzida
const viewOf = async file => {
  if (!file.type.startsWith('image/')) return { file, thumb: '' };
  let bitmap = null;
  try {
    bitmap = await createImageBitmap(file);
    const [view, preview] = [
      await toJpeg(bitmap, VIEW_SIDE, 0.75),
      await toJpeg(bitmap, THUMB_SIDE, 0.72),
    ];
    return { file: view, thumb: URL.createObjectURL(preview) };
  } catch {
    return { file, thumb: '' };
  } finally {
    bitmap?.close();
  }
};

// { file, thumb }: o arquivo que vai ser mandado e o endereço da miniatura ('' quando não dá para mostrar)
export const preparePhoto = async (original, { shrink = false } = {}) => {
  const file = await copyOf(original);
  if (!file.type.startsWith('image/')) return { file, thumb: '' };
  let bitmap = null;
  try {
    bitmap = await createImageBitmap(file);
    const preview = await toJpeg(bitmap, THUMB_SIDE, 0.72);
    return {
      file: shrink ? await lighter(file, bitmap) : file,
      thumb: preview ? URL.createObjectURL(preview) : '',
    };
  } catch {
    return { file, thumb: '' };
  } finally {
    bitmap?.close();
  }
};

let line = Promise.resolve();
// na ordem em que foram escolhidas
export const preparePhotoInTurn = (file, options) => {
  line = line.then(() => preparePhoto(file, options));
  return line;
};
export const viewPhotoInTurn = file => {
  line = line.then(() => viewOf(file));
  return line;
};
