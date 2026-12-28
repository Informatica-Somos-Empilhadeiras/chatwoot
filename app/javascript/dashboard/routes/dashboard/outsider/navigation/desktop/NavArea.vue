<script setup>
// OUTSIDER: uma área no trilho de ícones (Conversas, CRM, ERP...). O clique abre a área; o nome aparece ao passar o
// mouse. Com o painel recolhido, passar o mouse (ou o foco do teclado) abre um quadro ao lado com as opções.
import { computed, ref } from 'vue';
import Icon from 'next/icon/Icon.vue';
import NavFlyout from './NavFlyout.vue';
import NavPanel from './NavPanel.vue';
import { closeFlyout } from './navState';
import { useFlyout } from './useFlyout';
import { shortCount } from './navCounts';

const props = defineProps({
  area: { type: Object, required: true },
  label: { type: String, required: true },
  // a tela atual é desta área
  active: { type: Boolean, default: false },
  // o painel está mostrando esta área
  shown: { type: Boolean, default: false },
  // painel recolhido: as opções abrem no quadro ao lado
  collapsed: { type: Boolean, default: false },
  activeItem: { type: Object, default: null },
  count: { type: Number, default: 0 },
  countOf: { type: Function, required: true },
  manageChannelsTo: { type: Object, default: null },
});

const emit = defineEmits(['open']);

// os módulos da área: o passo a passo das Novidades acha por aqui a área de um módulo (novidades/anchors.js)
const moduleNames = computed(() =>
  props.area.modules.map(module => module.name).join(' ')
);

const trigger = ref(null);
const { isOpen, show, hide, style } = useFlyout(
  computed(() => props.area.key),
  trigger
);
const hasFlyout = computed(() => props.collapsed && !props.area.single);
const onEnter = () => hasFlyout.value && show();
const onLeave = () => hasFlyout.value && hide();
// o clique com o mouse também dá o foco: só o foco do teclado abre o quadro
const onFocus = event => event.target.matches(':focus-visible') && onEnter();

const onClick = () => {
  if (props.area.single) closeFlyout();
  emit('open');
};
</script>

<template>
  <li
    class="onav-li"
    :data-nav-area="area.key"
    :data-nav-section="area.key"
    :data-nav-module="area.main?.name"
    :data-nav-modules="moduleNames"
  >
    <button
      ref="trigger"
      v-tooltip.right="hasFlyout ? null : label"
      type="button"
      class="onav-ri"
      :class="{ on: active, 'is-hover': isOpen || (shown && !active) }"
      :aria-label="label"
      :aria-current="active ? 'true' : undefined"
      :aria-expanded="hasFlyout ? isOpen : undefined"
      @mouseenter="onEnter"
      @mouseleave="onLeave"
      @focus="onFocus"
      @blur="onLeave"
      @click="onClick"
    >
      <span class="onav-ico"><Icon v-if="area.icon" :icon="area.icon" /></span>
      <span v-if="count" class="onav-corner">{{ shortCount(count) }}</span>
    </button>

    <NavFlyout
      v-if="hasFlyout && isOpen"
      :name="area.key"
      :title="label"
      :fly-style="style"
    >
      <NavPanel
        :area="area"
        :active-item="activeItem"
        :count-of="countOf"
        :manage-channels-to="manageChannelsTo"
        @navigate="closeFlyout()"
      />
    </NavFlyout>
  </li>
</template>
