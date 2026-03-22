import path from "path";
import { defineConfig } from "vite";
import RubyPlugin from "vite-plugin-ruby";
import FullReload from "vite-plugin-full-reload";
import Vue from "@vitejs/plugin-vue";
import tailwindcss from "@tailwindcss/vite";
import svgLoader from "vite-svg-loader";

export default defineConfig({
  plugins: [
    tailwindcss(),
    Vue(),
    svgLoader(),
    RubyPlugin(),
    FullReload(["app/views/**/*", "config/routes.rb", "app/controllers/**/*"]),
  ],
});
