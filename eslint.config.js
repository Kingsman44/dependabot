import shopifyEslintPlugin from "@shopify/eslint-plugin";
import globals from "globals";
import { defineConfig, globalIgnores } from "eslint/config";

const commonRules = {
  "no-warning-comments": "off",
  "import-x/no-unresolved": "off",
  "import-x/no-extraneous-dependencies": "off",
  "import-x/no-anonymous-default-export": [
    "error",
    {
      allowAnonymousClass: true,
      allowAnonymousFunction: true,
      allowNew: true,
      allowLiteral: true
    }
  ]
};

export default defineConfig([
  globalIgnores([
    "public/**",
    "vitepress/**",
    "docs/.vitepress/cache/**",
    "reports/**",
    // ignore generated files
    "app/frontend/api/**"
  ]),
  {
    extends: [shopifyEslintPlugin.configs.esnext],
    files: ["app/frontend/**/*.js", "eslint.config.js", "allure.mjs"],
    languageOptions: {
      globals: {
        ...globals.es2021,
        ...globals.browser
      }
    },
    rules: {
      "no-console": ["error", { allow: ["warn", "error"] }],
      ...commonRules
    }
  },
  {
    extends: [shopifyEslintPlugin.configs.node, shopifyEslintPlugin.configs.typescript],
    files: ["**/*.ts", "**/*.tsx"],
    rules: {
      "no-console": "off",
      "no-process-env": "off",
      "no-return-await": "off",
      ...commonRules
    }
  },
  {
    extends: [shopifyEslintPlugin.configs.prettier],
    rules: {
      "prettier/prettier": [
        "error",
        {
          semi: true,
          trailingComma: "none",
          printWidth: 120
        }
      ]
    }
  }
]);
