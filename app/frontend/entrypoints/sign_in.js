import { createApp } from "vue";

import SignInForm from "~/components/SignInForm.vue";

const el = document.getElementById("sign-in-form");
if (el) {
  createApp(SignInForm, {
    formAction: el.dataset.formAction,
    csrfToken: el.dataset.csrfToken,
    csrfParam: el.dataset.csrfParam
  }).mount(el);
}
