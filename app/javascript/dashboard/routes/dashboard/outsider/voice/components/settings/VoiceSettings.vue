<script setup>
// OUTSIDER: Telefonia > Configurações (Entrega 22; ver app/services/outsider/voice/settings.rb). Os dados que a
// operadora manda (colados no quadro de texto ou digitados), os números por estado, os ramais e as regras de
// toque. Mostra também se a central está conectada, registrada na operadora e quais ramais estão online.
// Entrega 26: avisa quando a central precisa ser recriada para a URA falar.
// Entrega 26e: diz de onde a central recebe o plano de discagem e se o servidor do Chatwoot já roda esta versão.
// Entrega 25: a mesma tela mostra também as partes Gravações, Custos e Filiais (prop part), cada uma no seu
// item do menu, e salva tudo junto como antes.
// Aviso ao salvar (2026-12): erro de campo de outra parte ou sem destaque vira aviso dizendo onde está, e a tela
// rola até o campo em vermelho; ramal de quem saiu da conta não vai mais para o servidor.
import { ref, computed, onMounted, nextTick } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import VoiceAPI from 'dashboard/api/outsider/voice';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import SettingsSection from '../../../crm/components/settings/SettingsSection.vue';
import { errorMessage } from '../../../crm/helpers';
import { STATES, stateForNumber } from '../../brazil';
import { formatPhone } from '../../format';
import { parseOperatorText } from '../../operatorText';
import RecordingSettings from './RecordingSettings.vue';
import CostSettings from './CostSettings.vue';
import BranchSettings from './BranchSettings.vue';

const props = defineProps({
  // central | recording | costs | branches
  part: { type: String, default: 'central' },
});

const FIRST_EXTENSION = 201;

const { t } = useI18n();

const heading = computed(() =>
  props.part === 'central'
    ? {
        title: t('OUTSIDER_VOICE.SETTINGS.TITLE'),
        description: t('OUTSIDER_VOICE.SETTINGS.DESCRIPTION'),
      }
    : {
        title: t(`OUTSIDER_VOICE.SETTINGS.${props.part.toUpperCase()}.TITLE`),
        description: t(
          `OUTSIDER_VOICE.SETTINGS.${props.part.toUpperCase()}.DESCRIPTION`
        ),
      }
);

// R$ com vírgula na tela; o servidor aceita os dois
const decimal = value => {
  const number = Number(value || 0);
  const places = (String(number).split('.')[1] || '').length;
  return number.toFixed(Math.max(2, places)).replace('.', ',');
};

const form = ref(null);
const status = ref({});
// comando para recriar a central no servidor (Entrega 26), mostrado no aviso de central desatualizada
const REBUILD_COMMAND = 'docker compose up -d --build central';
// onde ver por que a central não conseguiu preparar um áudio da URA (Entrega 26f)
const AUDIO_LOG_COMMAND = 'docker compose logs --tail 200 central';
// Entrega 26e: o estado do plano de discagem vem do servidor (Outsider::Voice::CentralStatus)
const DIALPLAN_DOTS = {
  ok: 'bg-n-teal-9',
  waiting: 'bg-n-amber-9',
  other: 'bg-n-ruby-9',
  missing: 'bg-n-ruby-9',
};
const DIALPLAN_PROBLEMS = ['other', 'missing'];
const install = ref({});
const people = ref([]);
const password = ref('');
const ipsText = ref('');
const pasteText = ref('');
const pasteResult = ref('');
const errors = ref([]);
const isLoading = ref(true);
const isSaving = ref(false);

const stateOptions = STATES.map(state => ({ value: state, label: state }));
// fuso dos números da Telefonia (Entrega 24); a mesma lista de Outsider::Voice::Settings::ZONES
const ZONES = [
  'America/Sao_Paulo',
  'America/Bahia',
  'America/Fortaleza',
  'America/Recife',
  'America/Belem',
  'America/Manaus',
  'America/Cuiaba',
  'America/Campo_Grande',
  'America/Porto_Velho',
  'America/Boa_Vista',
  'America/Rio_Branco',
  'America/Noronha',
];
const zoneOptions = computed(() =>
  ZONES.map(zone => ({
    value: zone,
    label: t(
      `OUTSIDER_VOICE.SETTINGS.ZONES.${zone.split('/')[1].toUpperCase()}`
    ),
  }))
);
const optionsFor = (keys, prefix) =>
  keys.map(key => ({ value: key, label: t(`${prefix}.${key}`) }));
const transportOptions = ['udp', 'tcp'].map(key => ({
  value: key,
  label: key.toUpperCase(),
}));
const authOptions = computed(() =>
  optionsFor(['register', 'ip'], 'OUTSIDER_VOICE.SETTINGS.TRUNK.AUTH_OPTIONS')
);
const dialOptions = computed(() =>
  optionsFor(
    ['ddd', 'zero_ddd', 'country'],
    'OUTSIDER_VOICE.SETTINGS.TRUNK.DIAL_FORMATS'
  )
);

const hasError = key => errors.value.includes(key);

const centralUrl = computed(
  () =>
    `http://127.0.0.1:3000/outsider/voice/central/${install.value.account_id}`
);

const peopleById = computed(() =>
  Object.fromEntries(people.value.map(person => [String(person.id), person]))
);

// Tudo é salvo junto: um campo errado de outra parte (ou sem destaque na tela) dava só "Confira os campos marcados
// em vermelho" sem nada em vermelho. Aqui sai a parte de cada campo e os que esta tela pinta de vermelho.
const PART_OF = [
  [/^recording_days$/, 'recording'],
  [/^costs\./, 'costs'],
  [/^branches/, 'branches'],
];
const MARKED = [
  /^trunk\.(host|port|ips)$/,
  /^numbers\.\d+\.(number|state)$/,
  /^agents\.\d+\.(extension|state)$/,
  /^(ring_seconds|ws_url|public_ip)$/,
  /^recording_days$/,
  /^costs\.rates\./,
  /^branches\.\d+\.name$/,
];
const CENTRAL_GROUPS = {
  trunk: 'PASTE',
  dial_format: 'PASTE',
  numbers: 'NUMBERS',
  agents: 'AGENTS',
};
const partOf = key =>
  PART_OF.find(([pattern]) => pattern.test(key))?.[1] || 'central';
const sectionName = part =>
  t(`OUTSIDER_VOICE.SECTION.SETTINGS.${part.toUpperCase()}`);
const isMarked = key => {
  const [group, id] = key.split('.');
  if (group === 'agents' && !peopleById.value[id]) return false;
  return partOf(key) === props.part && MARKED.some(rule => rule.test(key));
};
const placeOf = key => {
  const part = partOf(key);
  if (part !== 'central') return sectionName(part);
  const [group, id] = key.split('.');
  let place = t(
    `OUTSIDER_VOICE.SETTINGS.${CENTRAL_GROUPS[group] || 'RINGING'}.TITLE`
  );
  if (group === 'agents') {
    const name =
      peopleById.value[id]?.name || t('OUTSIDER_VOICE.SETTINGS.ERRORS.GONE');
    place = `${place} (${name})`;
  }
  return props.part === 'central'
    ? place
    : `${sectionName('central')} › ${place}`;
};
const scrollToError = async () => {
  await nextTick();
  document
    .querySelector(
      'input.error, select.outline-n-red-9, textarea.outline-n-ruby-9'
    )
    ?.scrollIntoView({ behavior: 'smooth', block: 'center' });
};
const warnInvalid = () => {
  const hidden = errors.value.filter(key => !isMarked(key));
  useAlert(
    hidden.length
      ? t('OUTSIDER_VOICE.SETTINGS.ERRORS.HIDDEN', {
          places: [...new Set(hidden.map(placeOf))].join('; '),
        })
      : t('OUTSIDER_VOICE.SETTINGS.INVALID')
  );
  if (errors.value.some(isMarked)) scrollToError();
};

const connectedNames = computed(() =>
  (status.value.extensions || [])
    .map(extension => {
      const entry = Object.entries(form.value.agents).find(
        ([, agent]) => agent.extension === extension
      );
      const name = entry && peopleById.value[entry[0]]?.name;
      return name ? `${extension} (${name})` : extension;
    })
    .join(', ')
);

const registrationLabel = computed(() => {
  const key = status.value.registration || 'NONE';
  const path = `OUTSIDER_VOICE.SETTINGS.STATUS.REGISTRATION.${key}`;
  return t(path) === path
    ? t('OUTSIDER_VOICE.SETTINGS.STATUS.REGISTRATION.NONE')
    : t(path);
});

const dialplanLabel = computed(() => {
  const { dialplan, dialplan_at: at, chatwoot } = status.value;
  if (dialplan === 'ok')
    return t('OUTSIDER_VOICE.SETTINGS.STATUS.DIALPLAN_OK', {
      time: new Date(at).toLocaleTimeString(),
    });
  if (dialplan === 'other')
    return t('OUTSIDER_VOICE.SETTINGS.STATUS.OTHER_CHATWOOT', {
      version: chatwoot || t('OUTSIDER_VOICE.SETTINGS.STATUS.OLD_VERSION'),
    });
  if (dialplan === 'waiting')
    return t('OUTSIDER_VOICE.SETTINGS.STATUS.DIALPLAN_WAITING');
  return t('OUTSIDER_VOICE.SETTINGS.STATUS.DIALPLAN_MISSING');
});

const centralLabel = computed(() => {
  if (status.value.online) return t('OUTSIDER_VOICE.SETTINGS.STATUS.ONLINE');
  if (!status.value.seen_at) return t('OUTSIDER_VOICE.SETTINGS.STATUS.NEVER');
  return t('OUTSIDER_VOICE.SETTINGS.STATUS.OFFLINE', {
    time: new Date(status.value.seen_at).toLocaleString(),
  });
});

const apply = data => {
  const settings = JSON.parse(JSON.stringify(data.settings));
  settings.numbers = settings.numbers.map(row => ({
    ...row,
    number: formatPhone(row.number),
  }));
  data.people.forEach(person => {
    settings.agents[person.id] ||= { extension: '', state: '', enabled: false };
    settings.agents[person.id].state ||= '';
    settings.agents[person.id].branch ||= '';
  });
  Object.values(settings.costs.rates).forEach(rate => {
    rate.minute = decimal(rate.minute);
    rate.call = decimal(rate.call);
  });
  form.value = settings;
  ipsText.value = settings.trunk.ips.join('\n');
  password.value = '';
  status.value = data.status;
  install.value = data.install;
  people.value = data.people;
};

const load = async () => {
  isLoading.value = true;
  try {
    const { data } = await VoiceAPI.getSettings();
    apply(data);
  } catch (error) {
    useAlert(errorMessage(t, error));
  } finally {
    isLoading.value = false;
  }
};

// ligar o ramal de quem ainda não tem número: o próximo livre a partir do 201
const toggleAgent = agent => {
  agent.enabled = !agent.enabled;
  if (!agent.enabled || agent.extension) return;
  const used = Object.values(form.value.agents).map(row => row.extension);
  let next = FIRST_EXTENSION;
  while (used.includes(String(next))) next += 1;
  agent.extension = String(next);
};

const addNumber = (number = '') => {
  form.value.numbers.push({
    number: formatPhone(number),
    state: stateForNumber(number),
    label: '',
  });
};

const suggestState = row => {
  row.state ||= stateForNumber(row.number);
};

const fillFromText = () => {
  const { trunk, numbers } = parseOperatorText(pasteText.value);
  const found = [
    'host',
    'port',
    'transport',
    'username',
    'auth_username',
    'password',
    'ips',
  ].filter(key => (key === 'ips' ? trunk.ips.length : trunk[key]));
  if (!found.length && !numbers.length) {
    pasteResult.value = t('OUTSIDER_VOICE.SETTINGS.PASTE.NOTHING');
    return;
  }
  const { password: pasted, ips, ...rest } = trunk;
  Object.assign(form.value.trunk, rest);
  if (pasted) password.value = pasted;
  if (ips.length) ipsText.value = ips.join('\n');
  const known = form.value.numbers.map(row => row.number.replace(/\D/g, ''));
  numbers
    .filter(number => !known.some(digits => digits.endsWith(number)))
    .forEach(number => addNumber(number));
  pasteResult.value = t('OUTSIDER_VOICE.SETTINGS.PASTE.FILLED', {
    fields: [...found, ...(numbers.length ? ['numbers'] : [])]
      .map(key => t(`OUTSIDER_VOICE.SETTINGS.PASTE.FIELDS.${key}`))
      .join(', '),
  });
};

const payload = () => {
  const { password_set: passwordSet, ...trunk } = form.value.trunk;
  return {
    ...form.value,
    trunk: {
      ...trunk,
      password: password.value,
      ips: ipsText.value.split(/[\s,;]+/).filter(Boolean),
    },
    // só quem ainda está na conta (ramal de quem saiu não tem linha na tela para corrigir)
    agents: Object.fromEntries(
      Object.entries(form.value.agents).filter(
        ([id, agent]) =>
          peopleById.value[id] &&
          (agent.extension || agent.enabled || agent.branch)
      )
    ),
    // filial nova que ficou sem nome não vai
    branches: form.value.branches.filter(branch => branch.name.trim()),
  };
};

const save = async () => {
  isSaving.value = true;
  errors.value = [];
  try {
    const { data } = await VoiceAPI.updateSettings(payload());
    apply(data);
    useAlert(t('OUTSIDER_VOICE.SETTINGS.SAVED'));
  } catch (error) {
    errors.value = error?.response?.data?.fields || [];
    if (errors.value.length) warnInvalid();
    else useAlert(errorMessage(t, error));
  } finally {
    isSaving.value = false;
  }
};

onMounted(load);
</script>

<template>
  <SettingsSection :title="heading.title" :description="heading.description">
    <template #actions>
      <Button
        size="sm"
        :label="t('OUTSIDER_CRM.SAVE')"
        :is-loading="isSaving"
        :disabled="isLoading"
        data-testid="voice-settings-save"
        @click="save"
      />
    </template>

    <Spinner v-if="isLoading" :size="20" class="text-n-slate-10" />
    <RecordingSettings
      v-else-if="part === 'recording'"
      v-model:form="form"
      :errors="errors"
    />
    <CostSettings
      v-else-if="part === 'costs'"
      v-model:form="form"
      :errors="errors"
    />
    <BranchSettings
      v-else-if="part === 'branches'"
      v-model:form="form"
      :people="people"
      :errors="errors"
    />
    <template v-else>
      <!-- central: ligada, conectada, registrada e ramais online -->
      <div
        class="flex flex-col gap-3 p-4 outline outline-1 -outline-offset-1 outline-n-container rounded-xl bg-n-solid-2"
      >
        <label class="flex items-start gap-3 cursor-pointer">
          <Switch v-model="form.enabled" class="mt-0.5" />
          <span class="flex flex-col gap-0.5">
            <span class="text-sm font-medium text-n-slate-12">
              {{ t('OUTSIDER_VOICE.SETTINGS.ENABLED') }}
            </span>
            <span class="text-xs text-n-slate-11">
              {{ t('OUTSIDER_VOICE.SETTINGS.ENABLED_HELP') }}
            </span>
          </span>
        </label>
        <ul
          class="flex flex-col gap-1.5 pt-3 mb-0 text-sm list-none border-t border-n-weak"
          data-testid="voice-central-status"
        >
          <li class="flex items-center gap-2">
            <span
              class="rounded-full size-2 shrink-0"
              :class="status.online ? 'bg-n-teal-9' : 'bg-n-ruby-9'"
            />
            <span class="text-n-slate-12">{{ centralLabel }}</span>
          </li>
          <li v-if="status.online" class="flex items-center gap-2">
            <span
              class="rounded-full size-2 shrink-0"
              :class="
                status.registration === 'Registered'
                  ? 'bg-n-teal-9'
                  : 'bg-n-amber-9'
              "
            />
            <span class="text-n-slate-12">{{ registrationLabel }}</span>
          </li>
          <li v-if="status.online" class="flex items-center gap-2">
            <span class="rounded-full size-2 shrink-0 bg-n-slate-8" />
            <span class="text-n-slate-11">
              {{
                connectedNames
                  ? t('OUTSIDER_VOICE.SETTINGS.STATUS.EXTENSIONS', {
                      list: connectedNames,
                    })
                  : t('OUTSIDER_VOICE.SETTINGS.STATUS.NO_EXTENSIONS')
              }}
            </span>
          </li>
          <!-- Entrega 26e: o servidor do Chatwoot ainda roda o código de antes desta tela (não foi reiniciado) -->
          <li
            v-if="!status.dialplan"
            class="flex items-start gap-2 px-2 py-1.5 -mx-2 rounded-lg bg-n-ruby-3 text-n-ruby-11"
            data-testid="voice-server-outdated"
          >
            <span class="rounded-full size-2 shrink-0 mt-1.5 bg-n-ruby-9" />
            <span>
              {{
                t('OUTSIDER_VOICE.SETTINGS.STATUS.SERVER_OUTDATED', {
                  version:
                    status.telephony_version ||
                    t('OUTSIDER_VOICE.SETTINGS.STATUS.OLD_VERSION'),
                })
              }}
            </span>
          </li>
          <!-- Entrega 26e: de onde a central recebe o plano de discagem (escuta, sussurro e URA) -->
          <li
            v-else-if="status.online"
            class="flex items-start gap-2"
            data-testid="voice-central-dialplan"
          >
            <span
              class="rounded-full size-2 shrink-0 mt-1.5"
              :class="DIALPLAN_DOTS[status.dialplan]"
            />
            <span
              :class="
                DIALPLAN_PROBLEMS.includes(status.dialplan)
                  ? 'text-n-ruby-11'
                  : 'text-n-slate-12'
              "
            >
              {{ dialplanLabel }}
            </span>
          </li>
          <!-- Entrega 26: central sem os programas de áudio da URA (contêiner não recriado) -->
          <li
            v-if="status.online && !status.ivr_ready"
            class="flex items-start gap-2 px-2 py-1.5 -mx-2 rounded-lg bg-n-amber-3 text-n-amber-11"
            data-testid="voice-central-outdated"
          >
            <span class="rounded-full size-2 shrink-0 mt-1.5 bg-n-amber-9" />
            <span class="flex flex-col gap-0.5">
              <span>{{ t('OUTSIDER_VOICE.SETTINGS.STATUS.OUTDATED') }}</span>
              <code class="text-xs">{{ REBUILD_COMMAND }}</code>
            </span>
          </li>
          <!-- Entrega 26f: a central não tinha um áudio da URA e a ligação tocou para os vendedores -->
          <li
            v-if="status.ivr_audio_missing"
            class="flex items-start gap-2 px-2 py-1.5 -mx-2 rounded-lg bg-n-amber-3 text-n-amber-11"
            data-testid="voice-central-audio-missing"
          >
            <span class="rounded-full size-2 shrink-0 mt-1.5 bg-n-amber-9" />
            <span class="flex flex-col gap-0.5">
              <span>
                {{
                  t('OUTSIDER_VOICE.SETTINGS.STATUS.IVR_AUDIO_MISSING', {
                    flow: status.ivr_audio_missing.flow,
                    time: new Date(
                      status.ivr_audio_missing.at
                    ).toLocaleString(),
                  })
                }}
              </span>
              <code class="text-xs">{{ AUDIO_LOG_COMMAND }}</code>
            </span>
          </li>
          <li class="flex items-center gap-2">
            <span
              class="rounded-full size-2 shrink-0"
              :class="install.token_set ? 'bg-n-teal-9' : 'bg-n-ruby-9'"
            />
            <span class="text-n-slate-11">
              {{
                install.token_set
                  ? t('OUTSIDER_VOICE.SETTINGS.STATUS.TOKEN_OK')
                  : t('OUTSIDER_VOICE.SETTINGS.STATUS.TOKEN_MISSING')
              }}
            </span>
          </li>
          <li class="flex flex-wrap items-center gap-2 text-xs text-n-slate-11">
            {{ t('OUTSIDER_VOICE.SETTINGS.STATUS.CENTRAL_URL') }}
            <code
              class="px-1.5 py-0.5 rounded bg-n-alpha-2 text-n-slate-12 break-all"
            >
              {{ centralUrl }}
            </code>
          </li>
          <li
            class="flex items-center gap-2 text-xs text-n-slate-11"
            data-testid="voice-telephony-version"
          >
            {{
              t('OUTSIDER_VOICE.SETTINGS.STATUS.VERSION', {
                version: status.telephony_version || '—',
              })
            }}
          </li>
        </ul>
      </div>

      <!-- operadora: colar o texto ou preencher -->
      <div
        class="flex flex-col gap-4 p-4 outline outline-1 -outline-offset-1 outline-n-container rounded-xl bg-n-solid-2"
      >
        <div class="flex flex-col gap-1">
          <h4 class="mb-0 text-sm font-medium text-n-slate-12">
            {{ t('OUTSIDER_VOICE.SETTINGS.PASTE.TITLE') }}
          </h4>
          <p class="mb-0 text-xs text-n-slate-11">
            {{ t('OUTSIDER_VOICE.SETTINGS.PASTE.DESCRIPTION') }}
          </p>
        </div>
        <div class="flex flex-col gap-2">
          <textarea
            v-model="pasteText"
            rows="4"
            :placeholder="t('OUTSIDER_VOICE.SETTINGS.PASTE.PLACEHOLDER')"
            class="w-full !mb-0 px-3 py-2 text-sm rounded-lg resize-y reset-base bg-n-alpha-black2 text-n-slate-12 outline outline-1 -outline-offset-1 outline-n-weak focus:outline-n-brand"
            data-testid="voice-paste"
          />
          <div class="flex flex-wrap items-center gap-3">
            <Button
              size="sm"
              variant="faded"
              color="slate"
              icon="i-lucide-wand-sparkles"
              :label="t('OUTSIDER_VOICE.SETTINGS.PASTE.APPLY')"
              :disabled="!pasteText.trim()"
              data-testid="voice-paste-apply"
              @click="fillFromText"
            />
            <span
              v-if="pasteResult"
              class="text-xs text-n-slate-11"
              data-testid="voice-paste-result"
            >
              {{ pasteResult }}
            </span>
          </div>
        </div>

        <div class="grid gap-3 pt-4 border-t sm:grid-cols-2 border-n-weak">
          <Input
            v-model="form.trunk.host"
            :label="t('OUTSIDER_VOICE.SETTINGS.TRUNK.HOST')"
            placeholder="sip.operadora.com.br"
            :message-type="hasError('trunk.host') ? 'error' : 'info'"
          />
          <div class="grid grid-cols-2 gap-3">
            <Input
              v-model="form.trunk.port"
              type="number"
              :label="t('OUTSIDER_VOICE.SETTINGS.TRUNK.PORT')"
              :message-type="hasError('trunk.port') ? 'error' : 'info'"
            />
            <label class="flex flex-col gap-1">
              <span class="text-sm font-medium text-n-slate-12">
                {{ t('OUTSIDER_VOICE.SETTINGS.TRUNK.TRANSPORT') }}
              </span>
              <Select
                v-model="form.trunk.transport"
                :options="transportOptions"
              />
            </label>
          </div>
          <label class="flex flex-col gap-1">
            <span class="text-sm font-medium text-n-slate-12">
              {{ t('OUTSIDER_VOICE.SETTINGS.TRUNK.AUTH') }}
            </span>
            <Select v-model="form.trunk.auth" :options="authOptions" />
          </label>
          <label class="flex flex-col gap-1">
            <span class="text-sm font-medium text-n-slate-12">
              {{ t('OUTSIDER_VOICE.SETTINGS.TRUNK.DIAL_FORMAT') }}
            </span>
            <Select v-model="form.dial_format" :options="dialOptions" />
          </label>
          <template v-if="form.trunk.auth === 'register'">
            <Input
              v-model="form.trunk.username"
              :label="t('OUTSIDER_VOICE.SETTINGS.TRUNK.USERNAME')"
              autocomplete="off"
            />
            <Input
              v-model="form.trunk.auth_username"
              :label="t('OUTSIDER_VOICE.SETTINGS.TRUNK.AUTH_USERNAME')"
              autocomplete="off"
            />
            <Input
              v-model="password"
              type="password"
              autocomplete="new-password"
              :label="t('OUTSIDER_VOICE.SETTINGS.TRUNK.PASSWORD')"
              :message="
                form.trunk.password_set
                  ? t('OUTSIDER_VOICE.SETTINGS.TRUNK.PASSWORD_SET')
                  : ''
              "
            />
          </template>
          <label class="flex flex-col gap-1 sm:col-span-2">
            <span class="text-sm font-medium text-n-slate-12">
              {{ t('OUTSIDER_VOICE.SETTINGS.TRUNK.IPS') }}
            </span>
            <textarea
              v-model="ipsText"
              rows="2"
              placeholder="200.150.10.20"
              class="w-full !mb-0 px-3 py-2 text-sm rounded-lg resize-y reset-base bg-n-alpha-black2 text-n-slate-12 outline outline-1 -outline-offset-1 focus:outline-n-brand"
              :class="
                hasError('trunk.ips') ? 'outline-n-ruby-9' : 'outline-n-weak'
              "
            />
            <span class="text-xs text-n-slate-11">
              {{ t('OUTSIDER_VOICE.SETTINGS.TRUNK.IPS_HELP') }}
            </span>
          </label>
        </div>
      </div>

      <!-- números por estado -->
      <div
        class="overflow-hidden outline outline-1 -outline-offset-1 outline-n-container rounded-xl bg-n-solid-2"
      >
        <div class="flex flex-col gap-1 px-4 py-3 border-b border-n-weak">
          <h4 class="mb-0 text-sm font-medium text-n-slate-12">
            {{ t('OUTSIDER_VOICE.SETTINGS.NUMBERS.TITLE') }}
          </h4>
          <p class="mb-0 text-xs text-n-slate-11">
            {{ t('OUTSIDER_VOICE.SETTINGS.NUMBERS.DESCRIPTION') }}
          </p>
        </div>
        <p
          v-if="!form.numbers.length"
          class="px-4 py-3 mb-0 text-sm border-b text-n-slate-11 border-n-weak"
        >
          {{ t('OUTSIDER_VOICE.SETTINGS.NUMBERS.EMPTY') }}
        </p>
        <div
          v-for="(row, index) in form.numbers"
          :key="index"
          class="flex flex-wrap items-center gap-2 px-4 py-2 border-b border-n-weak"
          data-testid="voice-number-row"
        >
          <Input
            v-model="row.number"
            inputmode="tel"
            class="w-44"
            :placeholder="t('OUTSIDER_VOICE.SETTINGS.NUMBERS.NUMBER')"
            :message-type="
              hasError(`numbers.${index}.number`) ? 'error' : 'info'
            "
            @blur="suggestState(row)"
          />
          <Select
            v-model="row.state"
            :options="stateOptions"
            :placeholder="t('OUTSIDER_VOICE.SETTINGS.NUMBERS.STATE')"
            :error="hasError(`numbers.${index}.state`) ? ' ' : ''"
          />
          <Input
            v-model="row.label"
            class="flex-1 min-w-[8rem]"
            :placeholder="t('OUTSIDER_VOICE.SETTINGS.NUMBERS.LABEL')"
          />
          <Button
            icon="i-lucide-trash-2"
            size="sm"
            variant="ghost"
            color="slate"
            :title="t('OUTSIDER_VOICE.SETTINGS.NUMBERS.REMOVE')"
            @click="form.numbers.splice(index, 1)"
          />
        </div>
        <div class="px-4 py-2">
          <Button
            icon="i-lucide-plus"
            size="sm"
            variant="ghost"
            :label="t('OUTSIDER_VOICE.SETTINGS.NUMBERS.ADD')"
            @click="addNumber()"
          />
        </div>
      </div>

      <!-- ramais -->
      <div
        class="overflow-hidden outline outline-1 -outline-offset-1 outline-n-container rounded-xl bg-n-solid-2"
      >
        <div class="flex flex-col gap-1 px-4 py-3 border-b border-n-weak">
          <h4 class="mb-0 text-sm font-medium text-n-slate-12">
            {{ t('OUTSIDER_VOICE.SETTINGS.AGENTS.TITLE') }}
          </h4>
          <p class="mb-0 text-xs text-n-slate-11">
            {{ t('OUTSIDER_VOICE.SETTINGS.AGENTS.DESCRIPTION') }}
          </p>
        </div>
        <div
          v-for="person in people"
          :key="person.id"
          class="flex flex-wrap items-center justify-between gap-3 px-4 py-2 border-b border-n-weak last:border-0"
          data-testid="voice-agent-row"
        >
          <span class="flex items-center min-w-0 gap-2">
            <Avatar
              :name="person.name"
              :src="person.thumbnail"
              :size="24"
              rounded-full
            />
            <span class="text-sm truncate text-n-slate-12">
              {{ person.name }}
            </span>
          </span>
          <span class="flex items-center gap-2">
            <Input
              v-model="form.agents[person.id].extension"
              inputmode="numeric"
              maxlength="3"
              class="w-20"
              :placeholder="t('OUTSIDER_VOICE.SETTINGS.AGENTS.EXTENSION')"
              :message-type="
                hasError(`agents.${person.id}.extension`) ? 'error' : 'info'
              "
            />
            <Select
              v-model="form.agents[person.id].state"
              :options="stateOptions"
              :placeholder="t('OUTSIDER_VOICE.SETTINGS.AGENTS.STATE')"
              :error="hasError(`agents.${person.id}.state`) ? ' ' : ''"
            />
            <Switch
              :model-value="form.agents[person.id].enabled"
              @update:model-value="toggleAgent(form.agents[person.id])"
            />
          </span>
        </div>
      </div>

      <!-- toque e endereços -->
      <div
        class="flex flex-col gap-4 p-4 outline outline-1 -outline-offset-1 outline-n-container rounded-xl bg-n-solid-2"
      >
        <h4 class="mb-0 text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_VOICE.SETTINGS.RINGING.TITLE') }}
        </h4>
        <div class="grid gap-3 sm:grid-cols-2">
          <Input
            v-model="form.ring_seconds"
            type="number"
            min="10"
            max="60"
            :label="t('OUTSIDER_VOICE.SETTINGS.RINGING.RING_SECONDS')"
            :message="t('OUTSIDER_VOICE.SETTINGS.RINGING.RING_HELP')"
            :message-type="hasError('ring_seconds') ? 'error' : 'info'"
          />
          <label class="flex items-start gap-3 cursor-pointer sm:pt-6">
            <Switch v-model="form.owner_first" class="mt-0.5" />
            <span class="text-sm text-n-slate-12">
              {{ t('OUTSIDER_VOICE.SETTINGS.RINGING.OWNER_FIRST') }}
            </span>
          </label>
          <Input
            v-model="form.ws_url"
            :label="t('OUTSIDER_VOICE.SETTINGS.RINGING.WS_URL')"
            placeholder="wss://voz.suaempresa.com.br/ws"
            :message="t('OUTSIDER_VOICE.SETTINGS.RINGING.WS_URL_HELP')"
            :message-type="hasError('ws_url') ? 'error' : 'info'"
          />
          <Input
            v-model="form.public_ip"
            :label="t('OUTSIDER_VOICE.SETTINGS.RINGING.PUBLIC_IP')"
            placeholder="69.6.250.129"
            :message="t('OUTSIDER_VOICE.SETTINGS.RINGING.PUBLIC_IP_HELP')"
            :message-type="hasError('public_ip') ? 'error' : 'info'"
          />
          <label class="flex flex-col gap-1">
            <span class="text-sm font-medium text-n-slate-12">
              {{ t('OUTSIDER_VOICE.SETTINGS.RINGING.TIME_ZONE') }}
            </span>
            <Select
              v-model="form.time_zone"
              :options="zoneOptions"
              data-testid="voice-time-zone"
            />
            <span class="text-xs text-n-slate-11">
              {{ t('OUTSIDER_VOICE.SETTINGS.RINGING.TIME_ZONE_HELP') }}
            </span>
          </label>
        </div>
      </div>
    </template>
  </SettingsSection>
</template>
