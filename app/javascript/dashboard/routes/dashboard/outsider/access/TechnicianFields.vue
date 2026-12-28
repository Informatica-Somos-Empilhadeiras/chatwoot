<script setup>
// OUTSIDER (conta Técnico): filial e ramal do técnico dentro de Editar agente (Configurações > Agentes), com o próximo
// ramal livre já sugerido para quem está virando técnico, e o quadro do que ele pode fazer.
import { onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { loadPeople, peopleState } from './technicianRole';
import TechnicianRules from './TechnicianRules.vue';

const props = defineProps({
  suggest: { type: Boolean, default: false },
});

const branch = defineModel('branch', { type: String, default: '' });
const extension = defineModel('extension', { type: String, default: '' });

const { t } = useI18n();
const suggested = ref('');

onMounted(async () => {
  await loadPeople();
  if (!props.suggest || extension.value) return;
  suggested.value = peopleState.suggested;
  extension.value = peopleState.suggested;
});
</script>

<template>
  <div class="w-full" data-testid="outsider-technician-fields">
    <div class="grid gap-x-4 sm:grid-cols-2">
      <label>
        {{ t('OUTSIDER_ACCESS.PEOPLE.BRANCH') }}
        <select v-model="branch" data-testid="outsider-technician-branch">
          <option value="">{{ t('OUTSIDER_ACCESS.PEOPLE.NO_BRANCH') }}</option>
          <option
            v-for="item in peopleState.voice.branches"
            :key="item.id"
            :value="item.id"
          >
            {{ item.name }}
          </option>
        </select>
      </label>
      <label>
        {{ t('OUTSIDER_ACCESS.PEOPLE.EXTENSION_LABEL') }}
        <input
          v-model="extension"
          type="text"
          inputmode="numeric"
          maxlength="3"
          :placeholder="t('OUTSIDER_ACCESS.PEOPLE.EXTENSION_PLACEHOLDER')"
          data-testid="outsider-technician-extension"
        />
        <span
          v-if="suggested && extension === suggested"
          class="block -mt-3 mb-4 text-xs font-normal text-n-teal-11"
        >
          {{ t('OUTSIDER_ACCESS.PEOPLE.EXTENSION_SUGGESTED') }}
        </span>
      </label>
    </div>
    <TechnicianRules :numbers="peopleState.voice.numbers" class="mb-4" />
  </div>
</template>
