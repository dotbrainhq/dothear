# dotHear build plan

Written 2026-11-17, after the audio proof of concept. Everything in this plan ships together as version 1, in one launch. The phases exist only to track the work and to test each part as it is built. Each phase ends in something that runs and can be checked. A detailed task plan gets written per phase, right before that phase starts.

## What the proof of concept settled

- Mic as "Me" and a Core Audio process tap as "Them" both work, with no audio driver in the path.
- Parakeet TDT v3 through FluidAudio 0.18.3: 493 MB on disk, 25 European languages, about 0.08 s of model time per line.
- Final text lands about 0.6 s after someone stops talking. Partial text can refresh every 1.5 s.
- Still open: the real Zoom or Meet call, and echo when the call plays on speakers.

## Project shape

Same shape as Diskling, so nothing new to learn:

- `project.yml` (XcodeGen), app target `dotHear`, bundle identifier `com.dothear.app`, macOS 14.4+.
- `App/`: SwiftUI menu bar app, one folder per screen (Onboarding, Panel, Live, Meeting, Dictation, Skills, Settings).
- `Packages/DotHearCore/`: everything with no interface. Audio capture, speech, meeting files, skills, engines. This is where the tests live.
- `CLI/`: the `dothear` command and its MCP server, added in phase 8.
- `poc/` stays as it is until phase 2 has replaced it, then moves to `_trash`.

## Phases

### 1. Shell

The repo, the Xcode project, and an empty menu bar app.

- `git init`, remote `git@github-dotbrain:dotbrainhq/dothear.git`, first commit with mockups, product record and this plan.
- XcodeGen project, `DotHearCore` package with one passing test, menu bar item that opens an empty panel.
- Design tokens from `mockups/dothear.css` as Swift constants (colors, spacing, type sizes), light and dark.

Check: `xcodebuild test` passes, and the built app shows a menu bar icon with an empty panel.

### 2. Listening core

The proof of concept, rebuilt properly inside `DotHearCore`.

- `MicCapture`, `SystemTap`, `Resampler` moved over, with stop, restart and output device changes handled.
- A real voice detector (FluidAudio ships one) in place of the loudness gate.
- `ModelStore`: says the size, downloads with progress, can resume, can delete.
- `Listener`: one stream of lines, each with speaker (Me or Them), text, start time, and a partial or final flag.
- Echo: decide between Apple voice processing and dropping Me lines that match a Them line. Needs the `--vp` test from the proof of concept first.

Check: tests feed recorded audio files in and compare the lines that come out. A hidden debug window shows live Me and Them lines on a real call.

### 3. First run

The four onboarding screens from `mockups/onboarding.html`.

- Welcome, microphone permission, system audio permission, model download, then "Say something".
- Each permission screen handles allowed, refused and "ask later".

Check: on a clean user account, install to first transcribed sentence without opening System Settings by hand.

### 4. Meetings

The lead job.

- Menu bar panel: start, stop, timer, recent meetings (`panel.html`).
- Live transcript window (`live.html`), with the recording indicator visible the whole time.
- Offer to start when a call app takes the microphone.
- Mark moment shortcut.
- Meetings saved as plain Markdown files in a folder the person picks.
- Meeting page: read, search, copy, export (`meeting.html`).

Check: a real 20 minute call ends as a Markdown file with both speakers, the marked moments, and correct times.

### 5. Dictation, plain

- Global shortcut, hold or toggle.
- Small overlay while listening (`dictation.html`).
- Paste into the app in front. Accessibility permission asked here, on first use.

Check: dictate one sentence into Notes, Slack and a browser text field.

### 6. Skills and polished dictation

- Skills folder of Markdown files, skill editor (`skills.html`), a skill can belong to an app.
- Engines: the person's own agent command line tool first (Claude Code, Codex and the rest), using Diskling's `AgentsSettings.swift` as the model.
- Polished mode: words go through the skill and the chosen engine, then paste.

Check: the same spoken sentence pasted in Slack and in Mail follows two different skills.

### 7. Summaries and privacy

- Summary and action items for a meeting, from the chosen engine.
- Local model as an engine. Needs the speed and quality test first; model not chosen.
- Settings: Summaries and Privacy panes (`settings.html`), including the "Keep everything on this Mac" lock if you confirm it.
- Optional personal data removal before text leaves the Mac. Presidio needs a small trial before it gets a place here.

Check: with the lock on, a network monitor shows zero outside connections during a meeting and its summary.

### 8. Agent access

- `dothear` command: list meetings, print a transcript, search.
- `dothear mcp`: the same three as MCP tools, modeled on Diskling's `CLI/MCPTools.swift`.

Check: Claude Code, with the MCP server added, answers "what did we decide in yesterday's call" from the files.

### 9. Ship

- Logo and app icon (settled in their own session, dropped in here), problem states (`states.html`), keyboard and contrast pass, dark mode recheck.
- Sparkle updates, notarized download, dothear.com, README.

Check: download on a second Mac, install, and reach a transcript in under five minutes.

## Order and what can move

- The website (`~/DotbrainLLC/dothear-site/`) and the logo are built in their own sessions alongside the app.

- Phases 1 to 4 are a straight line. Each one needs the one before.
- Phase 5 needs only phase 2, so dictation can come before meetings if you want voice typing first.
- Phases 6, 7 and 8 need phase 4 or 5 but not each other.
- The parked call test blocks nothing in phase 1. It must pass before phase 2 is called done.

## Decisions waiting on you

1. Speech model default: `v3` as decided, or try `ultra` (more accurate, about 150 MB larger) once in phase 2 before settling.
2. The two proposals from the mockups: the "Keep everything on this Mac" lock, and deleting audio after the transcript by default.
