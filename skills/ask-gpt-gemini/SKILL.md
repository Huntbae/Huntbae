---
name: ask-gpt-gemini
description: Ask ChatGPT (via the OpenAI Codex CLI, `codex`) or Google Gemini (via Google's Antigravity CLI, `agy`, which replaced Gemini CLI for personal accounts) from inside Claude Code — for a second opinion, a cross-check, a different writing style, or to compare three models' answers. Use when the user says "GPT한테 물어봐", "제미나이한테 물어봐", "챗GPT 의견도 받아줘", "세 AI 비교해줘", "교차검증", "second opinion", or names ChatGPT/GPT/Codex/Gemini/Antigravity as the one to ask.
license: MIT
---

# Ask GPT / Gemini

Both run as local CLIs signed in with the user's own accounts (ChatGPT account for `codex`, Google account for `agy`). No API keys are involved, and none should ever be requested, typed, or printed.

Gemini CLI (`gemini`) no longer accepts personal Google logins (Google ended it for individual, AI Pro and AI Ultra accounts on 2026-06-18, error: "This client is no longer supported for Gemini Code Assist for individuals"). Use `agy` for Gemini. Only use `gemini` if the user has set it up with their own Gemini API key themselves.

## Before the first call
- Check they exist: `command -v codex` and `command -v agy` (agy installs to `~/.local/bin`; if missing from PATH, try `~/.local/bin/agy`).
- If one is missing or not signed in, stop and tell the user the fix (Codex: `npm install -g @openai/codex`, then run `codex` once and choose "Sign in with ChatGPT". Antigravity: install from antigravity.google, then run `agy` once and choose Google sign-in). Never try to sign in on their behalf.
- `agy --mode` accepts only `accept-edits`, `auto`, `plan` (checked on agy 1.5.20). An unknown value is ignored with a warning and the run falls back to auto, so if `agy --help` lists different values in a newer version, re-check before calling.

## How to call (non-interactive, answer-only)
Always run from a fresh empty temp folder, so even if a tool writes a file it touches nothing of the user's:

ChatGPT (Codex):
```bash
cd "$(mktemp -d)" && codex exec --skip-git-repo-check --sandbox read-only "<question>"
```

Gemini (Antigravity):
```bash
cd "$(mktemp -d)" && agy --mode plan --sandbox -p "<question>"
```

Rules:
- `agy -p` defaults to auto mode, which runs commands without asking (seen on the Mac: a plain question made it run `agy --help` by itself). Always pass `--mode plan` (plans and answers, executes nothing) plus `--sandbox` (terminal restrictions) and run from an empty temp folder. Never pass `--dangerously-skip-permissions`, `--mode auto`, or `--mode accept-edits`. `--sandbox` alone is not enough: it limits shell tools, not file writes.
- Do not add `--disable-slash-commands`: on agy 1.5.20 it silently cancels plan mode ("--mode plan has no effect while slash command expansion is disabled").
- If any `warning:` line mentions `--mode` (unrecognized value, or "has no effect"), the run was not in plan mode. Treat that answer as unsafe-mode output, stop, and fix the flags before asking again.
- Keep Codex in `--sandbox read-only`. `--skip-git-repo-check` is needed outside a Git repo Codex trusts ("Not inside a trusted directory").
- Put the full context the other model needs into the prompt itself (it does not see this conversation). For a file, paste the relevant excerpt rather than asking it to open the file.
- Do not send secrets, passwords, tokens, or other people's personal data to either service.
- macOS has no `timeout` by default; use it only if `command -v timeout` succeeds.

## Reporting back
- Quote each model's answer briefly, labelled "ChatGPT:" / "Gemini:".
- When comparing, add Claude's own view and say where the three agree and disagree, and which answer you'd act on and why.
- If a call fails (not signed in, quota exceeded, network), say which one failed and the error in one line; carry on with whatever did answer.
