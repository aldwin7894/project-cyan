import { defineConfig } from "vite";
import RubyPlugin from "vite-plugin-ruby";
import FullReload from "vite-plugin-full-reload";
import { brotliCompressSync } from "node:zlib";
import gzipPlugin from "rollup-plugin-gzip";
import { visualizer } from "rollup-plugin-visualizer";

export default defineConfig({
  plugins: [
    RubyPlugin(),
    ...(process.env.NODE_ENV === "production"
      ? []
      : [
          FullReload(["config/routes.rb", "app/views/**/*"], { delay: 200 }),
          visualizer({
            brotliSize: true,
            gzipSize: true,
            template: "treemap",
          }),
        ]),
    gzipPlugin(),
    gzipPlugin({
      customCompression: content => brotliCompressSync(Buffer.from(content)),
      fileName: ".br",
    }),
  ],
  build: {
    emptyOutDir: true,
    assetsInlineLimit: 24000,
    cssCodeSplit: true,
    minify: "terser",
    sourcemap: false,
    rolldownOptions: {
      output: {
        minify: true,
        generatedCode: {
          preset: "es2015",
        },
      },
    },
    terserOptions: {
      compress: {
        defaults: true,
        drop_console: process.env.NODE_ENV === "production",
        drop_debugger: process.env.NODE_ENV === "production",
        ecma: 2021,
        unsafe: true,
      },
      format: {
        comments: false,
      },
    },
  },
  server: {
    watch: {
      ignored: ["**/tmp/**", "**/log/**"],
    },
  },
  html: {
    cspNonce: "VITE_NONCE",
  },
});
