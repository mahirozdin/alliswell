<script setup>
import { computed } from 'vue';

import FilmSection from './components/FilmSection.vue';
import { playable } from './media.js';

import { usePlatform } from './composables/usePlatform.js';
import { primaryFor } from './platform.js';
import { BUILD_PROOF, proofParts } from './proof.js';
import { platforms } from '../site.js';

import AiSection from '../components/AiSection.vue';
import ApiSection from '../components/ApiSection.vue';
import ComparisonTable from '../components/ComparisonTable.vue';
import DownloadSection from '../components/DownloadSection.vue';
import FaqSection from '../components/FaqSection.vue';
import FeatureSection from '../components/FeatureSection.vue';
import HeroSection from '../components/HeroSection.vue';
import McpSection from '../components/McpSection.vue';
import MobileShowcase from '../components/MobileShowcase.vue';
import PillarGrid from '../components/PillarGrid.vue';
import RecurrenceProof from '../components/RecurrenceProof.vue';
import SelfHostSection from '../components/SelfHostSection.vue';
import SwitchSection from '../components/SwitchSection.vue';
import TheFooter from '../components/TheFooter.vue';
import TheHeader from '../components/TheHeader.vue';

const props = defineProps({
  content: { type: Object, required: true },
  glass: { type: Object, required: true },
  alternates: { type: Array, required: true },
});

const platform = usePlatform();
const primary = computed(() => primaryFor(props.content.hero.primary, platform.value));
const navCta = computed(() => ({ ...primary.value, marker: 'nav-primary' }));
const proofLine = computed(() => proofParts(props.content.proof, BUILD_PROOF, props.content.lang));
const featureList = computed(() =>
  props.glass.features.filter((feature) => feature.id !== 'recurrence'),
);

const hero = computed(() => ({
  ...props.glass.hero,
  title: props.content.hero.title,
  lede: props.content.hero.sentence,
  secondary: props.content.hero.secondary,
}));

const comparison = computed(() => {
  const { lead, labels, rows, ...table } = props.content.compare;
  return {
    ...table,
    ...props.glass.comparison,
    lede: lead,
    rows: rows.map(([feature, ...cells]) => [
      feature,
      ...cells.map((cell) => (cell === 'unknown' ? labels.unknown : cell)),
    ]),
    labels,
  };
});

const selfHost = computed(() => ({
  ...props.glass.selfHost,
  ...props.content.own,
  command: props.glass.selfHost.command,
  lede: props.content.own.lead,
}));
</script>

<template>
  <a class="skip" href="#features">{{ content.skip }}</a>
  <TheHeader
    :home="content.nav.home"
    :links="content.nav.links"
    :cta="navCta"
    :stars-label="content.nav.github.label"
    :alternates="alternates"
    :current="content.nav.home"
  />

  <main>
    <HeroSection
      :hero="hero"
      :platforms="platforms"
      :primary="primary"
      :proof="content.proof"
      :proof-line="proofLine"
      :github="content.nav.github"
    />
    <PillarGrid :items="glass.pillars" />

    <section id="features" class="aw-shell">
      <template v-for="(f, i) in featureList" :key="f.id">
        <FeatureSection :feature="f" :flip="i % 2 === 1" />
        <RecurrenceProof v-if="i === 1" :recurrence="glass.recurrence" />
      </template>
    </section>

    <MobileShowcase :mobile="glass.mobile" />
    <AiSection :ai="glass.ai" />
    <McpSection :mcp="glass.mcp" />
    <ApiSection :api="glass.api" />
    <SwitchSection :block="glass.switchFrom" />
    <ComparisonTable :table="comparison" />
    <SelfHostSection
      :block="selfHost"
      :terminal-title="selfHost.terminalTitle"
      :copy-label="selfHost.copyLabel"
      :copied-label="selfHost.copiedLabel"
    />
    <DownloadSection :download="glass.download" :self-host-link="selfHost.link" />
    <FilmSection v-if="playable(content.film.media)" :film="content.film" :lang="content.lang" />
    <FaqSection id="faq" :heading="content.faq.title" :items="content.faq.items" />
  </main>

  <TheFooter
    :home="content.nav.home"
    :columns="content.footer.columns"
    :blurb="glass.footer.blurb"
    :registered-as="content.footer.registeredAs"
    :notes="content.footer.notes"
    :privacy-label="glass.footer.privacyLabel"
    :support-label="glass.footer.supportLabel"
    :privacy-href="content.lang === 'tr' ? '/privacy/tr' : '/privacy'"
    :support-href="content.lang === 'tr' ? '/support/tr' : '/support'"
    :stars-word="glass.footer.starsWord"
    :forks-word="glass.footer.forksWord"
    :alternates="alternates"
    :current="content.nav.home"
  />
</template>
