<script setup>
import ScreenshotFrame from './ScreenshotFrame.vue';

defineProps({
  mobile: { type: Object, required: true },
});
</script>

<template>
  <section class="aw-section mob">
    <div class="aw-shell">
      <header class="mob__head">
        <p class="aw-eyebrow">{{ mobile.eyebrow }}</p>
        <h2>{{ mobile.title }}</h2>
        <p class="aw-lede">{{ mobile.lede }}</p>
      </header>

      <div class="mob__rail">
        <figure v-for="s in mobile.shots" :key="s.src" class="mob__item">
          <ScreenshotFrame
            variant="phone"
            :src="s.src"
            :alt="s.alt"
            :dimensions="s.src.startsWith('/shots/ios/') ? [1320, 2868] : [1344, 2992]"
          />
          <figcaption>{{ s.caption }}</figcaption>
        </figure>
      </div>
    </div>
  </section>
</template>

<style scoped>
.mob__head {
  max-width: 46rem;
  margin-bottom: 2.5rem;
}

.mob__rail {
  display: flex;
  gap: 1.5rem;
  overflow-x: auto;
  padding-bottom: 1rem;
  scroll-snap-type: x mandatory;
  -webkit-overflow-scrolling: touch;
}

.mob__item {
  margin: 0;
  flex: 0 0 auto;
  width: min(240px, 62vw);
  scroll-snap-align: center;
}

.mob__item figcaption {
  margin-top: 0.85rem;
  text-align: center;
  font-size: 0.86rem;
  color: var(--aw-text-dim);
}
</style>
