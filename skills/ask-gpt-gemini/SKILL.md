---
name: ask-gpt-gemini
description: Ask ChatGPT (via the OpenAI Codex CLI, `codex`) or Google Gemini (via the Gemini CLI, `gemini`) from inside Claude Code — for a second opinion, a cross-check, a different writing style, or to compare three models' answers. Use when the user says "GPT한테 물어봐", "제미나이한테 물어봐", "챗GPT 의견도 받아줘", "세 AI 비교해줘", "교차검증", "second opinion", or names ChatGPT/GPT/Codex/Gemini as the one to ask.
license: MIT
---

# Ask GPT / Gemini

Both run as local CLIs signed in with the user's own accounts (ChatGPT account for `codex`, Google account for `gemini`). No API keys are involved, and none should ever be requested, typed, or printed.

## Before the first call
- Check they exist: `command -v codex` and `command -v gemini`.
- If one is missing or not signed in, stop and tell the user the one-line fix (install: `npm install -g @openai/codex` / `npm install -g @google/gemini-cli`; sign in: run `codex` or `gemini` once in a terminal and finish the browser login). Never try to sign in on their behalf.
- If Gemini says it needs `GEMINI_API_KEY`, its auth method is set to API key. Do not ask for a key: tell the user to run `gemini`, type `/auth`, choose "Login with Google", and finish the browser login.
- macOS has no `timeout` by default; if `command -v timeout` fails, run without it.

## How to call (non-interactive, read-only)
ChatGPT (Codex):
```bash
codex exec --skip-git-repo-check --sandbox read-only "<question>"
```
(`--skip-git-repo-check` is required when the current folder is not a Git repo Codex trusts; without it Codex refuses with "Not inside a trusted directory".)
Gemini:
```bash
gemini -p "<question>"
```

Rules:
- Ask for text answers only. Keep `codex` in `--sandbox read-only` and never pass `--yolo` (or any auto-approve flag) to `gemini`: these tools must not edit files or run commands on the user's machine through this skill.
- Put the full context the other model needs into the prompt itself (it does not see this conversation). For a file, paste the relevant excerpt rather than asking it to open the file.
- Do not send secrets, passwords, tokens, or other people's personal data to either service.
- Use a timeout (`timeout 180 ...`) so a stuck call does not hang the session.

## Reporting back
- Quote each model's answer briefly, labelled "ChatGPT:" / "Gemini:".
- When comparing, add Claude's own view and say where the three agree and disagree, and which answer you'd act on and why.
- If a call fails (not signed in, quota exceeded, network), say which one failed and the error in one line; carry on with whatever did answer.
