// oxlint-disable import/no-anonymous-default-export
export default {
  name: "Allure Test Report",
  plugins: {
    awesome: {
      options: {
        reportName: "Test Report",
        groupBy: ["testType", "parentSuite", "suite", "subSuite"]
      }
    }
  }
};
