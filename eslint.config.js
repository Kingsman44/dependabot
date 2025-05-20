import shopifyEslintPlugin from "@shopify/eslint-plugin";
// eslint-disable-next-line import/no-unresolved
import { defineConfig, globalIgnores } from "eslint/config";

export default defineConfig([
  globalIgnores([
    "public/**",
    "vitepress/**",
    "docs/.vitepress/cache/**",
    "reports/**",
  ]),
  {
    extends: [shopifyEslintPlugin.configs.typescript],
    rules: {
      "no-warning-comments": "off",
    },
  },
  ...shopifyEslintPlugin.configs.prettier,
]);
