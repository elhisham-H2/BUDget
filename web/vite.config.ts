import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';
import { VitePWA } from 'vite-plugin-pwa';

export default defineConfig({
  plugins: [
    react(),
    VitePWA({
      // The picked logo is saved for offline use when it's first shown.
      workbox: { runtimeCaching: [{ urlPattern: /\/(icons|buddies)\/.*\.webp$/, handler: 'CacheFirst', options: { cacheName: 'logos' } }], globIgnores: ['icons/*', 'buddies/*'] },
      registerType: 'autoUpdate',
      includeAssets: ['apple-touch-icon.png', 'fonts/*.woff2'],
      manifest: {
        name: 'BUDget', short_name: 'BUDget', description: 'A private budget that works offline.',
        theme_color: '#070309', background_color: '#070309', display: 'standalone', start_url: '/',
        icons: [
          { src: 'icon-192.png', sizes: '192x192', type: 'image/png' },
          { src: 'icon-512.png', sizes: '512x512', type: 'image/png' },
          { src: 'icon-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
        ],
      },
    }),
  ],
  // The calculations live outside this folder, in ../shared.
  server: { fs: { allow: ['..'] } },
});
