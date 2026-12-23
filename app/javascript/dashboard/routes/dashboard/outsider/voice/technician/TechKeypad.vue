<script setup>
// OUTSIDER (técnicos): aba Teclado do Meu telefone. Digitando, mostra quem é (colega pelo ramal ou contato do
// Chatwoot pelo número). "Sair com" mostra o número da empresa que o cliente vê e deixa trocar neste aparelho
// (sem "Ligar para fora" no perfil, só ramais). Teclas grandes para usar com luva; o teclado do computador também.
// OUTSIDER (app Somos Chat): desenho de app de telefone em verde: "Sair por" e o número em cima, os atalhos redondos
// logo abaixo (TechShortcuts), o teclado sem bolinhas na parte clara e o botão de ligar. A estrela guarda o número
// digitado nos Favoritos.
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEventListener, useDebounceFn } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import VoiceAPI from 'dashboard/api/outsider/voice';
import { phone, dial, setLine, currentLine } from '../phone';
import { formatPhone } from '../format';
import TechShortcuts from './TechShortcuts.vue';
import { colleagueOf } from './techStore';
import { isFavorite, toggleFavorite } from './favorites';

defineEmits(['open']);

const KEYS = [
  ['1', ''],
  ['2', 'ABC'],
  ['3', 'DEF'],
  ['4', 'GHI'],
  ['5', 'JKL'],
  ['6', 'MNO'],
  ['7', 'PQRS'],
  ['8', 'TUV'],
  ['9', 'WXYZ'],
  ['*', ''],
  ['0', '+'],
  ['#', ''],
];
const MAX_DIGITS = 16;

const { t } = useI18n();
const number = ref('');
const contactName = ref('');
const choosing = ref(false);

const internal = computed(() => number.value.length <= 4);
const shown = computed(() =>
  internal.value ? number.value : formatPhone(number.value)
);
const who = computed(() => {
  if (!number.value) return '';
  if (internal.value) {
    const colleague = colleagueOf(number.value);
    return colleague
      ? [colleague.name, colleague.branch].filter(Boolean).join(' · ')
      : '';
  }
  return contactName.value;
});

const line = computed(() => currentLine());
const lineLabel = item =>
  [formatPhone(item.number), item.label || item.state]
    .filter(Boolean)
    .join(' · ');

const lookupNumber = useDebounceFn(async value => {
  if (value !== number.value || value.length < 8) return;
  try {
    const { data } = await VoiceAPI.lookup(value);
    if (value === number.value) contactName.value = data?.contact?.name || '';
  } catch {
    if (value === number.value) contactName.value = '';
  }
}, 400);

watch(number, value => {
  contactName.value = '';
  if (value.length >= 8) lookupNumber(value);
});

const press = digit => {
  if (number.value.length >= MAX_DIGITS) return;
  number.value += digit;
};
const erase = () => {
  number.value = number.value.slice(0, -1);
};
const clear = () => {
  number.value = '';
};

const call = () => {
  if (!number.value) return;
  const error = dial(number.value);
  if (error) {
    useAlert(t(`OUTSIDER_VOICE.PHONE.ERRORS.${error}`));
    return;
  }
  number.value = '';
};

const favorite = computed(() => isFavorite(number.value));
const star = () => {
  if (!number.value) return;
  toggleFavorite({ number: number.value, name: who.value.split(' · ')[0] });
};

const choose = value => {
  setLine(value);
  choosing.value = false;
};

// teclado do computador (e colar um número)
useEventListener(window, 'keydown', event => {
  if (phone.call && phone.call.state !== 'ended') return;
  const target = event.target;
  if (target?.closest?.('input, textarea, [contenteditable="true"]')) return;
  if (/^[0-9*#]$/.test(event.key)) press(event.key);
  else if (event.key === 'Backspace') erase();
  else if (event.key === 'Enter') call();
  else return;
  event.preventDefault();
});
useEventListener(window, 'paste', event => {
  if (event.target?.closest?.('input, textarea, [contenteditable="true"]'))
    return;
  const text = event.clipboardData?.getData('text') || '';
  const digits = text.replace(/[^\d*#]/g, '').slice(0, MAX_DIGITS);
  if (digits) number.value = digits;
});
</script>

<template>
  <div
    class="relative flex flex-col overflow-hidden text-white outsider-dial-bg"
  >
    <div class="flex flex-col items-center px-4 pt-3 shrink-0">
      <div class="flex items-center justify-center w-full gap-2">
        <span class="size-10" />
        <button
          v-if="phone.outbound && line"
          type="button"
          class="flex items-center flex-1 min-w-0 justify-center gap-1.5 px-3 py-1.5 text-[12.5px] rounded-full bg-white/10 active:bg-white/20"
          data-testid="outsider-tech-line"
          @click="choosing = true"
        >
          <span class="i-lucide-phone size-3.5 shrink-0" />
          <span class="truncate">
            {{ t('OUTSIDER_VOICE.TECH.LINE_OUT', { line: lineLabel(line) }) }}
          </span>
          <span class="i-lucide-chevron-down size-3.5 shrink-0" />
        </button>
        <p
          v-else
          class="flex-1 px-3 py-1.5 mb-0 text-[12.5px] text-center rounded-full bg-white/10"
        >
          {{
            phone.outbound
              ? t('OUTSIDER_VOICE.TECH.EXTENSION', {
                  extension: phone.extension,
                })
              : t('OUTSIDER_VOICE.TECH.ONLY_EXTENSIONS')
          }}
        </p>
        <button
          type="button"
          class="grid rounded-full size-10 place-content-center shrink-0 active:bg-white/15"
          :aria-label="t('OUTSIDER_VOICE.TECH.TABS.PERFIL')"
          data-testid="outsider-tech-tab-perfil"
          @click="$emit('open', 'perfil')"
        >
          <span class="i-lucide-settings size-5" />
        </button>
      </div>

      <span
        class="w-full mt-5 text-[2.15rem] font-medium leading-tight tracking-wide text-center truncate tabular-nums min-h-11"
        data-testid="outsider-tech-number"
      >
        {{ shown }}
      </span>
      <p class="h-5 mt-0.5 mb-0 text-[13.5px] opacity-85 truncate max-w-full">
        {{ who }}
      </p>
      <TechShortcuts
        tab="teclado"
        class="mt-5 mb-6 outsider-dial-shortcuts"
        @open="$emit('open', $event)"
      />
    </div>

    <div
      class="flex flex-col justify-center flex-1 min-h-0 outsider-dial-low outsider-dial-lower"
    >
      <div class="grid grid-cols-3 px-6 outsider-dial-pad">
        <button
          v-for="[digit, letters] in KEYS"
          :key="digit"
          type="button"
          class="outsider-dial-key"
          :data-testid="`outsider-tech-key-${digit}`"
          @click="press(digit)"
        >
          <b>{{ digit }}</b>
          <span>{{ letters }}</span>
        </button>
      </div>

      <div
        class="grid items-center grid-cols-3 px-14 mt-3 mb-4 justify-items-center"
      >
        <button
          type="button"
          class="grid size-12 place-content-center"
          :class="number ? 'opacity-90' : 'opacity-0 pointer-events-none'"
          :aria-label="t('OUTSIDER_VOICE.TECH.FAVORITE')"
          @click="star"
        >
          <span
            :class="
              favorite ? 'i-ph-star-fill text-[#d9f99d]' : 'i-lucide-star'
            "
            class="size-6"
          />
        </button>
        <button
          type="button"
          class="outsider-dial-call"
          :disabled="!number"
          :aria-label="t('OUTSIDER_VOICE.TECH.CALL')"
          data-testid="outsider-tech-call"
          @click="call"
        >
          <span class="i-lucide-phone size-8" />
        </button>
        <button
          type="button"
          class="grid size-12 place-content-center"
          :class="number ? 'opacity-90' : 'opacity-0 pointer-events-none'"
          :aria-label="t('OUTSIDER_VOICE.TECH.ERASE')"
          @click="erase"
          @contextmenu.prevent="clear"
          @dblclick="clear"
        >
          <span class="i-lucide-delete size-7" />
        </button>
      </div>
    </div>

    <div
      v-if="choosing"
      class="absolute inset-0 z-20 flex items-end bg-black/40"
      @click.self="choosing = false"
    >
      <div
        class="w-full p-4 pb-6 rounded-t-3xl bg-n-solid-1"
        data-testid="outsider-tech-lines"
      >
        <p class="mb-1 text-base font-semibold text-n-slate-12">
          {{ t('OUTSIDER_VOICE.TECH.LINE_TITLE') }}
        </p>
        <p class="mb-3 text-sm text-n-slate-11">
          {{ t('OUTSIDER_VOICE.TECH.LINE_HINT') }}
        </p>
        <button
          type="button"
          class="outsider-tech-option"
          :class="{ 'is-on': !phone.chosenLine }"
          @click="choose('')"
        >
          <span class="flex-1 text-left">
            {{ t('OUTSIDER_VOICE.TECH.LINE_AUTO') }}
            <span v-if="phone.line" class="block text-xs text-n-slate-11">
              {{ lineLabel(phone.line) }}
            </span>
          </span>
          <span v-if="!phone.chosenLine" class="i-lucide-check size-5" />
        </button>
        <button
          v-for="item in phone.lines"
          :key="item.number"
          type="button"
          class="outsider-tech-option"
          :class="{ 'is-on': phone.chosenLine === item.number }"
          @click="choose(item.number)"
        >
          <span class="flex-1 text-left">{{ lineLabel(item) }}</span>
          <span
            v-if="phone.chosenLine === item.number"
            class="i-lucide-check size-5"
          />
        </button>
      </div>
    </div>
  </div>
</template>

<style scoped>
.outsider-dial-pad {
  row-gap: 0.5rem;
}

/* o verde vai até o fim da tela, por baixo da barra do Chatwoot */
.outsider-dial-lower {
  padding-bottom: var(--outsider-tech-bar, 0px);
}

.outsider-dial-key {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  height: 4.6rem;
  border-radius: 1.25rem;
  color: #fff;
  touch-action: manipulation;
  transition: background 0.12s;
}

.outsider-dial-key:active {
  background: rgba(255, 255, 255, 0.12);
}

.outsider-dial-key b {
  font-size: 2.6rem;
  font-weight: 400;
  line-height: 1;
}

.outsider-dial-key span {
  height: 0.9rem;
  margin-top: 0.3rem;
  font-size: 0.78rem;
  font-weight: 600;
  letter-spacing: 0.14em;
  color: #c4f59c;
}

.outsider-dial-call {
  width: 4.9rem;
  height: 4.9rem;
  border-radius: 50%;
  display: flex;
  align-items: center;
  justify-content: center;
  background: #90eb54;
  color: #033d22;
  box-shadow: 0 0 0 9px rgba(144, 235, 84, 0.22);
  touch-action: manipulation;
}

.outsider-dial-call:disabled {
  opacity: 0.6;
}

.outsider-tech-option {
  display: flex;
  width: 100%;
  align-items: center;
  gap: 0.75rem;
  padding: 0.75rem;
  border-radius: 0.75rem;
  font-size: 0.9rem;
  color: rgb(var(--slate-12));
}

.outsider-tech-option.is-on {
  background: rgb(var(--slate-3));
  font-weight: 600;
}

@media (max-height: 780px) {
  .outsider-dial-key {
    height: 3.75rem;
  }

  .outsider-dial-key b {
    font-size: 2.3rem;
  }

  .outsider-dial-call {
    width: 4.4rem;
    height: 4.4rem;
  }

  .outsider-dial-shortcuts {
    margin-top: 0.75rem;
    margin-bottom: 1rem;
  }
}

@media (max-height: 660px) {
  .outsider-dial-key {
    height: 3.3rem;
  }

  .outsider-dial-key b {
    font-size: 1.8rem;
  }
}
</style>
