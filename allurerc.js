export default {
  name: "Allure Test Report",
  plugins: {
    awesome: {
      options: {
        reportName: "Test Report",
        groupBy: ["testType", "parentSuite", "suite", "subSuite"],
        filter: (test) => !test.labels.some((label) => label.name === "hidden" && label.value === "true")
      }
    }
  }
};
