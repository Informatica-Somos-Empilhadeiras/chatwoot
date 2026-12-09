<script setup>
// OUTSIDER (voz da URA): a voz da central no bloco Início (Beatriz ou Faber). Barras de ritmo, entonação, tom, pausa e
// equalizador (Outsider::Voice::CentralVoice) e "Ouvir como fica": a central gera a prévia em segundos e aqui ela toca, com o
// desenho da onda. Nada roda fora do editor; a onda é desenhada uma vez por prévia.
import { ref, computed, nextTick, onBeforeUnmount } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import VoiceAPI from 'dashboard/api/outsider/voice';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  data: { type: Object, required: true },
  narrators: { type: Array, default: () => [] },
  ready: { type: Boolean, default: false },
});

const { t } = useI18n();

// o bloco do desenho (o mesmo objeto do painel, como data em IvrInspector)
const tone = computed(() => props.data);

const SLIDERS = [
  { key: 'speed', min: -2, max: 2 },
  { key: 'expressiveness', min: -2, max: 2 },
  { key: 'pitch', min: -2, max: 2 },
  { key: 'pause', min: 0, max: 3 },
  { key: 'bass', min: -3, max: 3, db: true },
  { key: 'treble', min: -3, max: 3, db: true },
  { key: 'volume', min: -3, max: 3, db: true },
];
const POLL_MS = 1500;
const POLL_TRIES = 20;

const valueOf = key => Number(tone.value[key] || 0);
const narrator = computed(() => tone.value.narrator || props.narrators[0]);
// a Beatriz (Kokoro) não tem o ajuste de expressividade
const disabled = key =>
  key === 'expressiveness' && narrator.value === 'beatriz';
const setValue = (key, event) => {
  tone.value[key] = Number(event.target.value);
};
const label = slider => {
  const value = valueOf(slider.key);
  if (slider.db) return `${value > 0 ? '+' : ''}${value * 2} dB`;
  return t(`OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.LEVELS.${slider.key}.${value}`);
};
const reset = () => {
  SLIDERS.forEach(slider => {
    tone.value[slider.key] = 0;
  });
};

const sample = ref('');
const loading = ref(false);
const canvas = ref(null);
const hasWave = ref(false);
let audio = null;
let objectUrl = null;
let cancelled = false;

const stop = () => {
  audio?.pause();
  if (objectUrl) URL.revokeObjectURL(objectUrl);
  audio = null;
  objectUrl = null;
};

const wait = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });

// um traço por coluna: o pico do trecho
const drawWave = async blob => {
  const context = new AudioContext();
  try {
    const buffer = await context.decodeAudioData(await blob.arrayBuffer());
    hasWave.value = true;
    await nextTick();
    const element = canvas.value;
    if (!element) return;
    const width = element.clientWidth || 300;
    const height = element.clientHeight || 64;
    element.width = width;
    element.height = height;
    const pen = element.getContext('2d');
    const samples = buffer.getChannelData(0);
    const step = Math.max(1, Math.floor(samples.length / width));
    pen.clearRect(0, 0, width, height);
    pen.fillStyle = getComputedStyle(element).color;
    for (let x = 0; x < width; x += 1) {
      let peak = 0;
      for (let i = x * step; i < (x + 1) * step && i < samples.length; i += 1) {
        peak = Math.max(peak, Math.abs(samples[i]));
      }
      const bar = Math.max(1, peak * height);
      pen.fillRect(x, (height - bar) / 2, 1, bar);
    }
  } catch {
    hasWave.value = false;
  } finally {
    context.close();
  }
};

const fetchAudio = async id => {
  for (let attempt = 0; attempt < POLL_TRIES && !cancelled; attempt += 1) {
    // eslint-disable-next-line no-await-in-loop
    await wait(POLL_MS);
    // eslint-disable-next-line no-await-in-loop
    const response = await VoiceAPI.getIvrVoicePreview(id);
    if (response.status === 200) return response.data;
  }
  return null;
};

const preview = async () => {
  stop();
  loading.value = true;
  try {
    const params = { text: sample.value, narrator: narrator.value };
    SLIDERS.forEach(slider => {
      params[slider.key] = valueOf(slider.key);
    });
    const { data } = await VoiceAPI.previewIvrVoice(params);
    const blob = await fetchAudio(data.id);
    if (!blob) throw new Error('timeout');
    objectUrl = URL.createObjectURL(blob);
    audio = new Audio(objectUrl);
    drawWave(blob);
    await audio.play();
  } catch {
    if (!cancelled) useAlert(t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.FAILED'));
  } finally {
    loading.value = false;
  }
};

onBeforeUnmount(() => {
  cancelled = true;
  stop();
});
</script>

<template>
  <div class="flex flex-col gap-3 pt-3 border-t border-n-weak">
    <span class="text-xs font-medium text-n-slate-12">
      {{ t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.TITLE') }}
    </span>
    <p
      v-if="!ready"
      class="px-3 py-2 mb-0 text-xs rounded-lg bg-n-amber-3 text-n-amber-11"
    >
      {{ t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.OUTDATED') }}
    </p>
    <label class="flex flex-col gap-1">
      <span class="text-xs text-n-slate-11">
        {{ t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.NARRATOR') }}
      </span>
      <select
        :value="narrator"
        class="!mb-0"
        @change="tone.narrator = $event.target.value"
      >
        <option v-for="name in narrators" :key="name" :value="name">
          {{ t(`OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.NARRATORS.${name}`) }}
        </option>
      </select>
    </label>
    <label
      v-for="slider in SLIDERS"
      :key="slider.key"
      class="flex flex-col gap-1"
      :class="{ 'opacity-50': disabled(slider.key) }"
    >
      <span class="flex items-center justify-between text-xs">
        <span class="text-n-slate-11">
          {{ t(`OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.SLIDERS.${slider.key}`) }}
        </span>
        <span class="font-medium tabular-nums text-n-slate-12">
          {{ label(slider) }}
        </span>
      </span>
      <input
        type="range"
        class="w-full accent-n-brand"
        :min="slider.min"
        :max="slider.max"
        step="1"
        :value="valueOf(slider.key)"
        :disabled="disabled(slider.key)"
        :title="
          disabled(slider.key)
            ? t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.NO_EXPRESSIVENESS')
            : undefined
        "
        @input="setValue(slider.key, $event)"
      />
    </label>
    <button
      type="button"
      class="self-start p-0 text-xs bg-transparent text-n-blue-11 hover:underline"
      @click="reset"
    >
      {{ t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.RESET') }}
    </button>
    <input
      v-model="sample"
      type="text"
      class="!mb-0 text-sm"
      maxlength="400"
      :placeholder="t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.SAMPLE')"
    />
    <Button
      sm
      faded
      icon="i-lucide-volume-2"
      :label="
        loading
          ? t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.WAITING')
          : t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.LISTEN')
      "
      :is-loading="loading"
      :disabled="!ready || loading"
      @click="preview"
    />
    <canvas
      v-show="hasWave"
      ref="canvas"
      class="w-full h-16 rounded-lg bg-n-alpha-1 text-n-brand"
    />
    <span class="text-xs text-n-slate-11">
      {{ t('OUTSIDER_VOICE.IVR.INSPECTOR.LOCAL.HELP') }}
    </span>
  </div>
</template>
