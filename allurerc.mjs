import { defineConfig } from "allure";

export default defineConfig({
  name: "Allure Test Report",
  plugins: {
    awesome: {
      options: {
        reportName: "Test Report",
        groupBy: ["testType", "parentSuite", "suite", "subSuite"],
        filter: (test) => {
          return !test.labels.some((label) => label.name === "hidden" && label.value === "true");
        }
      }
    }
  }
});
