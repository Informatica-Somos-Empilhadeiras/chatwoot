<script setup>
// OUTSIDER: o perfil no pé do trilho: a foto com o status. Clicando, abre para cima o menu da pessoa: o nome e a conta,
// status (online, ocupado, offline), trocar de conta (quem tem mais de uma), modo claro ou escuro e as mesmas opções do
// menu de perfil do Chatwoot (SidebarProfileMenu.vue).
import { computed } from 'vue';
import Auth from 'dashboard/api/auth';
import { useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import Icon from 'next/icon/Icon.vue';
import SidebarProfileMenuStatus from 'dashboard/components-next/sidebar/SidebarProfileMenuStatus.vue';
import CustomBrandPolicyWrapper from 'dashboard/components/CustomBrandPolicyWrapper.vue';
import {
  DropdownContainer,
  DropdownBody,
  DropdownSection,
  DropdownSeparator,
  DropdownItem,
} from 'next/dropdown-menu/base';

defineProps({
  isDark: { type: Boolean, default: false },
});

const emit = defineEmits([
  'toggleTheme',
  'openKeyShortcutModal',
  'showCreateAccountModal',
]);

const { t } = useI18n();

const currentUser = useMapGetter('getCurrentUser');
const availability = useMapGetter('getCurrentUserAvailability');
const accountId = useMapGetter('getCurrentAccountId');
const currentAccount = useMapGetter('getCurrentAccount');
const globalConfig = useMapGetter('globalConfig/get');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);

const name = computed(() => currentUser.value?.available_name || '');
const initials = computed(() =>
  name.value
    .split(/\s+/)
    .filter(Boolean)
    .filter((_, index, words) => index === 0 || index === words.length - 1)
    .map(word => word[0])
    .join('')
    .toUpperCase()
);
const accountName = computed(() => currentAccount.value?.name || '');

// ---------- trocar de conta (igual ao SidebarAccountSwitcher.vue) ----------
const accounts = computed(() =>
  [...(currentUser.value?.accounts || [])].sort((a, b) =>
    a.name.localeCompare(b.name)
  )
);
const canSwitch = computed(() => accounts.value.length > 1);
const changeAccount = id => {
  window.location.href = `/app/accounts/${id}/dashboard`;
};

// ---------- opções do perfil (as mesmas do SidebarProfileMenu.vue) ----------
const showChatSupport = computed(
  () =>
    isFeatureEnabledonAccount.value(
      accountId.value,
      FEATURE_FLAGS.CONTACT_CHATWOOT_SUPPORT_TEAM
    ) && globalConfig.value.chatwootInboxToken
);

const menuItems = computed(() =>
  [
    {
      show: showChatSupport.value,
      showOnCustomBrandedInstance: false,
      label: t('SIDEBAR_ITEMS.CONTACT_SUPPORT'),
      icon: 'i-lucide-life-buoy',
      click: () => window.$chatwoot?.toggle(),
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.KEYBOARD_SHORTCUTS'),
      icon: 'i-lucide-keyboard',
      click: () => emit('openKeyShortcutModal'),
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.PROFILE_SETTINGS'),
      icon: 'i-lucide-user-pen',
      link: { name: 'profile_settings_index' },
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.APPEARANCE'),
      icon: 'i-lucide-palette',
      click: () =>
        document
          .querySelector('ninja-keys')
          ?.open({ parent: 'appearance_settings' }),
    },
    {
      show: true,
      showOnCustomBrandedInstance: false,
      label: t('SIDEBAR_ITEMS.DOCS'),
      icon: 'i-lucide-book',
      link: 'https://www.chatwoot.com/hc/user-guide/en',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: true,
      showOnCustomBrandedInstance: false,
      label: t('SIDEBAR_ITEMS.CHANGELOG'),
      icon: 'i-lucide-scroll-text',
      link: 'https://www.chatwoot.com/changelog/',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: currentUser.value?.type === 'SuperAdmin',
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.SUPER_ADMIN_CONSOLE'),
      icon: 'i-lucide-castle',
      link: '/super_admin',
      nativeLink: true,
      target: '_blank',
    },
    {
      show: true,
      showOnCustomBrandedInstance: true,
      label: t('SIDEBAR_ITEMS.LOGOUT'),
      icon: 'i-lucide-power',
      click: Auth.logout,
    },
  ].filter(item => item.show)
);
</script>

<template>
  <DropdownContainer class="onav-me">
    <template #trigger="{ toggle, isOpen }">
      <button
        v-tooltip.right="isOpen ? null : name"
        type="button"
        class="onav-prof"
        :aria-label="t('OUTSIDER_NAV.PROFILE_MENU')"
        :aria-expanded="isOpen"
        data-outsider-nav-profile
        @click="toggle"
      >
        <span class="onav-av">
          <img
            v-if="currentUser?.avatar_url"
            :src="currentUser.avatar_url"
            :alt="name"
          />
          <span v-else>{{ initials }}</span>
          <span class="onav-status" :class="`is-${availability}`" />
        </span>
      </button>
    </template>

    <DropdownBody class="onav-prof-menu z-50">
      <li class="px-2 pt-1 min-w-0 list-none">
        <div class="font-medium truncate text-n-slate-12">{{ name }}</div>
        <div class="text-xs truncate text-n-slate-11">{{ accountName }}</div>
      </li>
      <DropdownSeparator />
      <SidebarProfileMenuStatus />
      <template v-if="canSwitch">
        <DropdownSeparator />
        <DropdownSection :title="t('SIDEBAR_ITEMS.SWITCH_ACCOUNT')">
          <DropdownItem
            v-for="account in accounts"
            :key="account.id"
            class="cursor-pointer"
            @click="changeAccount(account.id)"
          >
            <template #label>
              <span class="flex-1 min-w-0 truncate text-n-slate-12">
                {{ account.name }}
              </span>
              <Icon
                v-if="account.id === accountId"
                icon="i-lucide-check"
                class="text-n-teal-11 size-4 shrink-0"
              />
            </template>
          </DropdownItem>
        </DropdownSection>
      </template>
      <DropdownItem
        v-if="globalConfig.createNewAccountFromDashboard"
        :label="t('CREATE_ACCOUNT.NEW_ACCOUNT')"
        icon="i-lucide-plus"
        :click="() => emit('showCreateAccountModal')"
      />
      <DropdownSeparator />
      <DropdownItem
        :label="
          isDark ? t('OUTSIDER_NAV.THEME_LIGHT') : t('OUTSIDER_NAV.THEME_DARK')
        "
        :icon="isDark ? 'i-lucide-sun-medium' : 'i-lucide-moon'"
        :click="() => emit('toggleTheme')"
        data-outsider-nav-theme
      />
      <template v-for="item in menuItems" :key="item.label">
        <CustomBrandPolicyWrapper
          :show-on-custom-branded-instance="item.showOnCustomBrandedInstance"
        >
          <DropdownItem v-bind="item" />
        </CustomBrandPolicyWrapper>
      </template>
    </DropdownBody>
  </DropdownContainer>
</template>
