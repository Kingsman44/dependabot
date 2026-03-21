import { defineConfig } from "vite";
import RubyPlugin from "vite-plugin-ruby";
import FullReload from "vite-plugin-full-reload";
import Vue from "@vitejs/plugin-vue";
import tailwindcss from "@tailwindcss/vite";

export default defineConfig({
  plugins: [
    tailwindcss(),
    Vue(),
    RubyPlugin(),
    FullReload(["app/views/**/*", "config/routes.rb", "app/controllers/**/*"])
  ]
});
