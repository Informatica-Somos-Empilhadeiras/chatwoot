<script setup>
// OUTSIDER (app Somos Chat): aba Contatos do telefone: os contatos do Chatwoot com telefone, por nome, com busca.
// Um toque liga; a estrela guarda nos Favoritos; o balão abre a última conversa do contato.
import { computed, onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import ContactAPI from 'dashboard/api/contacts';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { dial } from '../phone';
import { formatPhone } from '../format';
import { isFavorite, toggleFavorite } from './favorites';

const WITH_PHONE = [
  {
    attribute_key: 'phone_number',
    filter_operator: 'not_equal_to',
    values: [''],
    query_operator: null,
  },
];

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const search = ref('');
const list = ref([]);
const page = ref(1);
const more = ref(false);
const loading = ref(false);

const load = async (reset = true) => {
  if (reset) page.value = 1;
  loading.value = true;
  const query = search.value.trim();
  try {
    const { data } = query
      ? await ContactAPI.search(query, page.value, 'name')
      : await ContactAPI.filter(page.value, 'name', { payload: WITH_PHONE });
    const rows = (data?.payload || []).filter(item => item.phone_number);
    list.value = reset ? rows : [...list.value, ...rows];
    more.value = (data?.payload || []).length >= 15;
  } catch {
    if (reset) list.value = [];
    more.value = false;
  } finally {
    loading.value = false;
  }
};

const loadMore = () => {
  page.value += 1;
  load(false);
};

const debounced = useDebounceFn(() => load(true), 350);
watch(search, debounced);
onMounted(() => load(true));

const sections = computed(() => {
  const map = new Map();
  list.value.forEach(item => {
    const letter = (item.name || '#').trim().charAt(0).toUpperCase() || '#';
    if (!map.has(letter)) map.set(letter, []);
    map.get(letter).push(item);
  });
  return [...map.entries()];
});

const call = item => {
  const error = dial(item.phone_number);
  if (error) useAlert(t(`OUTSIDER_VOICE.PHONE.ERRORS.${error}`));
};

const star = item =>
  toggleFavorite({
    number: item.phone_number,
    name: item.name,
    thumbnail: item.thumbnail,
  });

const openContact = item =>
  router.push({
    name: 'contacts_edit',
    params: { accountId: route.params.accountId, contactId: item.id },
  });
</script>

<template>
  <div>
    <label
      class="flex items-center gap-2 px-3 mx-3 mt-3 mb-1 rounded-full h-11 bg-n-alpha-2 text-n-slate-11"
    >
      <span class="i-lucide-search size-4 shrink-0" />
      <input
        v-model="search"
        type="search"
        class="flex-1 min-w-0 !mb-0 !p-0 !bg-transparent !border-0 !outline-none !shadow-none text-sm text-n-slate-12"
        :placeholder="t('OUTSIDER_VOICE.TECH.CONTACTS_SEARCH')"
      />
    </label>
    <p
      v-if="!loading && !list.length"
      class="px-6 py-10 text-sm text-center text-n-slate-11"
    >
      {{ t('OUTSIDER_VOICE.TECH.CONTACTS_EMPTY') }}
    </p>
    <template v-for="[letter, items] in sections" :key="letter">
      <p class="px-4 pt-3 pb-1 mb-0 text-xs font-bold text-[#00663B] dark:text-n-slate-11">
        {{ letter }}
      </p>
      <div
        v-for="item in items"
        :key="item.id"
        class="flex items-center gap-3 px-4 py-2"
      >
        <button type="button" class="shrink-0" @click="openContact(item)">
          <Avatar
            :name="item.name || ''"
            :src="item.thumbnail || ''"
            :size="44"
            rounded-full
          />
        </button>
        <button
          type="button"
          class="flex-1 min-w-0 text-left"
          @click="call(item)"
        >
          <span class="block text-[15px] font-semibold truncate text-n-slate-12">
            {{ item.name || formatPhone(item.phone_number) }}
          </span>
          <span class="block text-[13px] truncate text-n-slate-11">
            {{ formatPhone(item.phone_number) }}
          </span>
        </button>
        <button
          type="button"
          class="grid rounded-full size-9 place-content-center text-n-slate-10"
          :aria-label="t('OUTSIDER_VOICE.TECH.FAVORITE')"
          @click="star(item)"
        >
          <span
            :class="isFavorite(item.phone_number) ? 'i-ph-star-fill text-[#f5b800]' : 'i-lucide-star'"
            class="size-5"
          />
        </button>
        <button
          type="button"
          class="grid rounded-full size-10 place-content-center bg-[#e6f4ea] text-[#00663B]"
          :aria-label="t('OUTSIDER_VOICE.TECH.CALL_TO', { name: item.name })"
          @click="call(item)"
        >
          <span class="i-lucide-phone size-5" />
        </button>
      </div>
    </template>
    <button
      v-if="more && !loading"
      type="button"
      class="block mx-auto my-3 text-sm font-semibold text-[#00663B]"
      @click="loadMore"
    >
      {{ t('OUTSIDER_VOICE.TECH.LOAD_MORE') }}
    </button>
    <p v-if="loading" class="py-4 text-sm text-center text-n-slate-11">
      {{ t('OUTSIDER_VOICE.TECH.LOADING') }}
    </p>
  </div>
</template>
