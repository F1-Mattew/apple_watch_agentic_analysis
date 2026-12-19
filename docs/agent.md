# Agent

The iPhone turns a question into an analysis card with Claude.

## How it works

1. The app sends the question, the catalog of primitives (`docs/analysis.md`) and a
   short session summary: activity, duration, capture mode, recorded streams, marks.
   **Raw sensor data never leaves the phone.**
2. Claude answers with a `propose_card` tool call: a list of steps and a display
   (the same `AnalysisSpec` format as the default cards).
3. The app runs the card locally with `AnalysisEngine` and sends back only the
   result (e.g. `3 events`, `1st half: 4.2 km`). Claude checks it and replies in one
   or two sentences, or fixes the card (at most 4 rounds).
4. **Keep this card** saves it in `Documents/Cards/<activity>.json`. Kept cards show
   in the report of every session of that activity. Long press to remove one.

Code: `Packages/Core/Sources/Core/Agent` (prompt, tool, request and parsing, tested on
Linux) and `Apps/Phone/Agent` (Keychain, HTTP, chat UI).

## Settings

| Setting | Default |
|---|---|
| Server | `https://api.anthropic.com` (any server with the Messages API works) |
| Model | `claude-sonnet-5-5` |
| API key | yours, stored in the Keychain |

### Providers

Settings > Agent > Provider. Each one keeps its own key.

| Provider | Cost | Key |
|---|---|---|
| Claude | paid per use, best cards | [console.anthropic.com](https://console.anthropic.com/settings/keys) |
| Gemini | free daily quota | [aistudio.google.com](https://aistudio.google.com/apikey) |
| Groq | free, about 100 questions a day | [console.groq.com](https://console.groq.com/keys) |
| Ollama | free, on your Mac | none |

Gemini and Groq use the OpenAI chat format; the app converts. Free tiers and model
names change often: if a request fails, check the model name in Settings > Agent.

### Free option: a model on your Mac (Ollama)

No API key, nothing leaves your network. Works only when the iPhone is on the same
Wi-Fi as the Mac, so analyze after the session, at home.

1. Install [Ollama](https://ollama.com) on the Mac and pull a model that supports
   tool calling, e.g. `ollama pull qwen3:8b` (bigger is better if the Mac has the RAM).
2. Let it listen on the network: `OLLAMA_HOST=0.0.0.0 ollama serve`.
3. In the app: Settings > Agent. Server `http://<your-mac>.local:11434`, model `qwen3:8b`,
   no API key needed. Allow local network access when iOS asks.

Small local models make more wrong cards than Claude: check them with the
10 test questions below.

On api.anthropic.com, requests use server-side fallbacks (`fallbacks: "default"`):
if a safety filter declines, the API retries on another model by itself.

## M4 test questions

M4 is done when at least 8 of these 10 give a correct card on a real session.

| # | Activity | Question | Expected card |
|---|---|---|---|
| 1 | Football | How many sprints above 25 km/h? | speed > 6.9 m/s, count |
| 2 | Football | What distance did I cover in each half? | integrate speed, split halves |
| 3 | Football | What was my top speed? | max speed, scale 3.6 |
| 4 | Football | How much time did I spend walking vs running? | zones on speed |
| 5 | Football | Where did I spend the most time on the pitch? | heatmap |
| 6 | Basketball | How many jumps did I make? | free_fall, count |
| 7 | Basketball | How high was my best jump? | free_fall, max height |
| 8 | Basketball | Time in each heart rate zone? | zones on hr.bpm |
| 9 | Free | What was my average heart rate after the mark? | split_by_marker, mean |
| 10 | Free | How long was I above 150 bpm? | threshold events on hr, total duration |

Note the answer and whether the card was right in a copy of this table.

## Session types

Session types (stack icon on the iPhone home) say what to record and show for a sport:
name, icon, capture mode, GPS, up to 4 live values on the watch, heart rate alert and
report cards. Football, basketball and free are built in.

**New session type with the agent**: describe the sport and what you want to see live
and after. The agent calls `propose_session_type`; the app checks every card on a fake
session and sends problems back, so the agent fixes them. **Save** stores the type in
`Documents/SessionTypes.json` and sends it to the watch, where it shows first in the
start list. Live values and mode can still be changed on the watch.

Live values are limited to what the watch computes in real time
(time, heart rate, distance, speed, top speed, sprints, jumps, best jump, marks).
Report cards can use the whole catalog.
