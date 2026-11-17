# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Stack

The app is native macOS (Swift and SwiftUI, Apple Silicon, macOS 14.4 or later). Mockups are static HTML and CSS in `mockups/`, approved before any screen is built in SwiftUI. The `web` platform value above describes the mockup files only.

## Users

Anyone who wants private transcripts and voice typing on a Mac, with no special job assumed. They are in a call, or between calls, and their attention is on the conversation, not on this app. Confirmed secondary audiences: people in support and remote teams who answer many chats, and people who already use AI agents such as Claude Code or Codex.

## Product Purpose

dotHear turns speech into text on the Mac, fully on the device. It does three jobs: live meeting transcripts, dictation into any app, and notes an AI agent can read. It exists so one free, open source app can replace separate cloud notetakers and dictation tools. Success is that someone installs it, grants two permissions, and has a working transcript within minutes.

## Positioning

Nothing leaves the Mac unless the person turns that on themselves. The app has no account and no cloud service of its own. Every outside connection is opt in, named, and off by default.

## Operating Context

- Meetings run in Zoom, Google Meet, Slack or any other app. dotHear records the microphone as "Me" and the Mac's sound output as "Them", so it does not depend on the meeting app.
- It lives in the menu bar. Meetings are the lead job in the menu bar panel; dictation runs from a global shortcut.
- Dictation has two modes: Plain (exact words, pasted at once) and Polished (rewritten to follow a skill, then pasted).
- Skills are Markdown instruction files in a folder the person owns. A skill can be tied to an app.
- Summaries have three engines, chosen by the person: a local model (optional download), their own Claude or Codex command line tool, or an MCP server that lets any agent read notes on request.
- Meetings are saved as plain Markdown files on disk.

## Capabilities and Constraints

- A recording indicator is visible the whole time audio is captured.
- Permissions needed: Microphone, System Audio Recording, and Accessibility for dictation paste.
- The speech model is downloaded on first launch, about 460 MB (needs verifying). The app states the size and asks first.
- The speech model covers English and 24 other European languages.
- Speakers are labeled "Me" and "Them" only. Naming individual speakers is not in the first release.
- Distribution is a notarized direct download first. A Mac App Store edition may follow.
- Using a Claude or Codex engine sends the transcript to that provider. The app says so at the point of choice.
- Optional, off by default: remove personal data (names, emails, phone numbers, card numbers) from text before it goes to a Claude or Codex engine. Presidio is the candidate library; how to run it inside a light Swift app needs verifying.
- A person can mark a moment during a meeting with a shortcut, so the summary knows what mattered.
- Undecided: which local summary model to bundle, pending a speed and quality test.
- Terms: Meeting, Transcript, Summary, Dictation, Skill, Engine, Me, Them.

## Brand Commitments

- Name: dotHear, written with a lowercase d and capital H.
- Domain: dothear.com (registered 2026-11-17).
- Its own identity. It does not reuse dotPen's look; only the dot-name pattern links the two.
- It is not a visual copy of Granola or any other notetaker.
- No hover zoom, no card lift, no fade or slide-in reveals, no looping decorative motion.
- Sentence case for interface text.
- Published as a Dotbrain product.

## Evidence on Hand

- The logo, app icon and menu bar images are settled and live in `brand/` (sheet: `brand/index.html`). Use those files; do not redraw them.
- No screenshots, users or testimonials exist yet. Future work must not invent them.
- Transcript and meeting content in mockups is synthetic and must stay clearly fictional.
- No performance numbers have been measured yet.

## Product Principles

1. Private by default, and the person decides every exception.
2. Light: few screens, few settings, ready after install.
3. The transcript is the product. It must be easy to read, search and copy.
4. Say plainly where data goes, at the moment it matters.
5. Plain files the person owns, never a locked library.

## Accessibility & Inclusion

Works in light and dark appearance. Text contrast meets WCAG AA. Every control is reachable by keyboard. Recording state is never shown by color alone.
