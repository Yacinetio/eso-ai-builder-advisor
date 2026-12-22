# Changelog

## Unreleased

### Added
- Collector: poisons, armor weights, mythic flag, mundus and food, quickslot consumable, companion, client language, subclass lines.
- Localization scaffolding (`lang/*.lua`) with a prompt language instruction; gamepad-mode fallback message.
- LibAddonMenu settings panel (window, launcher, default goal, AI model, font size, high contrast); `/aiba settings`.
- Companion help card and Retry button.
- Local pre-checks (`companion/src/checks.ts`) whose findings go into the prompt.
- Token and cost display in the advice footer.
- Native Anthropic and Gemini providers, an Ollama preset, per-provider default models.
- "Why?" and "Alternative?" follow-up questions on every suggestion.
- `aiba watch` serves all ESO servers; `aiba update-addon`; per-character build history with `aiba history`; `aiba export` writes an analysis as Markdown.
- A model override set in the addon (`settings.model`).
- **Compare** tab (`/aiba compare`): stats before / now / estimated after with the difference, and every suggestion as current → recommended. The AI returns optional `statChanges`; the companion validates them and adds the real "before" values from the export.
- Compare tab: "changed since the analysis" list (live build vs the exported one) and "detected in game" marks on suggestions.

## 0.1.0

- First MVP: wizard, build export, companion, OpenRouter sign-in, AI advice window.
