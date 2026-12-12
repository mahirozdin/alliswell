import { fallback, media } from './media.js';

/** Describe the localized product film using its promoted media. */
export function headFor(content) {
  let film;
  try {
    film = media(content.film.media);
  } catch {
    film = null;
  }
  if (film?.mp4) {
    const seconds = Math.round(film.duration);
    const ld = {
      '@context': 'https://schema.org',
      '@type': 'VideoObject',
      name: content.film.title,
      description: content.film.alt,
      inLanguage: content.lang,
      thumbnailUrl: `https://alliswell.space${fallback(film.poster.jpg)}`,
      contentUrl: `https://alliswell.space${film.mp4}`,
      uploadDate: '2026-10-30',
      duration: `PT${seconds}S`,
    };
    return `<script type="application/ld+json">${JSON.stringify(ld).replace(/</g, '\\u003c')}</script>`;
  }
  return '';
}
