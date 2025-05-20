import { defineConfig } from "allure";

export default defineConfig({
  name: "E2E test report",
  output: "./tmp/allure-report",
  plugins: {
    awesome: {
      options: {
        singleFile: true,
        reportLanguage: "en",
      },
    },
  },
});
