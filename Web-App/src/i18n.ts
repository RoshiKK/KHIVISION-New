import i18n from "i18next";
import { initReactI18next } from "react-i18next";
import urTranslations from "./locales/ur.json";

const resources = {
  en: {
    translation: {}, // English is fallback; keys are treated as English literals
  },
  ur: {
    translation: urTranslations,
  },
};

const savedLanguage = localStorage.getItem("i18nextLng") || "en";

i18n
  .use(initReactI18next)
  .init({
    resources,
    lng: savedLanguage,
    fallbackLng: "en",
    interpolation: {
      escapeValue: false, // React already safeguards against XSS
    },
  });

export default i18n;
