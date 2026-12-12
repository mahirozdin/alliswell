<script setup>
import ScreenshotFrame from './ScreenshotFrame.vue';
import LatinWords from './LatinWords.vue';

/**
 * One feature: copy on one side, a screenshot on the other, alternating.
 * `flip` is passed by the parent rather than computed from an index here, so
 * the order can be rearranged without the zig-zag falling out of step.
 */
defineProps({
  feature: { type: Object, required: true },
  flip: { type: Boolean, default: false },
  /**
   * EE-164 — carry the page shell on the row itself. The homepage wraps its
   * whole feature run in one `.aw-shell`, so its rows must NOT add another
   * (the shell subtracts its own gutter, and a shell inside a shell is a row
   * 2.5rem narrower than its neighbours). The enterprise page renders rows
   * straight into <main>; without this the copy sat on the viewport's left
   * edge and the screenshot on its right — the "text glued to the left" bug.
   */
  shell: { type: Boolean, default: false },
});

/**
 * EE-143 — content.js stores a bare name (`web/home-light.jpg`) because this
 * component has always prefixed it. The enterprise page stores the whole path
 * instead, and it has to: ci.yml greps the BUILT bundle for `/shots/...`
 * literals, and a path assembled at runtime is a path that gate cannot see.
 * That hole is documented in the gate itself — it is why a second reader of
 * content.js exists at all. Accept both rather than migrate the old file.
 */
const shotPath = (s) => (s.startsWith('/') ? s : `/shots/${s}`);
</script>

<template>
  <article class="feature" :class="{ 'feature--flip': flip, 'aw-shell': shell }">
    <div class="feature__copy">
      <p class="aw-eyebrow"><LatinWords :text="feature.eyebrow" /></p>
      <h2>{{ feature.title }}</h2>
      <p class="aw-lede">{{ feature.body }}</p>
      <ul class="feature__points">
        <li v-for="point in feature.points" :key="point">
          <svg viewBox="0 0 20 20" width="18" height="18" aria-hidden="true">
            <circle cx="10" cy="10" r="9" fill="currentColor" opacity="0.14" />
            <path
              d="M6 10.2 8.7 13 14 7.4"
              fill="none"
              stroke="currentColor"
              stroke-width="2"
              stroke-linecap="round"
              stroke-linejoin="round"
            />
          </svg>
          <span>{{ point }}</span>
        </li>
      </ul>
    </div>

    <!-- `frameWidth` (optional, a CSS length) caps a tall capture so it shows at
         about its real scale instead of filling the column — the enterprise
         page's identity screen beside the smaller sales crops. -->
    <!-- `shotDark` was declared in content.js from the start and never read, so
         the site showed the light Home capture on a dark page. It is wired now,
         and the widget block relies on it. -->
    <ScreenshotFrame
      class="feature__shot"
      :src="shotPath(feature.shot)"
      :src-dark="feature.shotDark ? shotPath(feature.shotDark) : ''"
      :alt="feature.alt"
      :variant="feature.frame || 'browser'"
      :ratio="feature.ratio || ''"
      :dimensions="feature.frame === 'phone' ? [1320, 2868] : [2880, 1800]"
      :label="feature.frameLabel || `alliswell.space/app — ${feature.eyebrow}`"
      :style="
        feature.frameWidth
          ? {
              width: '100%',
              maxWidth: feature.frameWidth,
              justifySelf: 'center',
            }
          : null
      "
    />
  </article>
</template>

<style scoped>
.feature {
  display: grid;
  grid-template-columns: minmax(0, 5fr) minmax(0, 7fr);
  gap: clamp(2rem, 5vw, 4rem);
  align-items: center;
  padding-block: clamp(3rem, 6vw, 5rem);
}

.feature--flip .feature__copy {
  order: 2;
}

.feature h2 {
  margin-bottom: 0.6rem;
}

.feature__points {
  list-style: none;
  margin: 1.5rem 0 0;
  padding: 0;
  display: grid;
  gap: 0.7rem;
}

.feature__points li {
  display: grid;
  grid-template-columns: auto 1fr;
  gap: 0.7rem;
  align-items: start;
  font-size: 0.97rem;
  color: var(--aw-text-dim);
}

.feature__points svg {
  color: var(--aw-success);
  margin-top: 2px;
  flex-shrink: 0;
}

@media (max-width: 900px) {
  .feature {
    grid-template-columns: 1fr;
  }
  .feature--flip .feature__copy {
    order: 0;
  }
}
</style>
