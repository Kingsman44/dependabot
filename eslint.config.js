import shopifyEslintPlugin from "@shopify/eslint-plugin";
import globals from "globals";
import { defineConfig, globalIgnores } from "eslint/config";
import vuePlugin from "eslint-plugin-vue";
import vueParser from "vue-eslint-parser";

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
      "@shopify/strict-component-boundaries": "off",
      "no-console": ["error", { allow: ["warn", "error"] }],
      "import-x/extensions": ["error", "never", { vue: "always" }],
      ...commonRules
    }
  },
  {
    plugins: { vue: vuePlugin },
    files: ["app/frontend/**/*.vue"],
    languageOptions: {
      parser: vueParser,
      globals: {
        ...globals.es2021,
        ...globals.browser
      }
    },
    rules: {
      ...vuePlugin.configs["flat/recommended"].rules,
      "vue/multi-word-component-names": "off",
      "no-console": ["error", { allow: ["warn", "error"] }],
      "import-x/no-unresolved": "off",
      "import-x/no-extraneous-dependencies": "off",
      "no-warning-comments": "off"
    }
  },
  {
    extends: [shopifyEslintPlugin.configs.node, shopifyEslintPlugin.configs.typescript],
    files: ["**/*.ts", "**/*.tsx"],
    rules: {
      "@shopify/strict-component-boundaries": "off",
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
