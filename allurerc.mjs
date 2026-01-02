import { defineConfig } from "allure";

export default defineConfig({
  name: "E2E test report",
  output: "./tmp/allure-report",
  historyPath: "./tmp/history.jsonl",
  plugins: {
    awesome: {
      options: {
        singleFile: true,
        reportLanguage: "en"
      }
    }
  }
});
