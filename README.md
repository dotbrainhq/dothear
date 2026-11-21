![dotHear, a free and open-source Mac app for private meeting transcription and dictation](.github/assets/dothear-banner.png)

# dotHear

Your meetings, written down on your Mac. Free, open-source meeting transcription and dictation that keeps your voice to yourself.

What gets said in a meeting was meant for the people in it. dotHear treats it that way. It writes a live transcript while you talk, types what you say into any app, and saves each meeting as a plain Markdown file your AI agent can read. The speech model runs on your Mac, so the recording never goes up to a server. There's no account to sign in to, and no bot shows up in the call as an extra guest.

[Download dotHear](https://dothear.com) for Apple Silicon Macs on macOS 14.4 or later.

## Privacy you can check

- **Your audio stays put:** speech becomes text on the Mac, with a model that lives on your disk. dotHear has no server to send it to.
- **Nobody to sign up with:** there's no account, so dotHear doesn't know who you are.
- **No bot in the call:** it listens to your microphone and to the sound your Mac plays. Nothing joins the meeting.
- **You can see when it's listening:** the Listening sign stays visible the whole time audio is captured.
- **Nothing goes out until you say so:** every outside connection is off by default. If you pick an agent tool to write your summaries, the transcript goes to that tool's provider, and dotHear names it before you choose.
- **One switch keeps it all on the Mac:** "Keep everything on this Mac" stops every agent tool, the MCP server and update checks. Settings lists each connection dotHear has made.
- **Your files, in your folder:** meetings are plain Markdown on your disk. Move them, back them up, or delete them and they're gone.
- **Open source:** you don't have to take this page's word for any of it. The code that handles your audio is in this repo.

## What dotHear does

### Meeting transcripts

It listens to two things. Your microphone is labeled Me, and the sound your Mac plays is labeled Them. Since it works from the Mac's own sound, it doesn't care which meeting app you use: Zoom, Google Meet, a Slack huddle or anything else that plays through your Mac looks the same to it. You don't install an audio driver either.

- **Live transcript:** the words show up under Me and Them while people are still talking.
- **Menu bar panel:** start and stop a meeting, watch the timer, and open recent meetings.
- **Offer to start:** when a call app takes the microphone, dotHear asks if you'd like a transcript.
- **Mark a moment:** press a shortcut when something matters, so the summary knows.
- **Meeting page:** read, search, copy and export a finished meeting.
- **Plain Markdown files:** each meeting is saved to a folder you pick.
- **Speaker names (beta):** your microphone is Me and everyone else is Them. Turn on speaker names and dotHear reads who's talking from Zoom or from Google Meet in Chrome, then puts the name on the line. A line it isn't sure about stays as Them, and you can name a speaker yourself from the transcript.
- **Word list:** up to 200 names and product words dotHear should spell your way. It needs one more download of about 114 MB.
- **Calendar, if you want it:** see today's events on Home, start a meeting from an event, and keep the invited names with the meeting. dotHear reads the Calendar app on your Mac and connects to nothing.
- **Shortcuts:** Control Option M starts a meeting and Control Option K marks a moment.

### Dictation and voice typing

- **Global shortcut:** hold Control Option Space and speak, or tap it to keep listening. It works from any app, and you can change the keys in Settings.
- **Small overlay:** it shows while dotHear is listening.
- **Paste where you are:** the text lands in the app in front of you, such as Notes, Slack or a browser field.
- **Plain mode:** your exact words, pasted as soon as you stop.
- **Polished mode:** dotHear rewrites what you said to follow a skill, then pastes it.
- **Skills:** Markdown files you write that say how a dictation should read. They live in a folder you own, the app has an editor for them, and a skill can belong to one app, so the same sentence can come out one way in Slack and another in Mail.
- **Copy the last dictation:** it stays in the menu bar panel until you quit, for the times a paste lands in the wrong place.

### Summaries and action items

- **Summary for each meeting:** what was said, plus the action items.
- **You pick the engine:** Apple's on-device model on macOS 26, or your own agent command line tool: Claude Code, Codex, GitHub Copilot, Droid, Qwen Code or Pi.
- **Templates:** Markdown files that say which parts a summary has. Standard, One to one, Customer call and Stand-up come built in, and you can write your own.
- **Ask:** type a question about your meetings and get an answer with the lines it came from. The engine you picked for summaries writes it.
- **Personal data removal:** optional. It takes names, emails, phone numbers and card numbers out of the text before it goes to an agent tool.

### Notes for AI agents

- **Off until you turn it on:** an agent reads nothing until you switch on "Let agents read your meetings" in Settings, under Summaries.
- **The `dothear` command:** list meetings, print a transcript, or search them from the terminal. "Add dothear to Terminal" in Settings puts the command on your path and asks for your Mac password once.
- **MCP server:** `dothear mcp` gives an agent the same three tools. Ask it what was decided in yesterday's call and it answers from your files.

### Setup

- **First run:** one step per screen for the microphone, system audio and the speech model, and it ends with "Say something".
- **Four permissions:** Microphone and System Audio Recording for meetings. Accessibility the first time you dictate, so dotHear can paste, and for speaker names. Calendar only if you ask to see your events.
- **Speech model:** dotHear tells you the size before the download starts. The download shows progress and can be paused, and you can switch models or remove one in Settings.
- **Languages:** English and 24 other European languages with the default model. Other models add Japanese, Chinese, Cantonese, Korean, Hindi, Arabic and more.
- **Light and dark:** both appearances, picked by your Mac or by you in Settings, with every control reachable from the keyboard.

## Questions and answers

### Does dotHear send my audio to the cloud?

No. Speech becomes text on your Mac, and dotHear has no cloud service of its own. Text leaves the Mac only if you pick an agent tool for summaries or polished dictation, and dotHear names the provider before you do.

### Does a bot join my call?

No. dotHear listens on your Mac, so nothing new joins the call.

### Does it work with Zoom, Google Meet and Slack?

Yes. It listens to the Mac's sound and not to one meeting app, so any call you can hear is a call it can write down.

### Which languages does it transcribe?

English and 24 other European languages with the default model. You can download other models in Settings: Parakeet Japanese for Japanese, SenseVoice for Chinese, Cantonese and Korean, and Whisper for Hindi, Arabic and about 100 more. Whisper is slower, so its words show up about a second after each sentence.

### Is it free?

Yes. dotHear is free and open source, and you don't need an account.

## How it's built

- **Native:** Swift and SwiftUI.
- **Speech:** six models to pick from in Settings, and all of them run on the Mac. Parakeet Ultra is the default, about 630 MB on disk. Parakeet v3 is about 490 MB, Parakeet Small is English only at about 220 MB, and Parakeet Japanese is about 600 MB. SenseVoice Small is about 240 MB. Those five run through FluidAudio. Whisper Turbo is about 650 MB and runs through WhisperKit.
- **Sound:** the microphone, plus a Core Audio process tap for what the Mac plays. That's why there's no audio driver to install.

## Build from source

You need an Apple Silicon Mac on macOS 14.4 or later, Xcode and XcodeGen.

1. Install XcodeGen: `brew install xcodegen`
2. Clone the repo: `git clone https://github.com/dotbrainhq/dothear.git`
3. Inside the `dothear` folder, create the Xcode project: `xcodegen generate`
4. Build it and run the tests: `xcodebuild -project dotHear.xcodeproj -scheme dotHear -derivedDataPath build test`

## Project layout

| Path | What it is |
|---|---|
| `App/` | The Mac app, written in SwiftUI. |
| `Packages/DotHearCore/` | Sound capture, speech and everything else with no interface. The tests live here. |
| `CLI/` | The `dothear` command and its MCP server. |
| `project.yml` | The XcodeGen file that creates the Xcode project. |
| `scripts/` | The release script. |

## License

The code is released under the [MIT License](LICENSE). The dotHear name and the dotHear icon are not covered by the license, so please use your own name and icon if you ship a copy.
