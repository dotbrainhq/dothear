---
version: 1
slug: "mockups-index-html"
primary_target: "mockups/index.html"
related_targets: ["mockups/live.html","mockups/meeting.html","mockups/dictation.html","mockups/settings.html","mockups/panel.html"]
---

# dotHear app screens (mockups)

Scope: five app screens as static HTML mockups of a native macOS app. Mode: Operate.

Audience and job: anyone on a Mac, mid-call or between calls, who wants a private transcript or to type by voice. Attention is on the conversation, so every screen must be readable in a glance.

Tasks: start and stop a meeting; read, search and copy a live transcript; review a meeting with its summary; dictate with a skill; grant permissions and choose where summaries run.

Constraints: light and dark; native macOS controls; recording state never by color alone; no hover zoom, lift, fade or slide reveals; synthetic content only.

Direction chosen by Claude on the user's instruction to decide for him; no decision page was shown. A re-roll stays open after he sees the mockups.

## Direction contract

THESIS: A recording app should say, at all times, whether it is listening and where the words go. dotHear refuses the notetaker default of a grey chat log with one purple accent and a hidden recording dot.

OWN-WORLD: Broadcast studio signage. A lit "Listening" sign in lamp red is the only red in the product and appears only while audio is captured. Shell, actions and selection are ink on near-white neutrals (black and white, revised 2026-11-17 after the owner found the green palette basic). Color only carries meaning: red is listening, green is stays on this Mac. No yellow or amber anywhere (owner rejected it 2026-11-17): problems, marked moments, search hits and the sends-text-out label are neutral gray with ink text. First run is a dark stage with a signal-path drawing that lights up step by step. System type (SF Pro), tabular numerals for every time. Me in green, Them in ink. Changes are instant steps, no easing (raised from the acetate manual challenger). Destructive actions sit apart with empty space around them (raised from the developer console challenger).

STORY: The person sees it is listening, sees the words land under Me and Them, sees "On this Mac only", and copies what they need.

FIRST VIEWPORT: Live transcript window, 920 by 640. Title bar holds the Listening sign with elapsed time at left, search and Copy all at right. Transcript column fills the window: speaker label and time in a narrow left gutter, text at 15px. Footer strip: where the words go, Mark moment, Stop.

FORM: Broadcast "on air" signage, candidate 4 of 7 on the ordered list. seed:c4729ffdc8521dce

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
