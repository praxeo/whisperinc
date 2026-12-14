# WhisperInk — CLAUDE.md

Push-to-talk dictation for Windows (WPF, C#/.NET 8). Hold **Ctrl+Space**, talk, release, and the transcript is pasted where you were typing. Cloud and local (CrispASR) transcription sit behind one interface. It's built for clinical dictation into an EHR.

**Read [Part 1](#part-1--start-here) every session.** It has the current state, the rules that don't bend, how to build, test and deploy, and where to look when something breaks. The rest is reference: go to the Part for the area you're changing.

| Part | Covers |
|---|---|
| [1. Start here](#part-1--start-here) | What it is, current state, the rules, build/test/deploy, triage, working with the owner |
| [2. How a dictation works](#part-2--how-a-dictation-works) | Press → release → outcome, threads, timing |
| [3. Reference](#part-3--reference) | Files, config, hook, capture, reliability, cloud connections, delivery, UI, logging, dispatch |
| [4. Providers](#part-4--providers) | Catalog, which to use, biasing with measured results, per-provider notes |
| [5. Local ASR (CrispASR)](#part-5--local-asr-crispasr) | Deployment, updating, how it's run, DLLs, punctuation, building from source |
| [6. Recipes](#part-6--recipes) | Adding a provider, field, knob or menu item; changing a default; touching the stop path; measuring |
| [7. Testing](#part-7--testing) | The harness, the live probes, and what no test covers |
| [8. Troubleshooting](#part-8--troubleshooting-and-gotchas) | Gotchas, by area |
| [9. History and decisions](#part-9--history-and-decisions) | Timeline, and what was decided against |
| [10. Roadmap](#part-10--roadmap-and-open-questions) | Open questions, known bugs, backlog |
| [Maintaining this file](#maintaining-this-file) | How to keep it true |

---

# Part 1 — Start here

## 1.1 What this is, and the bar it has to clear

WhisperInk is a push-to-talk dictation tool for Windows: hold **Ctrl+Space**, talk, release, and the transcript is pasted into whatever window you were typing in. It is a WPF app (C#, .NET 8) with a pluggable transcription layer: cloud APIs (ElevenLabs, Deepgram, Soniox, Google, …) and local models run through CrispASR on the machine's GPU or CPU.

Its main use is **clinical dictation**: exam findings and notes pasted straight into an EHR. That sets the engineering bar. A wrong word can be a wrong finding, a lost dictation is lost clinical work, and a paste into the wrong window can land in the wrong chart. Every design decision below follows from that. When in doubt, choose the behaviour that loses nothing and says so out loud.

## 1.2 Current state (2026-09-28)

| | |
|---|---|
| `main` | `main` and `origin` (`praxeo/whisperinc`, **public**) match, pushed 2026-12-13 at the owner's word after a scan for keys, names and dictation text. The last commits: `c6c3981` (2026-12-13, branch `docs/crispasr-0859-short-takes`, fast-forwarded): CrispASR v0.8.59 deployed, Cohere Transcribe 2 measured, Qwen3 on Q8_0 on the desktop, the A/B script's `-Device`/`-PortOffset`, and the short-take test tooling of 2026-12-06/07 with its docs. Before it, on 2026-12-06, `46408ec` (branch `feat/soniox-v6`, fast-forwarded) and the docs commit recording its deploy. `46408ec` took Soniox v6 as the shipped model with a repair for v5, strict English and a medical context on every Soniox request, harness sections 0e and 1e, the corpus runner's new models, the measurements in Part 4, and the restorations below. Before those, `origin` ended at the merge `34f8c24` (2026-11-25). That merge joined `0a08f39`, the tip of `feat/mic-level` (Zoom Scribe Pro, the one-copy guard, the Zoom warning and the 🎚 Level menu, 2026-10-30 to 11-08), with the desktop's uncommitted work, committed as `23ef0d4` (the mic found by name, harness and bias tooling). It kept the desktop's copy of this file and of the harness whole, dropping main's changes to both; they were put back on 2026-12-05 and committed with the Soniox work (main's side: `git show 0a08f39:CLAUDE.md`, `git show 5077399:_scratch/crisp-harness/Program.cs`). Earlier: the real level bars (`b1cab35`), pushed 2026-10-13 when the owner asked for local and remote to be synced; and 2026-09-29 at the owner's request, TranscriptGuard with Omi's list warning (`c1006e5`), the stuck-Ctrl fix (`581ee96`), the Mistral fix (`3901b4d`), Mistral's tuned request (`d5b554f`) and the docs after it, fast-forwarded from `feat/omi-warning`. Each diff was scanned for keys, names and dictation text first. Commit and push only when the owner asks |
| Running build (desktop) | `_publish\WhisperInk.exe` is `46408ec` since 2026-12-06 18:36: Soniox v6 with strict English and the medical context ([4.6](#46-soniox)) on top of `34f8c24`. Scribe v3 active and the VEC opened at start; 2 older Zoom takes ("no text returned", 12-04 and 12-05) wait under ↻ Unsent. `34f8c24` ran from 2026-12-05 18:08: the mic found by name with the missing-mic warning ([3.4](#34-capture-pipeline-miccapturecs)) on top of everything in `5077399`, deployed after the VEC dropped off USB that afternoon ([8.1](#81-running-the-app)). Its first open saved the VEC as `Microphone (3- VEC GN-USB)`. Rollbacks are in `%TEMP%\whisperink-rollback-34f8c24\` (no Soniox strict or context; Soniox preset on v5), `%TEMP%\whisperink-rollback-5077399\` (Zoom, the one-copy guard and 🎚 Level, running from 2026-11-08 21:28; no mic by name), `-2b586cd\` (no Level menu), `-b099ce7\` (guard, no Zoom warning), `-89f8c0b\` (Zoom, no guard), `-b1cab35\` (before Zoom) and `-d5b554f\` (before the real level bars). The stuck-Ctrl fix and TranscriptGuard are live too. Scribe Medical's plain and streamed uploads were last checked live on `b1cab35` (2026-10-12: the six clips 12/12; `scribe-latency shipstream` 241–307 ms, no fallbacks, cancelled streams unbilled), and none of the later changes touch the upload. Old test builds `%USERPROFILE%\WhisperInk-step0\` and `-step1\` are stale (`b0476ca`) and dangerous to run ([8.1](#81-running-the-app)): they lack the one-copy guard, so one started alongside `_publish` gives two apps answering Ctrl+Space. A taskbar pin created at 19:29:00 on 2026-10-30 started `-step0` until it was repointed that evening; the icon and the Desktop shortcut both start `_publish` now (the icon clicked and checked at 20:00). Starting either one while WhisperInk runs only shows its bar ([3.8](#38-ui-menus-health-history-bundle)) |
| Active provider (desktop) | `elevenlabs`, which the owner changed to **Scribe v3** (`scribe_v3`) in the settings dialog at 17:26 on 2026-12-06 ([4.4](#44-elevenlabs-scribe-v2-scribe-v2-medical)). The same evening they set `soniox` to `stt-async-v6` and `mistral` to `voxtral-small-transcribe-3-0` (Mistral's preview; [4.11](#411-mistral-openai-cohere-cloud)) and tried each: Soniox from 17:31, Mistral from 17:34, Scribe v3 again from 17:35:54. Before that, `zoom-scribe` from 20:49 on 2026-12-05 to 17:22 on 2026-12-06 (Scribe v2 for four minutes), and `elevenlabs-medical` before it (the 18:02 and 18:08 headers on 2026-12-05). Before that, `zoom-scribe` from just before 20:00 on 2026-10-30, switched in the menu to try it, and still active on 2026-11-01. Before that, `elevenlabs-medical` from 20:37 on 2026-09-29, switched back for the next day's clinical work: Mistral had taken no real dictation through the app, writes *dysphagia* for *dysphasia*, and keeps audio 30 days. `mistral` from 19:21, when the owner added its key. Earlier that day `elevenlabs-medical`, restored after a switch to the then keyless `mistral` at 17:55 left Ctrl stuck ([2.1](#21-press)), and `elevenlabs` briefly. Before that, `omi-medical-edge` at 15:45 on 2026-09-28, while it was being tested. Earlier that day the owner tried Gemma 4 E2B and Canary-Qwen with ➕, and before those `qwen3-asr-1.7b-local` (from 14:18), which gets only the shared list, not the Scribe keyterms. `elevenlabs` (Scribe v2, streamed) that morning and on 2026-09-26. Before that, briefly `local-orukeet-q4_k` (2026-09-24), which broke a control on the clinical clips ([4.3](#43-context-biasing)), and `elevenlabs-medical`. **Read `config.json` → `ActiveProviderId` rather than trusting this line**; it has changed often |
| Vocabulary | 18 terms in the shared Context Bias list since 2026-09-28 (the owner added `Qwen3-ASR`, fixed `Unsloth` and dropped CUDA, Vulkan, GGUF and SJS/TEN; the measurements before then used 21) and 228 Scribe-only keyterms, so 246 go to ElevenLabs on every take. Over 100, ElevenLabs bills each take as at least 20 s |
| Local ASR | CrispASR **v0.8.59** CUDA (prebuilt release) in `%APPDATA%\.WhisperInk\cohere-gguf\`, deployed 2026-12-13 at the owner's request, after an A/B against v0.8.38 on both GPUs at once: no regressions, the same clinical-clip results, every model 5–26 % faster ([5.2](#52-updating-prebuilt-releases-the-normal-path)). v0.8.38 is in `.old-2026-12-13-2020\`. It's the first release that runs **Cohere Transcribe 2** (v0.8.57), measured the same day ([4.3](#43-context-biasing)); its Q8_0 is in `staging-models\`, kept out of the model folder because `cohere-gguf-server`'s glob would take it ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)). Granite Speech 5.0 2B was measured on a staged v0.8.55 on 2026-11-22 and doesn't beat Qwen3 ([4.3](#43-context-biasing)). Nor do two fine-tunes of Qwen3 itself: Musci-ASR (2026-11-22) and a medical one (2026-11-23), which recites the list after short takes. It carries upstream's fixes for both CrispASR bugs WhisperInk reported: Voxtral 3B no longer returns a page of `<unk>` with the bias list (#472), and the server no longer transcribes a piece of silence it cut from a long take (#471). Best local preset: `qwen3-asr-1.7b-local`, still the only one with all six clinical clips right with the list ([4.3](#43-context-biasing)). **On the desktop it runs cstr's Q8_0 since 2026-12-13** (the owner's call): the file is in the model folder and the preset's `LocalModelGlob` names it (`qwen3-asr-1.7b-q8_0.gguf`, a one-line config.json edit, backup `config.json.bak-20261213-203410`). Q8_0 halves the shipped Q4_K's errors on real dictation (1.7 against 3.4 %, measured 2026-11-23); on v0.8.59 it got all six clips and both 32 s takes right with the list. The shipped preset still names any `qwen3-asr-1.7b-*.gguf`, so other machines run whatever Qwen3 file they have, the laptop's Q4_K included. It runs in 60 s pieces, and WhisperInk cuts its longer takes at pauses itself (2026-09-24/25); keep that, since upstream's fix judges a piece by its loudest 100 ms ([10.3](#103-backlog)). Voxtral Mini 3B (the shipped `voxtral-local`) now works with the list, 5 of 6 clips: it misses *ureterolithiasis* on the clip alone. New models are added by dropping the GGUF in that folder and clicking ➕ ([6.1](#61-add-a-provider)); on 2026-09-24 the owner added Orukeet (8200) and Granite 2B Plus (8201) that way, and parakeet-ultra is downloaded and offered |
| Audio archive (desktop) | **Keep all audio is on** since 2026-09-28 (`KeepAudio: true`): every take's audio and text goes to `%APPDATA%\.WhisperInk\archive\` for good. Before then, delivered takes' audio was deleted, so there's no real dictation audio from earlier ([3.5](#35-reliability-never-lose-a-dictation)) |
| Zoom | The `zoom-scribe` preset (Zoom Scribe Pro, [4.14](#414-zoom-scribe)), built and measured live on 2026-10-30, committed (`89f8c0b`, branch `feat/zoom-scribe`, merged into `main` in `34f8c24`) and deployed that evening. 3.4 % on the 16 real takes, 2.5 % on the read-aloud set (second only to ElevenLabs), ~1 s a take. Its key has been in `config.json` since 20:00 that evening: the owner pasted it into a pop-up, Zoom accepted it, and it went in with the app closed (backup `config.json.bak-20261030-200039`). The probes' key file is in the Recycle Bin, so `zoom-probe.ps1` now reads the key from the provider. The warning on text from Zoom's own detection ([4.14](#414-zoom-scribe)) is committed (`2b586cd`) and deployed 2026-11-01. No real take has set it off yet, so its cue hasn't been seen on screen: none of the 21 takes through the app from 2026-10-30 20:17 to 2026-11-01 01:48 needed the retry |
| Omi | The Omi Health presets `omi-medical` and `omi-medical-edge` ([4.13](#413-omi-health)), committed and deployed 2026-09-28, keys set, measured live the same day: on the six scripted clips neither was fit for charting; on 16 real dictations the flagship with the list scored 2.4 % (second only to ElevenLabs), and the open Edge model 7.5 %, so it isn't worth running locally |
| Mistral | Key set and the preset tuned from live measurement on 2026-09-29 ([4.11](#411-mistral-openai-cohere-cloud)): phrases with underscores (a space failed every request), segment timestamps (they make its list work), the model pinned. 5.2 % on the read-aloud set, fourth of the cloud providers, with clinically different substitutions (*dysphagia* for *dysphasia*). Keeps audio 30 days without zero retention |
| Non-speech guard | `TranscriptGuard` ([3.10](#310-dispatch-and-the-transcriber-contract)), built 2026-09-28 after the read-aloud set showed Qwen3 with the list reciting the whole list for a cough: a take that is only the list is refused ("List only! Saved ↻"), a list after real text is delivered with "⚠ Check the text!". Over 6,242 real outputs plus 270 of the owner's dictations it flags exactly the three recitals. Committed (`c1006e5`) and deployed 2026-09-29 |
| Machines | Desktop: 2× RTX 3090 (`nvidia-smi` on 2026-09-24 listed only these two; the RTX 3080 noted earlier didn't show), CUDA. Laptop: 8-core Ryzen 5825U on CPU, still a pre-v0.7 CrispASR. `config.json` is per machine |
| Microphone (desktop) | "VEC GN-USB", a USB gooseneck on root hub port 7, chosen by name (`SelectedDeviceName`: `Microphone (3- VEC GN-USB)` since 2026-12-05). It has dropped off USB three times ([8.1](#81-running-the-app)): on 2026-10-11, back on another port after six silent takes; at 18:41 on 2026-10-12, when WhisperInk recorded from the only other input, an empty "Realtek USB2.0 Audio" jack, and every take was "Too quiet?" until the mic was back at 21:41; and at 17:26 on 2026-12-05, when a webcam's mic stood in, about 20 dB too quiet, until 17:58. Suspect its cable or port 7. Built after the second: the real level bars (`b1cab35`), and the mic found by name with a warning when it's missing ([3.4](#34-capture-pipeline-miccapturecs)), committed in `23ef0d4`, deployed on 2026-12-05 (`34f8c24`) and never yet tried with a real unplug ([7.4](#74-what-no-test-covers--check-by-hand)). Its Windows input level is **100 % = +22.5 dB, the top of its range** (checked 2026-11-08; 94 % on 2026-09-23), and it has no Windows audio effects. Over all 2,173 archived takes to 2026-11-08: no dropouts or repeated buffers, 30–40 dB of signal over noise every day, and loud bursts that distort in 144 of 1,569 delivered speech takes ([3.4](#34-capture-pipeline-miccapturecs)). 🎚 Level in 🎙 Microphone has been in the running build since 2026-11-08 21:28; its one use from the menu, at 17:48 on 2026-12-05, set the webcam standing in for the VEC. ⚡ Instant start, switched off while troubleshooting on 2026-10-12, is on again (`WarmMicEnabled: true` on 2026-12-05) |
| Web takes | Since 2026-12-06, elevenlabs-web's saved takes (266, half of them under 3 s) are a test set with an answer key in `ab-corpus\web1\` ([7.3](#73-other-tools)). On the real short takes Soniox v6, Scribe v3, Chirp 3 and Zoom tie at 96 %, and Scribe v2 Medical scores 89 %. Of the 8 words the owner reported as wrong, Soniox, Chirp and Zoom get all 8, Scribe v3 gets 7 and Scribe Medical 2 ([4.3](#43-context-biasing)). Since 2026-12-07 there is also a **short-utterance set**: 650 takes of four words or fewer, from WhisperInk's archive and the web, in `ab-corpus\short1\`. On its 225 clinical clips with the list, Chirp, Soniox v6, Zoom, Scribe v3 and Scribe v2 score 93–95 %, within noise of each other, and Scribe Medical 91 %. On the 405 others, Zoom and Scribe lead (92–93 %) and Soniox trails (80 %) |
| Open work | [Part 10](#part-10--roadmap-and-open-questions) |

## 1.3 The rules that don't bend

1. **Never lose a dictation.** Every take that passes the guards is journaled to `%APPDATA%\.WhisperInk\unsent\` (the WAV and a sidecar, queued before transcription starts). It is deleted only once its text is delivered, and kept with a reason on every other outcome, including a crash (see [3.5](#35-reliability-never-lose-a-dictation)). With **Keep all audio** on, "deleted" becomes "moved to `archive\` with its text": the journal then never deletes audio at all. The newest few takes the silence guard drops are kept too, in case one was quiet speech. A change to the stop path that can drop a take is a bug, even on an error path.
2. **Never paste into the wrong place.** Text is pasted only when the window the take *started* in is verifiably in front. Otherwise it goes to the clipboard with a warning. Log window handles, never titles, because titles can carry patient names.
3. **Fail loudly.** Every failure gets the Error tone, a status and a `debug.log` line. "Delivered, but check it" gets the Warn tone. `Success` means *all of it, pasted where you were typing* and nothing less. A silent failure, such as a backend returning empty text or a mic that quietly stopped, has been the worst bug class in this codebase.
4. **Nothing slow on the hotkey path, or on the UI thread at all.**
   - The keyboard-hook callback runs **on the UI thread**, so a UI-thread stall delays every keystroke on the machine.
   - The press path opens no device and does no network work there.
   - The stop path holds the recording lock (`_recState` = Stopping) the whole time, so anything slow there is a dead hotkey.
   - Transient status text uses `FlashStatus`, never a `Task.Delay` inside the stop path.
5. **Measure before believing.** Vendor docs have been wrong here repeatedly: Smallest.ai's language list, Reson8's parameters, ElevenLabs' `file_format` latency claim, and upstream CrispASR "no-op" biasing claims that quietly stopped being true. Numbers in this file carry a date and a method. Re-measure before relying on an old one, and A/B any CrispASR release before deploying it.
6. **The repo is public; the audio is clinical.** Never commit API keys, voice recordings, transcripts or personal names. `.gitignore` covers `_scratch/**/*.wav` and `_scratch/**/results/`. `debug.log`, `history.json`, `unsent\` and support bundles do contain transcripts, which is a known gap in [Part 10](#part-10--roadmap-and-open-questions).

## 1.4 Build, test, deploy

```powershell
# build (0 warnings expected)
dotnet build -c Release

# harness: pure logic, fake servers, streamed upload (no API calls, no crispasr)
cd _scratch\crisp-harness
.\make-speech.ps1                 # once per machine: speech.wav is git-ignored, and every run reads it, even `fast`
dotnet run -c Release -- fast
# the full run adds the real crispasr.exe on CPU:  dotnet run -c Release
```

**Deploying to the desktop's running copy.** `publish.ps1` deletes `_publish\` and republishes, and it can't while WhisperInk runs, because the exe is locked. The procedure used on 2026-09-23 costs about 6 s of downtime and never interrupts a take:

1. **Commit first**, then publish. The version stamp (About box, support bundle) is git HEAD at publish time, so a build from uncommitted changes carries the previous commit's hash: the `a9e288a` deploy was stamped `a16352c`. Publish to a staging folder outside the repo with the same flags `publish.ps1` uses:
   `dotnet publish WhisperInk.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:PublishTrimmed=false -p:PublishReadyToRun=true -o <stage>`
2. Check `debug.log` for a take in flight. The last `StartBatchDictation: capturing` line must be followed by a line that ends the take:
   - `Batch pipeline:`;
   - `StopBatchDictation: exit` or `UNHANDLED`;
   - an early discard: a `[skip]` for a tap, no audio or silence, or an `[error]` saying nothing was recorded or there's nothing to transcribe.
   
   Two lines **don't** end a take: `[skip] hotkey pressed while the previous take is still transcribing`, and a microphone `[error]` that says "mid-dictation". Until the take has ended, wait. The owner may be dictating.
3. Copy `_publish\WhisperInk.exe` somewhere as a rollback, then `Stop-Process` WhisperInk. A kill is safe: a take still being recorded is the only thing lost, and step 2 rules that out. Anything journaled is recovered at the next start.
4. Copy the staged files over `_publish\`. **Retry on "file in use"**: OneDrive or Defender can hold the exe for a second or two after the process exits.
5. Relaunch through `explorer.exe "<repo>\_publish\WhisperInk.exe"`. A process started directly from a tool's shell can be killed along with that shell. A build with the one-copy guard closes itself if the old copy hasn't gone within 3 s, so check step 6's header is new.
6. Read the new `debug.log` header: the `Active provider: …` line, and any `Added new default provider` / `Repaired …` lines.

`LoadConfig` does not save after merging new defaults. A new preset lives in memory, and is re-added and re-keyed on each launch, until something calls `SaveConfig` (a provider switch, the settings dialog, a menu toggle). That's harmless, but it's why those startup lines repeat.

**Git.** Work happens on `feat/…` or `fix/…` branches, which are fast-forwarded into `main` and pushed. Commit or push only when the owner asks. Commit subjects follow `feat:` / `fix:` / `docs:` / `refactor:` / `perf:` / `test:`, with a body saying what changed and why, including measured numbers, and ending with the `Co-Authored-By:` line. Working copies are **CRLF** and the repo stores LF: `core.autocrlf=true` converts both ways, and there's no `.gitattributes`. The Edit tool preserves line endings; `sed -i` and ad-hoc scripts can write LF lines into CRLF files, so prefer the Edit tool.

## 1.5 When something goes wrong

Start in `%APPDATA%\.WhisperInk\`:

| Look at | For |
|---|---|
| `debug.log` | This session. Time-only timestamps; the header line has the date. Prefixes are listed in [3.9](#39-logging) |
| `debug.previous.log` | The session before (a restart rotates it). **Grab it before a second restart overwrites it** |
| ↻ **Unsent dictations** (tray or bar menu) | Every take that wasn't delivered, with its reason. Retry puts the text on the clipboard |
| History window | Every take that *was* delivered, including those only put on the clipboard |
| Support bundle (tray) | A zip of the config summary and log tails for sharing. It contains transcript text |

| Symptom | First place to look |
|---|---|
| Nothing happens on Ctrl+Space | `[hook-watchdog]` lines. Another app may own Ctrl+Space (PowerToys Peek did on 2026-08-28), or two WhisperInk copies are running |
| Starting WhisperInk only shows "Already running", or nothing at all | A copy is already running and the new one closed itself ([8.1](#81-running-the-app)); the `[startup]` line is in the running copy's log. If nothing showed, that copy may be hung: `Get-Process WhisperInk`, stop it, start again |
| Every take fails with 401 | The `Active provider: … (auth=…)` line. The key is sent in the wrong header, or it's missing |
| A take vanishes with a quiet blip or "Too quiet?" | The silence gate judged it silent. It's under ↻ Unsent → 🔇 Judged silent; compare the `[skip]` line's RMS and speech values with [3.4](#34-capture-pipeline-miccapturecs) |
| **Every** take is "Too quiet?", with `RMS 0.00002 … peak 0.0001` in each `[skip]` line and flat level bars | Not a quiet voice: WhisperInk is recording from an input with nothing on it. The dictation mic dropped off USB and the saved index now points at another device ([8.1](#81-running-the-app), 2026-10-12). Those takes hold no speech, so a retry can't recover them. A build with the missing-mic warning says "⚠ Mic not connected" and "Mic missing!" instead; on one, this pattern means the chosen mic is connected but delivering nothing |
| "⚠ Mic not connected" on the bar, a Warn tone at every press | The chosen mic isn't in Windows' device list and another input is standing in ([3.4](#34-capture-pipeline-miccapturecs)). Plug it back in, or pick another under 🎙 Microphone. The `[mic] opening […]` lines say which device each open used |
| A take is "lost" | ↻ Unsent first, then History, then the log around its time. `[unsent] kept …` gives the reason, with the transcriber's `HTTP` or error line just before it. A failed request logs no `[error]` |
| A local model returns empty text | `CrispAsr(` lines. Exit code `-1073741515` means a missing DLL |
| A local model pastes `<unk><unk>…` | A bias term the model's tokenizer can't handle: Voxtral 3B and "epigastric" ([8.3](#83-local-asr)) |
| A take ends with the bias list, or a sentence nobody said | A local speech-LLM was given a piece of pure silence ([8.3](#83-local-asr)) |
| A local model transcribes badly | Which GGUF `LocalModelGlob` actually picked up (see [6.1](#61-add-a-provider)) |
| A model copied into the model folder isn't offered in 🔌 Provider | `[models]` lines: still being copied, not a readable GGUF, not speech-to-text, or a provider already loads it (a loose glob counts). See [8.3](#83-local-asr) |
| Slow cloud takes | `[net] new connection` (the connection wasn't reused) and `took …ms` lines |

## 1.6 Working with the owner

- The owner is a clinician who **dictates to Claude with WhisperInk itself**. Messages can carry ASR artifacts ("Scribe VT" meant Scribe V2, "11 labs" meant ElevenLabs), and a test dictation can land in the chat. Read for intent.
- They want evidence and a recommendation, not a survey of options. Measured numbers beat claims.
- Product decisions already made, so don't re-propose them without new evidence ([Part 9](#part-9--history-and-decisions)):
  - no LLM post-processing or "correction" of transcripts;
  - no realtime/partials mode for now;
  - Modulate was rejected;
  - Scribe Realtime is unfit;
  - local CPU inference on the laptop is acceptable, so don't push cloud because it's faster.
- `plans/` holds past sprint prompts and handoffs, and `LEARNINGS.md` holds build gotchas. Neither is kept current; this file is.

---

# Part 2 — How a dictation works

Everything below is in `MainWindow.xaml.cs` unless another file is named. Read this before changing the press or stop path.

## 2.1 Press

`KeyboardHookService` sees Ctrl (either side) held and then Space go down. It swallows the Space, turns on key suppression at once, and queues `StartBatchDictation(target)` with `Dispatcher.BeginInvoke`, where `target` is the foreground window at that moment. The hook callback itself runs on the UI thread, which installed it, and only queues work, so it returns fast. Space pressed before Ctrl does nothing.

1. **Key check.** A provider that needs a key and has none gets the Error tone, "No API key!", a balloon and an `[error]` line, and nothing is recorded. "Needs a key" means anything except a CrispASR preset or a *localhost* `Http` provider.
2. **Recording lock.** `_recState` goes 0→1 by `Interlocked.CompareExchange`. If a previous take or a retry is still transcribing (state 2), the press gets the **Dismissed** blip and a `[skip]` line. It used to be ignored silently.

   **Both early returns release the modifiers** (`ReleaseAllModifierKeys`), as a real take does. The hook turned suppression on at Space-down, so it swallows the physical Ctrl key-up; without the release Windows keeps Ctrl down. That happened on 2026-09-29: the provider had been switched to a keyless Mistral, every Ctrl+Space left Ctrl held, and every later keystroke became Ctrl+key, with apps dinging at the combinations they don't know. A reboot didn't clear it, because Mistral was still active. Until then neither return released anything, and the no-key one was silent.
3. **Target.** `_pressTicks` and `_targetWindow` are recorded now, when the take really starts. A press during a previous take's transcription used to re-point that take's paste.
4. **Start chirp, first.** It's the only confirmation that the press registered, so nothing queues ahead of it (enqueue cost ~0 ms, `UiSoundPlayer`).
5. **Housekeeping.** `BeginSuppression` re-arms the suppression the hook turned on at Space-down, modifiers are released (`TextInjector.ReleaseAllModifierKeys`), the mic idle timer stops, and the bar turns red with "🎙 REC" and the histogram.
6. **Streamed upload.** For an ElevenLabs provider with `StreamUpload` on, `BeginStreamedTake` opens the take's request now; its network work runs on the thread pool ([3.6](#36-cloud-connections-and-the-streamed-upload)).
7. **Capture.** `MicCapture.BeginCapture(sink)` attaches a WAV writer and seeds it with the last 400 ms from the pre-roll ring, so the recording starts *before* the press. If there's a stream, the sink gets the same bytes. On a cold device it opens one (~130 ms) and the pre-roll is 0. If no device opens: "No mic!" and the Error tone.
   - **Which device:** the chosen mic, found by name each time a device is opened ([3.4](#34-capture-pipeline-miccapturecs)). While it isn't connected, another input stands in and every press says so: "🎙 REC ⚠ other mic" and the Warn tone after the Start chirp (the Error tone and a balloon at the press that first finds it gone). Just before capturing, such a press looks once more (about 0.3 ms) and goes back to the chosen mic if it has been plugged in again, which costs that take its pre-roll.
8. **Pre-warm.** With no stream, `PrewarmConnection` opens the connection to a cloud provider while the user talks.

## 2.2 Release

While recording, the hook swallows every physical Ctrl and Space event. The first key-up of either ends the take by queueing `StopBatchDictationAsync`, which runs on the UI thread through `RunSafe` so faults reach `debug.log`. `_recState` goes 1→2 and stays there until the `finally`.

1. **Capture ends.** `EndCapture(postRollMs)` runs on the thread pool. It waits up to 80 ms for the in-flight buffer so the last word isn't clipped, then returns the WAV. A tap skips the wait.
2. **Guards.** Anything that isn't a tap first gets the **Stop** chirp (800 Hz). Then each guard can end the take early:

   | Guard | Condition | Result |
   |---|---|---|
   | Tap | Held < `MinHoldMs` (250) | Dismissed blip, "(tap)" — no API call |
   | No audio | Empty WAV | Dismissed, or Error "Mic lost!" if the device died |
   | Mic cut out | Device error mid-take, or capture ≥ 1 s shorter than the hold (a stall; the device is reopened) | Flagged; the take continues and is delivered with a warning |
   | Dead input | Peak exactly 0: privacy switch or hardware mute | Error "No mic signal!" |
   | Silence | RMS < `SilenceThreshold` (0.003) **and** no sustained speech (`SpeechDetector`) | Dismissed "(silence)", or Warn "Too quiet? Saved ↻" after a hold of 1.5 s or more. The take is kept under ↻ Unsent → 🔇 Judged silent. Error "Mic lost!" if the mic cut out (kept the same way). The levels are logged in the `[skip]` line |

   The debug WAV (`Documents\MyRecordings\temp_audio.wav`) is written fire-and-forget *before* the silence gate, so a misjudged clip can be checked.
3. **Journal.** Only for takes that passed every guard (the silence guard keeps its own separately). `UnsentTakes.Begin` queues the WAV and sidecar write on the thread pool and returns at once. The transcription never waits for it, and a streamed take has been uploading since the press. From here on, every outcome either deletes the take or keeps it with a reason.
4. **Transcribe.** `TranscribeTakeAsync` calls the provider's transcriber from the factory under `TranscriptionDeadline.For(provider, seconds)`. A streamed take is finished, or falls back to the WAV upload ([3.6](#36-cloud-connections-and-the-streamed-upload)). It logs `{provider} took Nms … on Mms audio`.
5. **Coverage.** For a provider that reports word timing (ElevenLabs), `TranscriptCoverage` checks whether the text stops well short of the last speech in the WAV.
6. **Deliver.** `DeliverAsync` pastes only if `_targetWindow` is in front, allowing about 150 ms for a granted switch to land. Otherwise the text goes to the clipboard.
7. **Record.** The text goes to History and the journal entry is deleted, or kept as `incomplete`.
8. **Cue and log.** The outcome's sound (table below), then `Batch pipeline: capture=… transcribe=… paste=… TOTAL=…`.
9. **`finally`, always.** Cancel an unfinished stream, release modifiers (the hook swallowed the physical key-up, so a stuck Ctrl would turn the next keystroke into Ctrl+key), reset `_recState` to 0 and the UI, and restart the mic idle timer.

## 2.3 Outcomes and what the user hears

| Outcome | Tone | Status flash | Also |
|---|---|---|---|
| Pasted, complete | **Success** (1600 Hz) | — | Journal entry deleted |
| Pasted, but the transcript may stop early | **Warn** (660 Hz ×2) | ⚠ Check the end! | Balloon; take kept as `incomplete` |
| Pasted, but the provider's text needs checking (`ITranscriptWarning`: Omi's safety fallback dropped the term list, or Zoom's text came from its own silence detection, which can leave out words) | Warn | ⚠ Check the text! | Balloon; take kept as `unchecked`, for a retry with another provider |
| Pasted, but the text has your term list written into it after real text (`TranscriptGuard`, [3.10](#310-dispatch-and-the-transcriber-contract)) | Warn | ⚠ Check the text! | Balloon; take kept as `unchecked` |
| Not pasted: the provider answered with your term list and nothing else, which a speech model does with a take that has no speech in it (a cough, a throat clear) | **Error** | List only! Saved ↻ | Take kept as `failed` ("the term list came back instead of speech"); `[error] … returned your term list, not speech`; no balloon. A retry fails the same way, and says so |
| Pasted, but the mic cut out mid-take | Warn | ⚠ Mic cut out! | Balloon |
| Not pasted (window no longer in front) | Warn | Copied — paste it | Text on the clipboard; balloon |
| Tap | **Dismissed** (520 Hz, quiet) | (tap) | — |
| Judged silent | Dismissed; **Warn** after a hold of 1.5 s or more | (silence); after a long hold, Too quiet? Saved ↻ | Kept under ↻ Unsent → 🔇 Judged silent (the newest 5). "Mic lost!" (Error) instead if the mic cut out; kept the same way |
| No text for a take with sound in it, even quiet speech | **Error** (300 Hz) | No text! Saved ↻ | Take kept; `[error] … returned NO TEXT` |
| Deadline or request failed | Error | Timed out / Failed — saved ↻ | Take kept; balloon. Soniox, Deepgram, Chirp 3, Modulate, Smallest and Reson8 also land here on an *empty* transcript, instead of "No text!" ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)) |
| No API key | Error | No API key! | Nothing recorded; `[error] … has no API key`, a balloon, modifiers released |
| Retry from ↻ (menu) | Success; Warn for a local fallback or a possibly incomplete result; Error on failure or missing audio | Recovered — copied / Fallback — copied / ⚠ Copied — check end / Retry failed / Audio missing! / Busy — try again (no tone) | Text goes to the **clipboard**, never pasted, with a balloon. A failure keeps the take as "retry failed: …" |
| Mic died, dead input, no device | Error | Mic lost! / No mic signal! / No mic! | "🎙 MIC LOST" immediately if it dies mid-take |
| The chosen mic isn't connected (noticed between takes, at startup, or at a press) | **Error**, once | ⚠ Mic not connected (the idle label, until it's back or another is picked) | `[error] the chosen microphone, … is not connected`; balloon naming the mic and the input standing in. A balloon, no tone, when it's back |
| A take recorded from the stand-in input | **Warn** after the Start chirp, at every press | 🎙 REC ⚠ other mic | Then whatever the take itself earns: a working stand-in delivers normally |
| A take judged silent on the stand-in input | **Error** | Mic missing! | `[error] … of silence … standing in for …`; kept under ↻ Unsent → 🔇 Judged silent like any silent take, though it almost certainly holds nothing |
| Exception in the stop path | — (the exception is logged) | — | Take kept as `failed` (`WhisperInk error (…)`) |

## 2.4 Threads

| Thread | Runs |
|---|---|
| UI (dispatcher) | **The keyboard-hook callback.** A low-level hook calls back on the thread that installed it, and code comments calling it a separate "hook thread" are wrong. It only queues work, so it returns within `LowLevelHooksTimeout`. Also: start/stop orchestration and the stop path's `await` continuations (it never uses `ConfigureAwait(false)`; only two connection helpers do), delivery, retries, menus, config, every `DispatcherTimer` |
| NAudio capture thread | `MicCapture.OnDataAvailable` and `OnRecordingStopped` under `_gate`: the WAV writer, the pre-roll ring, the stream sink (`StreamedTranscription.Append`, which only copies and queues), and each buffer's level for the bars, which the UI reads without the lock. A lost mic is reported back with `BeginInvoke` |
| Thread pool | `EndCapture` (blocks up to `PostRollMs`), the silence measurement (`SpeechDetector.Measure`), UI sounds, the debug WAV, journal writes and deletes, the health loop, the GPU probe, the pre-warm, the streamed upload's `SendAsync` (in `Task.Run`, so first-use proxy detection can't block the UI), transcriber internals, CrispASR stdout/stderr handlers, the mic watch's look at Windows' device list every 3 s (its conclusion is acted on back on the UI thread), and the wait for another copy's knock (`SingleInstance`; what it does is queued back to the UI thread) |
| Dedicated STA threads | Every clipboard operation, joined synchronously (`TextInjector`) |

`_recState` changes only through `Interlocked.CompareExchange` (idle → recording at the press, recording → stopping at release, idle → stopping for a retry) and is reset with `Volatile.Write`. `Log()` appends with no lock, so two threads logging at once can occasionally drop a line.

## 2.5 Timing (desktop, 2026-09-23, Scribe Medical)

A typical 3–10 s take: capture 5–45 ms (the post-roll wait), transcription ~250–500 ms from release (streamed), paste 25–60 ms. That's roughly 0.3–0.6 s from key-up to text. The first take after a restart is slower (process warm-up; one took 804 ms). The first take after the mic has been idle 180 s starts cold (no pre-roll).

---

# Part 3 — Reference

## 3.1 Where everything lives

**Three places:**

1. **This repo**: `OneDrive\Desktop\whisperinc\` on the desktop. Resolve paths relative to the repo; never hardcode them.
2. **`..\CrispASR\`**: an optional sibling clone of the ASR engine, for source builds only, with one uncommitted local patch ([5.6](#56-building-from-source-rarely-needed)).
3. **`%APPDATA%\.WhisperInk\`**: all runtime state. It is not OneDrive-synced, which matters because it holds clinical audio and text.

| In `%APPDATA%\.WhisperInk\` | What |
|---|---|
| `config.json` | All settings and providers, including API keys. The app **rewrites it from memory** on every save |
| `config.json.bak-*` | Hand-made backups taken before edits |
| `debug.log`, `debug.previous.log` | This session's log and the one before. They contain transcript text |
| `history.json` | The last 100 delivered transcripts, newest first, **in plain text** (`{Timestamp, Text, TimeStr}`) |
| `unsent\` | `take-yyyyMMdd-HHmmss-fff.wav` plus a `.json` sidecar for every undelivered take |
| `archive\yyyy-MM\` | With Keep all audio on: every take that reached a provider, its WAV plus a sidecar with the text it produced, the provider and the outcome. Kept for good, about 2 MB a minute ([3.5](#35-reliability-never-lose-a-dictation)) |
| `cohere-gguf\` | `crispasr.exe`, its DLLs, every `*.gguf` model, and `.old-*` backups from CrispASR updates |
| `google-chirp3-sa.json` | The Chirp 3 service-account credential; `config.json` points to it |

**Two more places outside it:**
- The debug copy of the last take, `Documents\MyRecordings\temp_audio.wav`. It **is** OneDrive-synced on the desktop.
- Support bundles, which land on the **Desktop**, also synced.

**Source files** (line counts as of 2026-09-25):

| File | Lines | Responsibility |
|---|---|---|
| `MainWindow.xaml(.cs)` | 79 / 2368 | The floating bar and all orchestration: press/stop paths, dispatch, delivery, retries, config load/save, `BuildAppMenu`, adding a model from the model folder, tray and health wiring, the shared cloud `HttpClient`, pre-warm and stream hand-off |
| `App.xaml(.cs)` | 9 / 97 | Startup: the one-copy guard first, plus three crash handlers (UI-thread, AppDomain and unobserved-task) that write `Exception.ToString()` to `debug.log`. UI-thread exceptions are marked handled, so the app keeps running |
| `SingleInstance.cs` | 90 | One copy per Windows session: a named mutex held for the app's life, and a named event a later copy "knocks" on before it closes itself ([3.8](#38-ui-menus-health-history-bundle)) |
| `AppConfig.cs` | 1117 | The `TranscriberKind` enum, the `ApiProvider` model (settable fields, `Resolved*` helpers, `InheritFromSibling`, `RepairSupersededDefault`), `CreateDefaults()` and `InferKindFromLegacyId`. Its `AppConfig` class is **never instantiated**: config is read by hand in `LoadConfig` and written as an anonymous object |
| `KeyboardHookService.cs` | 251 | The `WH_KEYBOARD_LL` hook: the Ctrl+Space state machine, suppression, the synthetic-event filter, the watchdog |
| `MicCapture.cs` | 402 | The warm mic, `PreRollRing`, the stream sink, mic-failure flags, and the level of the take in progress for the bars (`TakeLevel`) |
| `MicSelection.cs` | 78 | Which capture device to open: the chosen mic found by name (the same mic on another USB port counts, and so does a name winmm cut short), or the first device as a stand-in with the missing mic named ([3.4](#34-capture-pipeline-miccapturecs)). Pure |
| `MicLevel.cs` | 159 | The mic's input level, Windows' own setting, read and set through Core Audio for 🎙 Microphone ▸ 🎚 Level ([3.4](#34-capture-pipeline-miccapturecs)) |
| `SpeechDetector.cs` | 171 | The silence gate's measurement: peak, RMS, the take's own noise floor, and sustained speech in 30 ms frames ([3.4](#34-capture-pipeline-miccapturecs)). Also the recording bars' scale (`MeterFraction`, `BlockRms`; [3.8](#38-ui-menus-health-history-bundle)) |
| `UiSoundPlayer.cs` | 229 | The six synthesized tones on one persistent output, following the default device |
| `TextInjector.cs` | 282 | Paste with clipboard restore, `CopyToClipboard`, `ReleaseAllModifierKeys`. `TypeTextTo` and `GetSelectedText` are **dead code** left over from the removed realtime mode |
| `ITranscriber.cs` | 79 | `ITranscriber` (`IsReady`, `TranscribeAsync(wav, biasTerms, ct)`), `ITranscriptCoverage` (word timing) and `ITranscriptWarning` (the provider says the text needs checking) |
| `TranscriptGuard.cs` | 109 | Recognizes a transcript that is the bias list itself (four or more list terms adjacent, in list order), so a speech model's answer to a take with no speech in it is never pasted ([3.10](#310-dispatch-and-the-transcriber-contract)) |
| `TranscriberFactory.cs` | 91 | Caches one transcriber per provider id; `Drop(id)` and `DropAll()` |
| `HttpTranscriber.cs` | 315 | OpenAI-style multipart (Mistral, OpenAI, Cohere v2, ElevenLabs, user-run local servers), the ElevenLabs extras and cleanup, the only `ITranscriptCoverage`, and `BeginStreamedTranscription` |
| `StreamedTranscription.cs` | 263 | The ElevenLabs upload streamed from key-press ([3.6](#36-cloud-connections-and-the-streamed-upload)) |
| `CrispAsrServerTranscriber.cs` | 626 | Spawns and supervises one `crispasr.exe --server` per local preset ([5.3](#53-how-whisperink-runs-it-crispasrservertranscriber)); `WarmUpAsync` starts one without a dictation; sends a long take in pieces for a preset that sets `chunk_seconds` |
| `LocalTakeSplitter.cs` | 190 | Cuts a long take at its own pauses into pieces that each hold speech, so a local speech-LLM is never given a piece of silence ([5.3](#53-how-whisperink-runs-it-crispasrservertranscriber)) |
| `LocalModelDiscovery.cs` | 678 | Drop-in local models ([6.1](#61-add-a-provider)): `GgufHeader` (a GGUF's architecture, name, and whether its vocabulary has cased words, read from the header), `LocalModels` (which files to offer, the provider a file becomes, its port), `LocalModelScanner` (keeps the model folder's list current off the UI thread, with a `FileSystemWatcher`) |
| `DeepgramTranscriber.cs`, `SonioxTranscriber.cs`, `GoogleChirp3Transcriber.cs`, `ModulateTranscriber.cs`, `SmallestTranscriber.cs`, `Reson8Transcriber.cs`, `OmiTranscriber.cs`, `ZoomScribeTranscriber.cs` | 214–443 | The protocol-specific cloud clients ([Part 4](#part-4--providers)) |
| `TranscriptionDeadline.cs` | 72 | Per-take deadlines, and `HttpBackstop` |
| `TranscriptCoverage.cs` | 115 | The incomplete-transcript check |
| `UnsentTakes.cs` | 298 | The take journal: begin, deliver, keep, recover, prune, plus the takes judged silent |
| `HistoryService.cs`, `HistoryWindow.xaml(.cs)` | 99 / 66 / 30 | Delivered-transcript history and its viewer |
| `HealthProbe.cs`, `ProviderDiagnostics.cs` | 214 / 140 | The 60 s background health check (the dot and banner), and the on-demand "Diagnose" report |
| `MenuModel.cs`, `TrayIcon.cs` | 83 / 138 | The shared `MenuNode` tree with its WPF renderer, and the tray icon with its WinForms renderer and balloons |
| `ProviderSettingsWindow.xaml(.cs)` | 288 / 283 | Edit providers, the active provider and the GPU backend. It edits a clone (`CloneProvider`) |
| `ContextBiasWindow.xaml(.cs)` | 55 / 39 | The shared bias-list editor, one term per line |
| `SupportBundle.cs` | 263 | Zips the diagnostics to the Desktop ([3.8](#38-ui-menus-health-history-bundle)) |
| `CrispGpuProbe.cs` | 154 | GPU detection for the menu tooltip. It runs `vulkaninfo --summary`, then `nvidia-smi`; its doc comment, which says `crispasr --help`, is stale |
| `AutoStart.cs` | 43 | The `HKCU\…\Run\WhisperInk` value |
| `AboutWindow.xaml(.cs)` | 55 / 37 | Version, commit, build date, runtime, OS, README link |

**Other files in the repo:**

| Path | What it is | Current? |
|---|---|---|
| `publish.ps1`, `publish-framework-dependent.ps1` | Single-file win-x64 publish to `_publish\` (self-contained, ReadyToRun) or `_publish-fd\` | Yes |
| `scripts\install.ps1 [-Desktop]` | `publish.ps1`, then Start-menu (and Desktop) shortcuts | Yes |
| `scripts\install-shortcuts.ps1`, `scripts\uninstall.ps1 [-RemoveBinaries]` | Shortcuts; removal of shortcuts and the Run key. `%APPDATA%` is never touched | Yes |
| `scripts\update-crispasr.ps1 -Tag <tag> [-Asset] [-Zip]` | Deploys a prebuilt CrispASR release ([5.2](#52-updating-prebuilt-releases-the-normal-path)). `-Tag` is required (it used to default to v0.7.1, below the v0.8.30 floor); `-Zip` deploys the zip that was A/B'd instead of downloading again | Yes |
| `scripts\restore-crispasr.ps1 -Backup <folder>` | Puts back the exe and DLLs from a `.old-<stamp>` folder `update-crispasr.ps1` made, and smoke-tests them. GGUFs untouched | Yes |
| `scripts\build-crispasr.ps1` | Source build ([5.6](#56-building-from-source-rarely-needed)) | Risky; see there |
| `scripts\get-model.ps1 <repo> [file]` | Downloads a GGUF from Hugging Face into `cohere-gguf\` as `<file>.part`, and renames it only once its size and SHA-256 match what Hugging Face publishes; resumes; never overwrites. With no file name it lists the repo's GGUFs. Accepts a pasted link. Pure ASCII (PowerShell 5.1) | Yes |
| `scripts\download-cohere-{gguf,q4,q6k}.ps1` | Hugging Face downloads into `cohere-gguf\`. Superseded by `get-model.ps1` | q4 and q5 would hijack `cohere-gguf-server`'s loose glob |
| `scripts\generate-icon.ps1` | Regenerates `Assets\icon.ico` | Yes |
| `_scratch\…` | Test harnesses and measurement tools ([Part 7](#part-7--testing)) | Yes |
| `README.md` | User-facing setup and features | **Stale** in many places; see [Part 10](#part-10--roadmap-and-open-questions) |
| `docs\TRANSCRIPTION_ACCURACY_GUIDE.md` | User-facing accuracy guide | Lags: no Scribe Medical, no streaming |
| `LEARNINGS.md` | Build and packaging lessons (April 2026) | Still valid; folded into [8.5](#85-building-and-tooling) |
| `plans\*.md` | Past sprint prompts and handoffs (elevenlabs-web port, Cohere biasing, packaging, accuracy plan) | Historical |
| `server\` | The April FastAPI Cohere server | Historical, unused |

## 3.2 Configuration

`config.json` is read by hand in `MainWindow.LoadConfig` (`JsonDocument`, one try/catch around everything) and written by `SaveConfig`, whole-file, with enums as strings.

**Root keys.** All 20 are read and written.

| Key | Default | Notes |
|---|---|---|
| `ActiveProviderId` | `mistral` | Unvalidated; an unknown id falls back to the first provider |
| `Providers` | — | Missing or empty → `CreateDefaults()` |
| `ContextBiasTerms` | `[]` | The shared vocabulary; blank entries are dropped |
| `IsSoundEnabled` | true | |
| `SelectedDevice` | 0 | The chosen mic's **position** in Windows' list. Positions shift when devices come and go, so it's only a tie-break between two mics of one name, and what a config from before 2026-10-12 has |
| `SelectedDeviceName` | `""` | The chosen mic's name as winmm lists it (cut at 31 characters), which is what it's found by. Empty in an older config: the first open then adopts the mic at `SelectedDevice` and saves, unless the config failed to load. Read only if it's a JSON string |
| `WarmMicEnabled` | true | "⚡ Instant start". Turning it OFF is buggy ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)) |
| `WarmMicIdleSeconds` | 180 | `Max(0)`; 0 = never release the mic |
| `PreRollMs` | 400 | Clamped 0–3000; takes effect the next time the device opens |
| `PostRollMs` | 80 | Clamped 0–1000 |
| `MinHoldMs` | 250 | Clamped 0–2000 |
| `SilenceThreshold` | 0.003 | Whole-take RMS under which a take *may* be silent: it's dropped only if `SpeechDetector` also finds no sustained speech. Clamped 0–0.5; 0 disables the gate |
| `ClipboardRestoreMs` | 1000 | How long after a paste the old clipboard is put back ([3.7](#37-delivery-textinjectorcs-mainwindowdeliverasync)). Clamped 250–10000; read only if it's a JSON number |
| `StreamUpload` | true | Read only if it's a JSON bool |
| `KeepAudio` | false | "🗄 Audio archive ▸ Keep all audio". Keeps every take's audio and text in `archive\` for good. Read only if it's a JSON bool |
| `CrispGpuBackend` | `auto` | Normalized to auto/cpu/vulkan/cuda/metal. The menu doesn't offer metal |
| `QuitOnClose` | false | |
| `LaunchAtStartup` | false | The registry value wins at startup |
| `HasSeenFirstRun` | false | |
| `MistralApiKey` | — | Legacy. Only seeds `mistral` when there are no providers |

**Provider fields** (`ApiProvider`: 29 settable fields, every one parsed in `LoadConfig` and copied in `CloneProvider`):

| Group | Fields |
|---|---|
| Identity and HTTP | `Id`, `Name`, `BaseUrl`, `ApiKey`, `TranscriptionEndpoint`, `AuthHeaderName` (blank = Bearer), `ModelFieldName` (blank = `model`), `TranscriptionModel`, `Language` (default `en`; `auto` = let the provider detect), `TranscriptionTemperature` (nullable), `SupportsTranscription` (**read, saved and shown, but used by nothing**) |
| Dispatch and bias | `TranscriberKind`, `BiasMechanism` (baked per preset; the dialog shows it read-only; only `HttpTranscriber` consults it), `ContextBiasMode` (legacy fallback), `HotwordsBoost` (Parakeet trie; null = off) |
| ElevenLabs | `ScribeKeytermsRaw` (newline-separated), `TagAudioEvents` (false), `NoVerbatim` (true) |
| Local CrispASR | `LocalServerPort`, `LocalModelGlob`, `LocalBackendHint`, `LocalGpuBackend` (blank = global), `LocalModelFolder` (blank = `cohere-gguf`), `LocalBeamSize` (null = greedy, the server's default), `LocalPuncModel`, `LocalTruecaseModel`, `LocalExtraParams` |
| Passthroughs | `DeepgramExtraParams`, `Reson8ExtraParams`, and `LocalExtraParams` above. **String values only**: numbers and bools are silently dropped, so quote them |

**Computed properties** (no setters): `ResolvedTranscriptionUrl`, `ResolvedModelField`, `ResolvedAuthHeaderName`, `UsesCustomAuthHeader`, `IsElevenLabs`, `ResolvedBiasMechanism`, `IsLocalProvider`, `IsLocalHttp`, `RequiresApiKey`.
- They are **serialized into config.json on every save and ignored on load.** It's noise. Editing them does nothing.
- `RequiresApiKey` is false only for CrispASR presets and localhost `Http` providers, so a keyless server elsewhere on the LAN is refused ("No API key!").
- An ElevenLabs host resolves a blank auth header to `xi-api-key`, a blank model field to `model_id`, and bias to keyterms.

**What `LoadConfig` does after parsing, silently:**
1. **Appends missing shipped presets**, taking their API key (and, for ElevenLabs, keyterms and switches) from a same-host sibling (`InheritFromSibling`).
2. **Repairs superseded shipped values** (`RepairSupersededDefault`; today the Granite glob).
3. **Refills blank fields on shipped presets**: `LocalModelGlob`, `LocalBackendHint`, `LocalGpuBackend`, `LocalModelFolder`, `LocalServerPort`, `LocalPuncModel`, `LocalTruecaseModel`, `BiasMechanism` and `HotwordsBoost` from `CreateDefaults()`. Clearing one of these doesn't stick. `LocalExtraParams` is not refilled.
4. **It does not save.** New presets live in memory until the next `SaveConfig`.

> ⚠ **A bad hand-edit can wipe the API keys.**
> - One wrong-typed value or syntax error stops the load partway, logged as `Config error: …`.
> - `HasSeenFirstRun` then reads as false, and the first-run check **saves**.
> - That overwrites `config.json` with the defaults, or with only the providers read before the error.
>
> Edit config.json only while WhisperInk is closed, back it up first, and match the existing JSON types.

**The settings dialog also rewrites values** on every provider shown in it that session (it opens on the active one):
- The language list has 13 codes and no `auto`, so saving turns `auto` or `nl,en` into `en`.
- It strips a trailing `/` from `BaseUrl` and `TranscriptionEndpoint`. Smallest.ai's endpoint needs that slash.
- Saving calls `DropAll()`, so every WhisperInk CrispASR server restarts on its next take.

## 3.3 Keyboard hook (`KeyboardHookService.cs`)

- **Installation and callbacks.** `SetWindowsHookEx(WH_KEYBOARD_LL)` is installed from `MainWindow_Loaded`, so **its callback runs on the UI thread**. The delegate is held in a field: if it's garbage-collected, the hook dies silently. The callback only decides and queues (`Dispatcher.BeginInvoke`), because Windows drops a hook that is too slow (`LowLevelHooksTimeout`).
- **The hotkey.** Left or right Ctrl held, then Space down, starts a take: the hook turns suppression on at once, captures `GetForegroundWindow()` and swallows the Space. Space first, then Ctrl, does nothing.
  - While a take is active, every physical Ctrl and Space event is swallowed.
  - The first key-up of either ends the take.
  - Suppression ends once both keys are up. All other keys pass through.
- **Self-injection filter.** WhisperInk's own modifier key-ups carry the marker `0x5AFE` (`TextInjector.SyntheticMarkerValue`) in extra-info, and the hook ignores them. The Ctrl+V it sends is deliberately *not* marked.
- **Watchdog.** A 30 s timer: if no key event has reached the hook for 30 s but `GetAsyncKeyState` says a key 0x08–0xFE was pressed since the last check, the hook is reinstalled and `[hook-watchdog]` logged. Two things cause that: a `LowLevelHooksTimeout` drop, or another app re-hooking ahead of us.
  - Mouse buttons are excluded; including them once caused 377 needless reinstalls in a session.
  - **Known false positive:** the sweep is skipped while the hook is seeing keys, so their "pressed since" bits survive and trip the first idle check afterwards. That reinstalls the hook after 30–60 s of quiet, which is harmless ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)).
- **Recording state.** `_recState` is 0 idle, 1 recording, 2 stopping, changed only by `Interlocked.CompareExchange`. A double start or double stop is structurally impossible.

## 3.4 Capture pipeline (`MicCapture.cs`)

Opening a device on the hotkey path used to cost three measured latencies, all fixed by never doing it:

| Symptom | Cause (measured on the desktop) | Fix |
|---|---|---|
| Lag on the beep | `SoundPlayer.PlaySync()` took 190–222 ms for a 30 ms tone | `UiSoundPlayer`: one persistent `WaveOutEvent`; enqueue takes 0.02–0.46 ms |
| First syllable clipped | Press to first audio callback took 131–159 ms | **Warm mic + pre-roll ring**: the recording starts with audio from *before* the press |
| Sluggish stop | `StopRecording()` + `Dispose()` took 112–134 ms | The device is never stopped per take; only the writer detaches |

- **Warm mic.** `WaveInEvent` (16 kHz mono 16-bit, 50 ms buffers) stays open, and every buffer goes into a `PreRollRing`.
  - `BeginCapture` creates the writer, seeds it with the newest `PreRollMs` (400) and flips `_capturing`, all under one lock (`_gate`). Measured at 2 ms.
  - The cost of staying warm is the Windows mic-in-use indicator. Hence the idle release after `WarmMicIdleSeconds` (180; 0 = never) and the 🎙 Microphone ▸ Instant start toggle.
- **Which device** (`MicSelection`, `MainWindow.ResolveMicDevice`; built 2026-10-12 after the dictation mic dropped off USB, [8.1](#81-running-the-app)). `MicCapture` asks which device to open every time it opens one.
  - The chosen mic is found by **name**: at its saved position if it's there, else anywhere in the list. The same mic on another USB port ("Microphone (2- VEC GN-USB)") is the same mic, and a name winmm cut at 31 characters matches the same name cut elsewhere.
  - **When it isn't connected**, the first device Windows lists stands in, so the dictation is still recorded, and the app says so: the Error tone, a balloon naming both devices, "⚠ Mic not connected" as the idle label, and the cues in [2.3](#23-outcomes-and-what-the-user-hears) at every take.
  - **The watch.** Every 3 s, off the UI thread, it lists the devices (about 0.3 ms for two). The chosen mic missing on three looks in a row, or back on two, changes the state: a warm device is reopened, a cold one only has its state changed. So the warning comes within about 10 s of the mic leaving, not at the next take, and a mic that is plugged back in is used again without re-picking. It never acts during a take.
  - **Logged on every open:** `[mic] opening [0] Microphone (2- VEC GN-USB)`, with `, standing in for …, which is not connected` when it's a stand-in.
  - **Not covered:** a chosen mic that is connected but delivers nothing (a hardware mute, a dead capsule). That still ends in "Too quiet?" ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)); the flat level bars are the only sign.
- **Input level (gain)** (`MicLevel`, 2026-11-08). 🎙 Microphone ▸ 🎚 Level sets the mic's own input volume, the same setting as Windows' Sound settings slider, through Core Audio (`IAudioEndpointVolume`). It takes effect at once, warm mic or not, and Windows keeps it per device, so WhisperInk saves nothing.
  - **Which device:** the device at `_selectedDeviceNumber`, which is the one being recorded from, except while the chosen mic is missing. That number keeps the missing mic's last position while the first device stands in, so the menu reads and sets whatever now sits at that position ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)). The winmm driver names the device's Core Audio endpoint (`DRV_QUERYFUNCTIONINSTANCEID`, which answered for both of the desktop's inputs on 2026-11-08); the name is the fallback, and an ambiguous one sets nothing.
  - **Cost on the UI thread**, where the menu is built and the hook runs: about 0.5 ms a read warm, 8 ms the first. Reading the endpoint's `FriendlyName` costs 58 ms on the VEC (it opens the property store), so the found-by-id path names it with winmm's name instead.
  - **What the levels looked like (2026-11-08, all 2,173 archived takes from 2026-09-23):** no exact-zero gaps, no repeated 50 ms buffers, no mic cut-outs or stalls in the logs; voice 30–40 dB over the room noise every day, with the same spectral balance. The level halved from 10-27 to 11-02 and came back on 11-03 (the Windows level going to 100 %, by the noise floor) with the same signal-to-noise. The one defect: loud bursts that distort (half-scale sample-to-sample steps, broadband: breath or plosives at the gooseneck, or very close speech), in 144 of 1,569 delivered speech takes, never with a peak under 0.3. Their transcripts didn't look worse. The fix for those is placement or a foam windscreen, or a lower level here; more gain can't come from anywhere, since 100 % is the top of the VEC's range.
- **When the mic is cold.** `WarmMic()` opens the device at startup, so it's cold only after the idle release, after a device error, or with Instant start off. `BeginCapture` then opens it on the spot (~130 ms) with **no pre-roll**, so the first syllable can be clipped. The log says `mic was cold`.
- **"Instant start" OFF doesn't hold.** With `WarmMicEnabled` off, the device still opens at the first take and the idle timer never runs, so it stays open for the session ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)).
- **A `PreRollMs` change** takes effect the next time the device opens.
- **`PreRollRing`** is a separate class so its wrap arithmetic can be tested without a mic. An off-by-one there wouldn't crash; it would silently mis-order the start of every take. A byte-exact check against a reference model (400 random trials × 40 writes) was run once during development, but **it isn't in the repo**. Adding it to the harness is on the backlog.
- **Post-roll.** `EndCapture(postRollMs)` waits up to 80 ms for the in-flight buffer, so fixing the start didn't clip the end.
- **The stream sink.** `BeginCapture(sink)` gets exactly the WAV's bytes, in order, under `_gate`: the pre-roll, then each buffer. A sink that throws is detached and logged, and the WAV never depends on it.
- **Mic failure.**
  - A device error mid-take sets `LastCaptureInterrupted` and raises `onCaptureLost` immediately: Error tone and "🎙 MIC LOST" while the user is still talking.
  - A device that silently stops delivering shows up as a capture ≥ 1 s shorter than the hold. Normally a capture is *longer*, by the pre-roll. The device is then reopened, because a stalled one never recovers and its frozen pre-roll would seed the next take.
- **The silence gate (`SpeechDetector.cs`).** A take is dropped as silent only when **both** of these hold:
  - its whole-take RMS is under `SilenceThreshold` (0.003). RMS, not peak: two silent-room captures peaked at 0.0123 and 0.0124 on a single fan or key transient, with RMS 0.00060 and 0.00124;
  - it has **no sustained speech**: no run of three 30 ms frames (90 ms) that are each at least 3× the take's own noise floor (its 5th-percentile frame) and at least 0.002 RMS. Steady noise never makes a run however loud it is, and a click is a single frame.

  **Why both.** On 2026-09-23 the RMS test alone dropped three takes of real, quiet speech (RMS 0.0017–0.0026, peaks 0.031–0.043), and they were lost. The 0.003 default had assumed speech averages 0.01–0.1 RMS. That evening the owner's accepted takes averaged 0.0032–0.030, most of them 0.003–0.007, on the VEC USB mic at 94% input level (+18.5 dB of a possible +22.5, so there's little gain left to add). An average also dilutes: a long hold with a short phrase in it averages down toward the noise.
  - **Calibration (2026-09-23)**, on nine recordings of the owner's voice (three takes from that evening and the six clinical clips):
    - found in all nine at full, half and quarter volume, and buried in 20 s of their own noise floor;
    - found in all nine trimmed to just the speech, as a cold-mic take looks (no pre-roll, released on the last word), at a whole-take RMS of 0.003, 0.0026, 0.002 and 0.0015;
    - found in 34 of 36 one-second windows cut from *inside* the speech. A 10th-percentile floor at 4× found 31, which is why it's the 5th at 3×;
    - no speech found in steady noise up to 0.0025 RMS, noise swelling ±50%, or clicks. These negative cases are synthetic (harness section 0f).
    
    A voice with no quiet moments at all can't be told from steady noise this way; real speech has gaps.
  - **The trade-off.** A hold with only a burst of 90 ms or more in it (a cough, a door) now reaches the provider. ElevenLabs bills it (at least 20 s with over 100 keyterms), and a local model could invent text for it. If that shows up in practice, require more speech (`SpeechMs`) before sending.
  - **A take judged silent is kept**, the newest 5, under ↻ Unsent → 🔇 Judged silent. A hold of 1.5 s or more gets the Warn tone instead of the quiet blip, since nobody holds the key that long by accident.
  - **Where the levels are logged:** `[diag] captured …ms, RMS …, peak …, floor …, speech …ms` for takes that pass; in the `[skip]`/`[error]` line for silent or zero-signal takes; not at all for taps.
  - It **fails open**: an unreadable WAV measures as full scale and never silent, so the gate never drops audio it couldn't measure.
  - It runs on the thread pool, not the UI thread.
- **"No text" is judged by the same test.** Empty text is benign only for a take the detector itself calls silent, which can only reach a provider with the gate disabled: the quiet-take cue, kept under Judged silent. Anything with sound in it (loud enough, or sustained speech however quiet) is a failure: Error, "No text!", take kept. Real sound went in and nothing came out, which is how a broken backend presents.
- **No lockout.** `_recState` stays at Stopping for the whole stop path. A `Task.Delay(1500)` that once ran inside it caused ~2 s dead-hotkey windows after mis-presses. Transient status now goes through `FlashStatus`, a Background-priority one-shot timer.

## 3.5 Reliability: never lose a dictation

This was ported from `praxeo/elevenlabs-web`, the clinical web app (`worker.js`: `handleTranscribeBatch`, `cleanTranscript`, `coverageShortfall`; `keyterms.js`). That repo and its Cloudflare worker are **read-only reference**, in production at work: read them, never change them for WhisperInk.

- **Deadlines scale with the take.** `TranscriptionDeadline.For(provider, seconds)` is passed as the `CancellationToken` to every `TranscribeAsync`.
  - Budgets: cloud gets 20 s + 20 s per minute of audio (capped at 15 min); local or loopback gets 180 s + 1× the audio (capped at 2 h).
  - The shared clients time out after `HttpBackstop` (2 h 10 min), so the token always governs.
  - The flat limits this replaced (15 s cloud, 120 s CrispASR, 120 s Soniox poll) were length limits in disguise.
  - When a deadline fires: `[error] … did not finish within its Ns deadline`, the Error tone, "Timed out — saved ↻", a balloon, and the take is kept.
  - **Two exceptions:** Google Chirp 3 ignores the token and keeps its own 30 s limit, and `HttpTranscriber` has no separate arm for a client timeout ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)). The other cloud transcribers separate "the take's deadline" from "the HTTP request timed out".
  - Measured basis, from ~100 takes: ElevenLabs ≈ 0.45 s + 1.13 s per minute of audio, before the connection work; warm Voxtral 4B ≈ 0.11 s per second of audio; the first local take pays 1.5–3 s of server start; a WAV is 1.8 MB per minute.
- **The journal** (`UnsentTakes.cs`).
  - For every take that passed the guards, `Begin` queues the WAV and JSON sidecar write to `%APPDATA%\.WhisperInk\unsent\` on the thread pool, before transcription starts. It doesn't wait for the write.
  - `Delivered` deletes them. `Keep` records `failed`, `incomplete` or `unchecked` (delivered, but the provider said the text needs checking) with a reason. The stop path's `catch` keeps an unresolved take.
  - At startup, `Recover()` turns anything still `pending` into `interrupted` (the app closed, crashed or rebooted mid-take) and prunes to 14 days / 50 takes. A balloon says how many are waiting.
  - Takes the silence gate drops are kept too, with status `quiet`: the newest 5 (`MaxQuietCount`), on their own allowance so they can never push a real failure out. They're listed under ↻ Unsent → 🔇 Judged silent and left out of the startup count. A retry of one that comes back empty stays there ("Nothing heard", Dismissed) instead of becoming a failure, and one whose retry fails also keeps its place.
  - The folder is deliberately not OneDrive-synced, because this is clinical audio.
- **The archive** (`UnsentTakes.ArchiveFolder`, set by `KeepAudio`; since 2026-09-28, at the owner's request, to compare models on real dictation later).
  - With it on, every place the journal would delete a take moves it to `%APPDATA%\.WhisperInk\archive\yyyy-MM\` instead (`Retire`): a delivered take, one a retry delivered, and one past the 14-day / 50-take retention, the judged-silent ones included.
  - The sidecar written beside the WAV carries `Text` (what was pasted, or copied by a retry), the provider that produced it, `Status` (`delivered`, or the status it had) and `Reason`. An `incomplete` take keeps its pasted text in its unsent sidecar too, so the text survives until it's archived.
  - The audio moves first, then the sidecar is written. If the move fails, the take stays in `unsent\` and `[archive] could not archive …` is logged: the archive never costs a take.
  - Taps and discarded takes never reach the journal, so they aren't archived. Nothing prunes the archive.
  - Like `unsent\`, it's under `%APPDATA%`, not OneDrive, and the support bundle leaves it out.
- **↻ Unsent dictations** (both menus) lists the newest 10 takes, each with:
  - *Retry with {active provider}*;
  - *Retry on {local model} (local fallback)*, for each local preset whose exe and GGUF are on disk;
  - *Show audio file*.
  
  A retry puts the text on the **clipboard** (the original window is long gone) and in History, then deletes the take. A fallback retry adds the Warn tone and a balloon naming the model, and its server is dropped afterwards. Retries go through the same `_recState` gate as dictation.
- **Incomplete transcripts** (`TranscriptCoverage.cs`; ElevenLabs only so far). It warns when the last transcribed word ends more than max(20 s, 25% of the take) before the last speech in the WAV, or when `audio_duration_secs` falls that far short.
  - "Speech" means 30 ms frames over 0.01 RMS, three in a row.
  - It is measured from the last *speech*, never from key-up, so holding the key after finishing can't warn.
  - Missing timing only ever means "no warning".
  - The text is still pasted, with Warn, "⚠ Check the end!", a balloon, and the take kept.
- **The previous session's log survives.** `debug.log` is moved to `debug.previous.log` at launch, or copied if the move fails. It used to be truncated, and the usual reaction to a failure — a restart — destroyed the evidence.
- **Crash logging.** `App.WriteCrash` logs `Exception.ToString()`, including inner exceptions for `UnobservedTaskException`. `RunSafe` logs the base exception's type and stack.

## 3.6 Cloud connections and the streamed upload

**One shared `HttpClient`** (`MainWindow.CreateCloudHttpClient`) serves every cloud transcriber except Google Chirp 3.

**The pool and keep-alive.**
- Idle connections are kept **9 minutes**; .NET's default is 1.
- Every socket gets TCP keep-alive: the first probe after 45 s idle, then every 5 s, with 3 misses allowed. So a NAT or firewall that silently drops an idle mapping can't turn the next request into a hang lasting until the deadline.
- Each new connection is logged: `[net] new connection to host:443 (N ms to connect)`.

**Pre-warm.** `PrewarmConnection` sends a fire-and-forget `HEAD` to the provider host's root at key-press, capped at 5 s and logged as `[net] pre-warmed host (status) in N ms`. It's skipped for local servers, Chirp 3 and streamed takes.

**The streamed upload** (`StreamedTranscription.cs`) is ElevenLabs only, controlled by `StreamUpload` (default true).

1. At the press, `BeginStreamedTake` opens the ordinary request: the same fields, from `HttpTranscriber.BuildFields`.
2. The audio part is a queue-backed stream, sent **chunked** as raw PCM with `file_format=pcm_s16le_16`. With no WAV header, the length needn't be known up front.
3. `MicCapture` feeds it the same bytes it writes to the WAV.
4. At release `FinishAsync` ends the body and waits for the transcript under the take's deadline.

Safety rules:
- **Byte-exact or nothing.** The result is used only if the stream carried exactly the WAV's PCM bytes (`PcmLength`). That's checked *before* ending the body, so a short stream is cancelled rather than transcribed.
- **Fallback.** Any failure other than the deadline sends the WAV the ordinary way, under the same deadline. That includes an HTTP error, a transport error, a missing text field, or the provider or transcriber changing mid-hold. The WAV is journaled first, as always.
- **Discarded takes cost nothing.** A tap or silent take disposes the stream, which cancels it mid-body, so the service never gets a complete request. Measured on 2026-09-23 against the account's usage counter: +64 for one normal request, +0 for three cancelled streams.
- **Threading.** The send runs in `Task.Run`, because HttpClient's first request can block on proxy auto-detection, which on the press path would eat audio past the pre-roll. The capture thread only copies and queues.
- **Cap.** Past 5 minutes of audio, streaming is abandoned for the ordinary upload. 104 s was the longest take tested.
- **Logging.** `[stream] … upload opened at the key-press`, `… N bytes streamed …`, `… sending the take as a file instead (reason)`, `… upload cancelled`. The timing line reads `took Nms after release (streamed)`.

**Measured on 2026-09-23** (`_scratch\scribe-latency`, JFK plus a TTS clip). ElevenLabs sits behind Google's front end, with an edge ping of 8–11 ms, and is served from `us-central1`. The desktop uploads at ~2.5 MB/s.

| What | Result |
|---|---|
| Warm connection, 1–7 s take | ~340–400 ms. Length adds almost exactly its upload time |
| Fresh connection | +166 ms median (4 s take) |
| .NET's 1-minute pool | Dropped after every gap over 60 s: 9 of 14 real takes that evening went out cold (446–1,117 ms vs 341–383 ms warm) |
| Pre-warm at press | Recovers ~90 of the 166 ms; the rest is TCP slow start |
| Idle connection kept | Reused after 75 s (3/3), 5 min and 9 min |
| `scribe_v2_medical` vs `scribe_v2` | 88–129 ms faster |
| 249 keyterms vs none | ~0 ms at 4 s, +110–140 ms at 11–34 s |
| `file_format=pcm_s16le_16` alone | No gain (+16 to +42 ms), despite the docs |
| Streamed vs pre-warm + POST, Medical | 4 s: 240 vs 323 ms after a pause, 246 vs 307 warm. 11 s: 307 vs 402 and 309 vs 393 (medians of 5). No fallbacks |
| Real streamed takes that evening | 804 ms (first after restart), then 280–523 ms. Server variance of ±150 ms swamps small samples |

## 3.7 Delivery (`TextInjector.cs`, `MainWindow.DeliverAsync`)

- **The verified target.** `DeliverAsync` calls `SetForegroundWindow` if needed, then waits up to 10×15 ms for the take's own window to be in front, and only then pastes. Otherwise the text goes to the clipboard, with a `[warn] not pasted …` line that logs window handles only.
- **The paste.** Clipboard set, a synthetic Ctrl+V, and a leading space to avoid fusing words. The prior clipboard is cloned and restored `ClipboardRestoreMs` (1 s) later. Chained takes reuse the pending saved copy, so the user's original clipboard survives rapid dictation.
  - **Why 1 s.** The target app reads the clipboard whenever it gets round to handling the Ctrl+V, and one that reads it *after* the restore pastes the user's old clipboard instead of the dictation. A busy window (Electron mid-render, an EHR over Citrix) can take longer than the 250 ms used until 2026-09-23. Suspected, not proven: that evening, log excerpts the owner had copied arrived in a Claude chat in place of dictations.
  - **Never clobber a newer copy.** The restore is skipped if anything else has written the clipboard since our own write (`GetClipboardSequenceNumber` moved), logged as `Paste: the clipboard changed after the paste — not restored`. A chained paste reuses the pending saved copy only if nothing was copied in between; otherwise it saves the newer copy. A restore overtaken by a newer paste stands down.
  - **Watch for:** that "not restored" line on *every* paste. It would mean something (a clipboard manager, Citrix or RDP redirection) writes the clipboard after each paste, leaving the dictation on it instead of the user's copy. Unverified either way as of 2026-09-23.
- **`CopyToClipboard`** puts the text alone on the clipboard, with no paste and no restore. It cancels any pending restore, which would otherwise overwrite it. Used for undeliverable takes and retries.
- **`ReleaseAllModifierKeys`** runs at press and in the stop path's `finally`. The hook swallows the physical key-up, so without it Ctrl stays down.

## 3.8 UI: menus, health, history, bundle

**The bar.**
- 220×38, borderless, Topmost, not in the taskbar. Placed at the bottom-right of the work area; draggable, but the position isn't saved.
- **Idle:** a health dot plus the provider name, or "⚠ Mic not connected" while the chosen mic is missing (the tooltip names it and the input standing in).
- **Recording:** a red border, "🎙 REC", and ten level bars showing the **microphone's real level** (since 2026-10-12; until then they were a random animation, which danced just the same over an input that was recording nothing).
  - `MicCapture.TakeLevel()` gives the RMS of the take's loudest 50 ms buffer since the last read. Every 80 ms the bars move one place left and the newest, on the right, shows that level, so they cover the last 0.8 s.
  - The scale is decibels (`SpeechDetector.MeterFraction`): −80 dB (0.0001 RMS) is an empty bar and −20 dB (0.1) a full one. A live mic's own noise (0.0003–0.0012) shows as low bars, quiet speech about half height, normal speech most of it.
  - **Flat bars while you talk mean nothing is reaching WhisperInk**: a muted or dead input, or the wrong device ([8.1](#81-running-the-app)).
- **Status flash:** transient text (`FlashStatus`, Background priority; it never overwrites "🎙 REC").
- **Setup banner row:** grows the bar to 68 px.
- Closing the bar **hides it to the tray**, and the keyboard hook stays live. Only ❌ Quit exits (or closing, when `QuitOnClose` is set).
- **One copy at a time** (`SingleInstance`, claimed first thing in `App.OnStartup`, per Windows session).
  - A later copy knocks and closes itself, without opening a window, touching `debug.log` or installing a hook. It waits up to 3 s first, in case the running copy is on its way out, so a restart never ends with no app.
  - The running copy then shows its bar **without taking the focus**, since the next take's target is whichever window has it, flashes "Already running" and logs a `[startup]` line.
  - If the guard itself fails, the app runs without it and logs why: a broken guard must not cost a dictation.
  - Builds from before it (`-step0`, `-step1`) don't have it, so they can still start alongside.

**The menu.** One `MenuNode` tree built by `BuildAppMenu()` and rebuilt on every open. The tray (WinForms) and the bar's right-click menu (WPF) render the same tree.

| Item | Surface | What it does |
|---|---|---|
| Header "{dot} Active provider: {name}", tooltip = health summary | Tray only | Disabled; information only |
| Show Window | Tray only | Shows and restores the bar. Tray left-click and double-click do the same |
| 🔌 Provider: {name} ▸ one item per provider | Both | `SwitchProvider`: drops the old transcriber, saves, re-probes health |
| 🔌 Provider ▸ *New in the model folder:* ➕ {name} ({size}) | Both | One per `.gguf` in `cohere-gguf` that no provider loads and that is speech-to-text, from `LocalModelScanner`'s last scan (the menu never opens a model file; each open asks for a rescan). A click adds a `local-…` provider for that exact file ([6.1](#61-add-a-provider)), switches to it and loads it at once (`WarmUpAsync`, on the thread pool): a balloon when it's ready; Error tone, balloon and a switch back to the previous provider if it won't load. ⏳ = still being copied; ⚠ = unreadable, the tooltip says why |
| 🔌 Provider ▸ 📂 Open model folder | Both | Tooltip: copy a `.gguf` in and it's listed above |
| 🔌 Provider ▸ ⚙ Configure Providers... | Both | Settings dialog; on save, `DropAll()` and save |
| 🎙 Microphone ▸ one item per device | Both | Re-listed on every open; selecting one saves its name and position and reopens the mic. The tick is on the chosen mic, found by name. While that one isn't connected: a disabled "⚠ {name}: not connected" line on top, no tick, and "(in use meanwhile)" on the input standing in; picking any device makes it the chosen one |
| 🎙 Microphone ▸ 🎚 Level: {n}% ▸ 100% … 40% / Windows sound settings… | Both | The input level of the mic being recorded from (while the chosen mic is missing, of whatever sits at its old position: [3.4](#34-capture-pipeline-miccapturecs)), read on every open; a pick sets Windows' own setting (`MicLevel`), logs it and flashes "🎚 Mic n%"; Error tone and "⚠ Level not set" if Windows refuses. "🔇 Muted in Windows: unmute" on top when it is. Disabled "Level: not available" when Windows reports no level |
| 🎙 Microphone ▸ ⚡ Instant start | Both | Toggles the warm mic |
| 🔊 / 🔇 Sound | Both | Mutes the tones |
| 🎯 Context Bias Terms | Both | Modal editor for the shared list |
| 📋 History | Both | The history window: HH:mm times only, Copy and Delete per row, no search |
| ↻ Unsent dictations (N) ▸ | Both | The newest 10 takes, each with Retry with {active}, Retry on {local} (local fallback) and Show audio file; then an overflow line, 🔇 Judged silent (M) ▸ with the same actions for the takes the silence gate dropped (not counted in N), and 📂 Open unsent folder |
| 🗄 Audio archive ▸ Keep all audio ✓ / 📂 Open archive folder | Both | `SetKeepAudio`: saves `KeepAudio` and points the journal at `archive\` (or away from it) at once. Turning it off leaves the archive as it is |
| 🖥 Local GPU backend ▸ Auto / Vulkan / CUDA / CPU | Both | Tooltip = the GPU probe. A change runs `DropAll()` |
| 📂 Open config folder / Open debug log / Open model folder | Both | "Model folder" is always `cohere-gguf`, even if a preset sets `LocalModelFolder` |
| Copy support bundle | Both | See below |
| Diagnose active provider | Both | A modal report: exe and model found or missing, a port check, and a DLL list that still checks the pre-consolidation names `cohere.dll` and `parakeet.dll` |
| About… / View README | Both | |
| Quit on close ✓ / Launch at Windows start ✓ | Both | Toggles |
| ⬇ Hide to tray | Bar only | |
| ❌ Quit | Both | Exits for real |

**Health** (`HealthProbe`):
- **When:** at start, every 60 s, on a provider switch and on a settings save.
- **Local CrispASR:** "Missing: …" if the exe or model is absent. If the port isn't listening, that's still OK ("not yet spawned"). If it is, `GET /health`.
- **Localhost Http provider:** `GET /health`.
- **Cloud:** only checks that a key is present. There's no network call, so a wrong key shows green.
- **Where the result shows:** the dot (🟢 / 🔴 / 🟡), its tooltip, the tray tooltip (63 characters), the tray header, and a banner on failure ("Setup needed: … — click to fix", which opens the model folder or the settings).
- **Port choice:** HealthProbe takes the port from `BaseUrl` first, while the spawner takes it from `LocalServerPort` first. They agree for every shipped preset.

**History** (`HistoryService`):
- `history.json`, newest first, capped at 100, rewritten on every change.
- No age limit and no encryption.
- Every delivery is added, including clipboard-only ones and successful retries.

**Support bundle** (`SupportBundle`):
- **Where:** `Desktop\WhisperInk-support-<stamp>.zip`, which is OneDrive-synced, also placed on the clipboard as a file.
- **Contains:**
  - `about.txt`: versions, providers (base URL, whether a key is set, model), and a listing of `cohere-gguf`;
  - the last 500 lines of `debug.log` and `debug.previous.log`;
  - `config.json` with `ApiKey` and `MistralApiKey` redacted.
- **It carries transcript text** (the log tails) and the unredacted vocabulary.
- **If config.json doesn't parse, it's included raw, keys and all.**

**Startup** (`App.OnStartup` claims the one-copy guard, then `MainWindow_Loaded`), in order:
1. Rotate `debug.log`, and start listening for another copy's knock.
2. Place the bar.
3. Install the hook and its watchdog.
4. `LoadConfig`. On a first launch this can show a modal message.
5. Create the sound player, then open the mic (warm).
6. Create the take journal, the transcriber factory, and the model-folder scanner (its first scan runs on the thread pool).
7. Tray, health probe, GPU probe, local-model banner.
8. Sync `LaunchAtStartup` from the registry.
9. First-run balloon.
10. Unsent-take recovery and its balloon.

## 3.9 Logging

`debug.log` lines are `[HH:mm:ss.fff] message`; each session starts with `=== WhisperInk started yyyy-MM-dd HH:mm:ss ===`. `Log()` is static, appends without a lock, and swallows its own errors.

| Prefix | Meaning | Example |
|---|---|---|
| `[diag]` | Pipeline tracing | `[diag] captured 6950ms, RMS 0.00856, peak 0.1051, floor 0.00031, speech 5130ms` |
| `[error]` | A loud failure: a deadline, no text for real sound, a mic failure, or a model added from the menu that won't load. **A failed request logs none**; its evidence is the transcriber's `HTTP` or error line, then `[unsent] kept … (<reason>)`. Mic failures are never journaled | `[error] … did not finish within its 21s deadline …` |
| `[warn]` | Delivered, but check it | `[warn] not pasted: the window … (0x…) is not in front …` |
| `[skip]` | A deliberate discard | `[skip] held 180ms < 250ms — discarded`, `[skip] 2450ms of audio, RMS 0.00043 < 0.00300 and no sustained speech (…) — nothing said, no transcription; kept under ↻ Unsent → Judged silent` |
| `[net]` | Cloud connections | `[net] new connection to api.elevenlabs.io:443 (20 ms to connect)`, `[net] pre-warmed … (404) in 45 ms` |
| `[stream]` | The streamed upload | `[stream] elevenlabs-medical: 110400 bytes streamed (3.5 s); waiting for the transcript` |
| `[mic]` | The capture device: which one is opened, every time; released; lost; back; and its input level | `[mic] opening [0] Microphone (2- VEC GN-USB)`, `[mic] released after 180s idle`, `[mic] Microphone (2- VEC GN-USB) is connected again`, `[mic] input level set to 100% (+22.5 dB) on Microphone (2- VEC GN-USB)` |
| `[unsent]`, `[retry]` | The journal and retries | `[unsent] kept take-… (1.0s, …) for a retry: …` |
| `[archive]` | Takes moved to the archive, and the toggle | `[archive] take-… (3.5s, delivered) → …\archive\2026-09`, `[archive] could not archive take-…: … — left in …\unsent` |
| `[models]` | The model folder and models added from it. Files already there at startup are only mentioned if something is wrong with them | `[models] new model file: orukeet-q4_k.gguf · 384 MB · Parakeet (parakeet)`, `[models] added provider local-orukeet-q4_k on port 8200: …`, `[models] local-orukeet-q4_k loaded in 2100 ms` |
| `[keyterms]`, `[scribe]` | The ElevenLabs request | `[keyterms] sending 249 terms`, `[scribe] last word ends at 10.5 s; decoded 11.0 s of audio` |
| `[hook-watchdog]` | Hook reinstalled | Some after quiet periods are false positives ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)) |
| `[startup]` | The one-copy guard | `[startup] another copy was started; it closed itself and this one keeps running` |
| `[unhandled]` | A fault caught by `RunSafe`, with its stack | |
| `[sound]`, `[deepgram]`, `[soniox]`, `[modulate]`, `[smallest]`, `[reson8]`, `[chirp3]`, `[omi]`, `[zoom]` | Subsystem and provider notes | `[zoom] HTTP 400: [UNSUPPORTED_LANGUAGE] …` |
| `[<providerId>] HTTP <code>: <first 500 chars>` | **Every** Http-kind response, **including 200s, which carry the transcript** | |
| `CrispAsr(<id>): …` | Local-server lifecycle and failures, with the last 20 output lines. `healthy on port N (backend X)` names the backend crispasr chose | `CrispAsr(parakeet-local): healthy on port 8103 (backend parakeet)` |
| `<Name> took Nms[ after release (streamed)] on Mms audio = RTFx … -- result: <first 200 chars>` | Per-take timing, **with the transcript's start** | |
| `Batch pipeline: capture=… transcribe=… paste=… TOTAL=…` | The end-to-end split | |
| `Active provider: <name> → STT=<url> (auth=…, modelField=…)` | At start and on switch. Check the auth scheme here | |
| `!!! <source> !!!` | Crash handlers (App.xaml.cs) | |

Transcripts in the log are a known privacy gap: the support bundle ships them. Log **window handles, never titles**; titles can carry patient names.

## 3.10 Dispatch and the transcriber contract

- **`TranscribeTakeAsync(provider, wav, audioMs, streamed)`** is the single entry point, for both live takes and retries.
  1. It gets `_transcribers.GetOrCreate(provider)`, the cached instance, then `IsReady`.
  2. It builds the deadline token (`TranscriptionDeadline.For`) and calls `TranscribeAsync(wav, _contextBiasTerms, ct)`, or, for a streamed take, `FinishAsync` with a fallback to `TranscribeAsync`.
  3. It reads `ITranscriptCoverage` from the same instance.
- **`TranscriberFactory`** caches one instance per provider id.
  - `Drop(id)` on a provider switch, so ~2 GB of local model doesn't stay resident.
  - `DropAll()` after the settings dialog or a GPU-backend change.
  - A cached instance keeps its resolved state: a CrispASR transcriber resolves its GGUF once, so a model added after a failed take isn't seen until the transcriber is recreated.
- **The contract for a transcriber:**
  - Return the text, `""` for genuinely nothing, or `null` for a failure.
  - Honour `ct` on every request.
  - Never throw for ordinary failures; log them.
  - Take string fields before the file part for multipart.
  - Six cloud transcribers (Soniox, Deepgram, Chirp 3, Modulate, Smallest, Reson8) turn an empty transcript into `null`, which MainWindow reports as a failed request ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)).
- **Optional interfaces**, read from the same instance right after the call (takes are serialized, so "the last call" is the take in hand):
  - `ITranscriptCoverage`: word timing, for the incomplete-transcript check. ElevenLabs only.
  - `ITranscriptWarning`: `LastWarning`, the provider's own word that the text needs checking, completing "{provider name} …". Omi, for a dropped term list, and Zoom, for text that came from its own silence detection. `TranscribeTakeAsync` ignores it for a streamed take, whose text didn't come from `TranscribeAsync`. A take with one is delivered with the Warn cue and kept as `unchecked`.
- **`TranscriptGuard`** (2026-09-28), run in `TranscribeTakeAsync` on every text the shared list could have reached, streamed or not, live or retry. It answers "is this transcript the bias list?" from the text alone: a run of **four or more list terms directly adjacent and in the list's own order** (a term or two may be missing), which real speech doesn't produce. A note that merely names list terms ("denies hematemesis, melena, or hematochezia") has words between them and the wrong order, so it never trips. A run covering 60 % or more of the text is a `ListRecital`: not pasted, the take kept as failed, "List only! Saved ↻" (the Qwen3-with-list answer to a cough: all three non-speech takes of the read-aloud set). A shorter run inside other text is `ListInText`: delivered with the Warn cue, like a provider warning. It fails open (a list under four terms, empty text, no list) and never edits a transcript. Measured on 6,242 outputs from every system and both corpora, plus the owner's 270 real dictations: it flags exactly the three Qwen3 recitals and nothing else (`dotnet run -- guard-csv <csv>...` in the harness reruns that). It does **not** catch the short made-up words other local models write for non-speech ("thank you", "Mhm"), which look like ordinary dictation ([10.3](#103-backlog)).

---

# Part 4 — Providers

## 4.1 Catalog

The shipped presets (`ApiProvider.CreateDefaults()`). "Status" is the desktop as of 2026-09-23. Keys live in each machine's `config.json`, never in the repo.

| Id | Kind | What it is | Status and verdict |
|---|---|---|---|
| `elevenlabs-medical` | `Http` | Scribe v2 **Medical** (`scribe_v2_medical`), keyterms, streamed upload | The everyday provider until 2026-12-06. **Set aside by the owner on 2026-12-07** ([9.2](#92-decided-against-dont-re-propose-without-new-evidence)): the weakest ElevenLabs model on the owner's short takes. 6/6 on the clinical clips without keyterms. Tends to drop final periods |
| `elevenlabs` | `Http` | Scribe v2 (`scribe_v2`), keyterms, streamed upload | The default until 2026-09-23. The fallback if Medical's punctuation bothers. **On the desktop it's Scribe v3 (`scribe_v3`) since 2026-12-06** (the owner's settings-dialog edit; the shipped preset is still v2), and active: within a few words of v2 on both corpora, but it writes *Hematochezia* for a one-word *Hemoptysis* with the list ([4.4](#44-elevenlabs-scribe-v2-scribe-v2-medical)) |
| `deepgram-medical` | `Deepgram` | Nova-3 Medical, keyterm prompting | Key set. Strongest *unbiased* clinical model in the June tests, and the only one that got `ureterolithiasis` natively |
| `deepgram` | `Deepgram` | Nova-3 general | Key set |
| `soniox` | `Soniox` | `stt-async-v6` (async job; v5 until 2026-12-06), `context.terms`, strict English and a medical `context.general` | Key set, auth-verified 2026-06-12. Batch only. v6 on the real takes: 3.4 % with the list, like v5, at 1.1 s a take against 2.0 s, and it no longer hears "bloody stool" as "body stool" ([4.6](#46-soniox)) |
| `google-chirp3` | `GoogleChirp3` | Chirp 3 (STT v2), `phraseSets` | Configured with a service-account JSON, verified working |
| `modulate`, `modulate-english-fast`, `modulate-multilingual-fast` | `Modulate` | Velma 2 batch; the model is the endpoint path | Key set. **Rejected 2026-08-29**: a 6× latency variance spike, 0/5 first-word capitalization, and English Fast discards bias terms |
| `smallest-pulse-pro`, `smallest-pulse` | `Smallest` | Waves Pulse Pro (English) and Pulse (multilingual) | Key set. **No biasing surface at all.** Pulse Pro wrote *hematemesis* for *hematochezia* — avoid for clinical work |
| `reson8` | `Reson8` | Prerecorded, `phrases` biasing, `custom_model_id` | Key set. **Live-tested 2026-08-29**: fixed 3/3 hard terms with a 3-term list, but the full 17-term list turned one *hematochezia* into *hematemesis*. Warm latency 686–926 ms. Keep its list tight |
| `omi-medical` | `Omi` | Omi Health `omi-medical-1`: medical ASR, `vocabulary` biasing, $0.29/audio-hour batch | Added and key set 2026-09-28. On the six scripted clips **not for charting**: 5/6 with the list but a broken control, *haematemesis* without it, and the list silently dropped on a 111 s take. On 16 real takes with the list it scored 2.4 % WER, second only to ElevenLabs, so a candidate second opinion for takes under a minute ([4.13](#413-omi-health)) |
| `omi-medical-edge` | `Omi` | Omi Health `omi-medical-edge-1`: the open Omi Med STT v1 weights, hosted. English only, no biasing, $0.10/audio-hour | Added with `omi-medical`. 3/6 clips: the hard terms missed as Parakeet v3 misses them. Slow (0.7–2.1 s a clip) on the scripted clips. On 16 real takes 7.5 % WER and 6/16 clean: not competitive |
| `zoom-scribe` | `ZoomScribe` | Zoom AI Services Scribe **Pro** (`zoom-scribe-en-pro`), Fast mode, multipart upload with a JSON `config`, `vocabulary.phrases` (≤100), `en-US`. 35¢/audio-hour | Added and measured 2026-10-30 ([4.14](#414-zoom-scribe)). 6/6 clips with or without the list (the standard model deleted *rectum* and wrote "ureterocolic", so Pro ships). ~1 s a clip. 3.4 % on the 16 real takes (Soniox's level) and 2.5 % on the read-aloud set, second only to ElevenLabs. Writes *dysphagia* for *dysphasia* and "alias" for *ileus*. A second opinion, not a primary |
| `mistral` | `Http` | Voxtral Mini Transcribe 2 (`voxtral-mini-2602`, pinned), `language=en` + segment timestamps, `context_bias` (≤100, no spaces) | Key set and measured 2026-09-29 ([4.11](#411-mistral-openai-cohere-cloud)). 6/6 clips; 5.2 % on the read-aloud set, fourth of the cloud providers; writes *dysphagia* for *dysphasia*, "nepinephrine" for *epinephrine*. Second opinion, not a primary. Keeps API audio 30 days unless zero retention is granted |
| `openai` | `Http` | `whisper-1`, prompt glossary | No key on the desktop |
| `cohere-api` | `Http` | Cohere Transcribe v2 cloud, temp 0.1, **no biasing field** | No key on the desktop |
| `qwen3-asr-1.7b-local` | Local, port 8112 | Qwen3-ASR 1.7B (any `qwen3-asr-1.7b-*.gguf`; the desktop's config names the q8_0 since 2026-12-13) | **Best local preset.** Biasing works: 3/3 hard terms, controls untouched. In 60 s pieces since 2026-09-24: in 30 s pieces a long take could end with the whole bias list recited ([4.3](#43-context-biasing)) |
| `parakeet-rnnt-local` | Local, 8109 | Parakeet RNNT 1.1b q4_k + FireRedPunc (`fullstop`) | Gets *hematochezia* natively. The best CPU option (laptop) |
| `parakeet-local` | Local, 8103 | Parakeet TDT 0.6b v3 q4_k | Weak on the hard terms even with a boost. Every CrispASR before v0.8.38 scaled its encoder input 32× by mistake, since its GGUF predates the `parakeet.xscaling` key; v0.8.38 fixed that (`e82b8bbf`), which moved a few words and left the hard terms missed (2026-09-28) |
| `cohere-local-q6k` | Local, 8105 | Cohere Transcribe Q6_K | Misses both hard terms. Biasing is a no-op |
| `cohere-gguf-server` | Local, 8766 | Cohere, pinned to CPU | CPU fallback. Its glob `cohere-transcribe-*.gguf` is loose ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)) |
| `voxtral4b-local` | Local, 8108 | Voxtral Mini 4B Realtime | Biasing is a no-op. On the clinical clips (09-24): 0/3 hard terms, 520–850 ms a clip. Nothing to recommend it |
| `voxtral-local` | Local, 8106 | Voxtral Mini 3B | GGUF on the desktop since 2026-09-24. Knows *hematochezia* without a list and uses the rest of a take (all six right in a 32 s take, no list). **Works with the full list since CrispASR v0.8.38** (2026-09-28): before it, "epigastric" turned every take into a page of `<unk>` ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)). With the list: 5 of 6 clips, *ureterolithiasis* missed alone but right inside longer takes. Still behind Qwen3 on short takes ([4.3](#43-context-biasing)) |
| `granite-local` | Local, 8107 | Granite Speech 4.1 2B | Biasing is real but **not chart-safe** (rewrote a correct term; still so on v0.8.38, whose prompt fix changed its words, 2026-09-28). All-lowercase output |

GGUFs on the desktop, in `cohere-gguf\`:
- cohere-transcribe q6_k;
- granite-speech-4.1-2b q4_k and 2b-plus q4_k (no shipped preset uses plus; the owner added it with ➕ on 2026-09-24 as `local-granite-speech-4.1-2b-plus-q4_k`, port 8201. Unlike the plain 2B it writes cased, punctuated text, but with the bias list it wrote *hematemesis* for *hematochezia* on 09-23, [4.3](#43-context-biasing));
- parakeet-rnnt-1.1b q4_k and parakeet-tdt-0.6b-v3 q4_k;
- qwen3-asr-1.7b q4_k, and q8_0 (cstr's, 2.5 GB, moved in from `staging-models\` on 2026-12-13; the one `qwen3-asr-1.7b-local` loads on the desktop, so ➕ offers the q4_k);
- voxtral-mini-4b-realtime q4_k;
- voxtral-mini-3b-2507 q4_k (downloaded 2026-09-24 with `get-model.ps1`, 2.5 GB, from `cstr/voxtral-mini-3b-2507-GGUF`; Apache-2.0). The shipped `voxtral-local`'s glob matches it, so it isn't offered under ➕. How it did: [4.3](#43-context-biasing);
- gemma4-e2b-it q8_0 (a general model; crispasr runs it as `gemma4-e2b`, so it's offered under ➕ too). **Not for dictation**: on the clips it invented six sentences of history after one of them and ignored the list ([4.3](#43-context-biasing));
- orukeet q4_k (downloaded 2026-09-24 with `get-model.ps1`, 402 MB, from `cstr/orukeet-GGUF`; a Parakeet TDT 0.6b v3 fine-tune, CC-BY-SA-4.0). The owner added it with ➕ as `local-orukeet-q4_k`, port 8200. On the clinical clips it's no better than its base on the hard terms and breaks a control ([4.3](#43-context-biasing));
- vibevoice-asr q8_0 (downloaded 2026-09-28 with `get-model.ps1`, 9.4 GB, from `cstr/vibevoice-asr-GGUF`; Microsoft, MIT). **Removed the same day** at the owner's request, both the file (to the Recycle Bin) and the `local-vibevoice-asr-q8_0` provider the owner had added with ➕. It's **not for push-to-talk**: it turns short takes into "[Unintelligible Speech]", "[Music]" or invented sentences. It takes the list only as `--context` at server start, which a ➕ provider doesn't pass ([4.3](#43-context-biasing));
- canary-qwen-2.5b q8_0 (downloaded 2026-09-28 with `get-model.ps1`, 4.4 GB, from `cstr/canary-qwen-2.5b-GGUF`; NVIDIA, CC-BY-4.0; the only size NVIDIA released). Offered under ➕. Worse than Qwen3 with the list on the clips, and it can't take the list at all ([4.3](#43-context-biasing));
- parakeet-ultra q4_k (downloaded 2026-09-24, 402 MB, from `cstr/parakeet-ultra-GGUF`; moondream's post-trained v3, CC-BY-4.0, better than v3 on every general benchmark its card lists). Offered under ➕. On the clinical clips it matches its base exactly: no gain on the hard terms, no harm to the controls.

**Parakeet Redux** (`cstr/parakeet-redux-GGUF`, moondream's ternary v3) wasn't downloaded. Its point is a 178 MB model with fast ternary kernels in moondream's own runtime, but CrispASR's converter unpacks it into ordinary weights (the same 384 MB Q4_K as Ultra) and runs it on the same Parakeet engine, so none of that carries over. What's left is its accuracy, which its card puts below the original v3 in English (6.55 vs 6.26 WER) and in noise (9.04 vs 6.72).

**Providers added from the model folder** have ids `local-<file name>` and ports from 8200 ([6.1](#61-add-a-provider)). They live in that machine's `config.json` only, not in `CreateDefaults()`, so they never appear on another machine and the default-merge never re-adds one you delete.

## 4.2 Which provider for what

- **Everyday clinical dictation:** Scribe v3, the desktop's `elevenlabs` entry since 2026-12-06. The shipped preset is still Scribe v2, so on another machine set its model to `scribe_v3` in ⚙ Configure Providers. It's tied best on the owner's real short takes, within noise of the best on long dictation (1.2 % on the read-aloud set), and streams in about 210–310 ms ([4.4](#44-elevenlabs-scribe-v2-scribe-v2-medical)). Scribe v2 Medical, the pick before it, was set aside on 2026-12-07 ([9.2](#92-decided-against-dont-re-propose-without-new-evidence)).
  - Watch items: a single unusual word that isn't on the list can come back as a different word ("So you are" for *cellulitis*), and with the list it wrote *Hematochezia* for a one-word *Hemoptysis*.
- **Single utterances and short phrases** (half the owner's takes; [4.3](#43-context-biasing), measured 2026-12-06 and 12-07 on about 2,000 real takes): Scribe v3 or Zoom.
  - On clinical short takes, Scribe v3, Zoom, Chirp and Soniox are within noise of each other.
  - On everything else Chirp and Soniox fall well behind (81–84 % against 92–93 %).
  - Soniox holds up best on a clinical word that isn't on the list, but it's slow (about 2 s a take against 0.3 s).
  - Scribe v2 Medical is behind on single words.
- **Second opinion or fallback:**
  - `deepgram-medical`, the strongest unbiased clinical model in June's tests;
  - `elevenlabs` (Scribe v2), for more consistent sentence punctuation;
  - `mistral`, cheap ($0.003/min) and good on long takes, but it writes *dysphagia* for *dysphasia* and "nepinephrine" for *epinephrine*, and keeps audio 30 days without zero retention ([4.11](#411-mistral-openai-cohere-cloud));
  - `zoom-scribe` (Zoom Scribe Pro), the best non-ElevenLabs result on the read-aloud set (2.5 %) and 3.4 % on real takes, at ~1 s a take; it also writes *dysphagia* for *dysphasia* ([4.14](#414-zoom-scribe)).
- **Offline or local:**
  - with a GPU, `qwen3-asr-1.7b-local`: ~160–290 ms a clip warm on CUDA, and the only local preset whose biasing is both real and safe;
  - on CPU, `parakeet-rnnt-local`;
  - `voxtral-local` (Voxtral Mini 3B) is the best local model without a list and on longer takes, and works with the list since CrispASR v0.8.38 (2026-09-28). On the short clips it still trails Qwen3 with the list: it misses *ureterolithiasis* ([4.3](#43-context-biasing)). Try it on real takes before preferring it.
- **Don't use for clinical text:**
  - Orukeet (`local-orukeet-q4_k`, added from the model folder): it turned the *ureteral colic* control into "ureter alcolic";
  - Smallest.ai: no biasing, and a clinically opposite substitution;
  - `granite-local`: biasing rewrote a correct term, and the output is lowercase;
  - Modulate: rejected.

Switching providers is one click (🔌 Provider in either menu). The outgoing local model's server is dropped so ~2 GB doesn't stay resident.

## 4.3 Context biasing

**One vocabulary, routed natively.** The user maintains one shared list: `ContextBiasTerms` in config.json, held as `MainWindow._contextBiasTerms` and edited in the 🎯 Context Bias window. Each provider sends it through its own native mechanism (`ApiProvider.BiasMechanism`, baked into each preset). ElevenLabs also merges its own long list, `ScribeKeytermsRaw`. Long specialty lists belong there, not in the shared list: the shared list reaches every provider, most cap it at 100, and speech-LLM prompts dilute with length.

| Mechanism | Providers | Field and limits | Effect (measured) |
|---|---|---|---|
| `elevenlabs_keyterms` | ElevenLabs (both) | Repeated `keyterms`. ≤1000 terms, <50 chars, ≤5 words; `` ` < > { } [ ] \ `` dropped. **Over 100 terms, each request bills ≥20 s**, plus a 20% surcharge | Real. Scribe v2 without keyterms inserted a stray word; Medical needed none on the clips. Adds ~110–140 ms on takes ≥11 s |
| `deepgram_keyterm` | Deepgram (both) | Repeated `keyterm` query params (Nova-3; legacy `keywords` otherwise). Capped at 100 | Real |
| `context_terms` | Soniox | `context.terms`. Capped at 100 | Real |
| `phrase_sets` | Google Chirp 3 | Inline `adaptation.phraseSets` | Real |
| `modulate_custom_terms` | Modulate Multilingual only | `custom_terms` inside the JSON `config` field. ≤1000 entries, clamped at 7800 chars | Real; the Fast endpoints have none |
| `omi_vocabulary` | Omi `omi-medical-1` | `vocabulary`, a JSON array string: ≤1,000 terms of ≤96 characters. Over 50, Omi keeps the 50 it judges most relevant. Edge rejects the field, so it's never sent there | Not measured |
| `zoom_vocabulary` | Zoom Scribe | `config.vocabulary.phrases`, a JSON array inside the `config` field. ≤100 (Zoom's inline cap), deduplicated | Real on the read-aloud set: 3.6 → 2.5 %, shared-list terms 53/64 → 64/64; without it three one-term takes came back empty and *hematochezia* as "Haematococcus yeah." No change on the 16 real takes (3.4 % both ways). Measured 2026-10-30 |
| `reson8_phrases` | Reson8 | Comma-joined `phrases` query param. ≤250 terms, 4000-char budget, commas in terms become spaces | Real. A tight list fixed 3/3; **the 17-term list degraded a hard term into its opposite** |
| `mistral_context_bias` | Mistral | One `context_bias` field per term, the way Mistral's SDK sends its array. **A term may hold no space or comma**: one that does fails the whole request (400, code 3051), so a phrase goes with underscores ("Algidex_Ag", as Mistral's docs write "American_people"). Deduplicated, ≤100. Until 2026-09-29 the list went as one comma-joined field with its spaces, so every Mistral take with "Algidex Ag" on the list would have failed | Real, **but only with segment timestamps asked for**: without them *ureterolithiasis* stayed wrong on the clip 3/3, with them right 3/3. Read-aloud set 7.3 → 5.2 % (2026-09-29) |
| `whisper_prompt` | OpenAI | `prompt` = "Glossary: a, b, c." | Not measured |
| `hotwords` | Local CrispASR | Comma-joined `hotwords` form field. **Two different mechanisms:** a boost trie on Parakeet (`HotwordsBoost`, off by default: ≥8 garbles neighbours), and prompt text on the speech-LLMs (Qwen3-ASR: "The following words may appear in the audio: …" in the system turn; Voxtral 3B: "The following words may appear: …" between `lang:en` and `[TRANSCRIBE]`, where its transcribe mode was trained to see no text at all; Granite: " Keywords: …") | Qwen3: real and safe, in 60 s pieces (a piece of silence gets the whole list back; CrispASR v0.8.38 no longer sends the model one, [4.3](#43-context-biasing)). Voxtral 3B: real but weak (one term fixed *ureterolithiasis*, the 19- and 21-term lists didn't). On v0.8.30–v0.8.37 **one term its tokenizer mishandled broke every take** ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)); fixed in the deployed v0.8.38. Granite: real, unsafe. Parakeet: no effect at the default boost or at 5 (the 21-term list changed none of 24 transcripts on either CrispASR version, 2026-09-28), and it garbles from 8 up. Cohere and Voxtral 4B: ignored |
| `none` | Smallest.ai, Cohere cloud | — | Terms can't be routed anywhere. A mis-heard term on these can't be corrected |

**How much `BiasMechanism` actually controls:** only `HttpTranscriber` reads it.
- The native cloud transcribers (Deepgram, Soniox, Chirp 3, Modulate, Reson8) route the list their own way regardless.
- `CrispAsrServerTranscriber` sends `hotwords` **whenever the list is non-empty**, so `"none"` on a local preset changes only the label in the settings dialog.
- A user-added `Http` provider with no `BiasMechanism` falls back to the legacy `ContextBiasMode`. The exception is ElevenLabs (`IsElevenLabs`), which always gets keyterms.

**The six clinical clips** live in `_scratch\biasing\clips\`. They are the owner's own voice (never TTS: the misses are speaker- and acoustics-specific) and are git-ignored; `RECORD_THESE.md` has the script. They are the standing accuracy test: `hematochezia_1` and `_2`, `ureterolithiasis` (hard terms), and `biliary_colic`, `ureteral_colic` and `neutral` (controls). What's been measured on them:

| Provider (date) | hematochezia ×2 | ureterolithiasis | Controls |
|---|---|---|---|
| `qwen3-asr-1.7b-local`, no terms (08-29, 09-23, 09-24, 09-28) | ✗ hematuria / hematemesis | ✗ "bursitis with edema"; "bursitis with IISIS" on CrispASR v0.8.38 | ✓ |
| `qwen3-asr-1.7b-local` + terms (08-29, 09-23, 09-24, and 09-28 on v0.8.38; 21 terms, and 19 without "epigastric" and "syncopal") | ✓✓ | ✓ | ✓ untouched |
| `qwen3-asr-1.7b-local` + the 21 terms and the 228 Scribe keyterms, 249 in all (09-28, the app's own server, 60 s pieces) | ✓✓ | ✗ "ureteral lithiasis" alone; ✓ in all three longer takes | ✓ untouched. ~70 ms slower a clip than with 21 |
| `granite-local` 2B + terms (09-23) | ✓✓ (✗ without) | ✓ (✗ "ureteral atresia" without) | ✗ "ureteral colic" became "ureterolithiasis"; lowercase output |
| `granite-local` 2B + terms, on CrispASR v0.8.38 (09-28) | ✓✓ (✗ "hematuria" without) | ✓ (✗ "ureteral atrophy" without) | ✗ "ureteral colic" became "ureteroliths"; lowercase output |
| Granite 2b-plus + terms (09-23; 09-28 on v0.8.38) | ✗ hematemesis | ✓ | ✗ garbles `ureteral_colic` ("ureteral-alcoholic" on v0.8.38) |
| `elevenlabs` Scribe v2 + keyterms (09-23) | ✓✓ | ✓ | ✓ (without keyterms: a stray "your") |
| `elevenlabs-medical`, with or without keyterms (09-23) | ✓✓ | ✓ | ✓ |
| `deepgram-medical` (06-14) | Not recorded ("strictly better" than general Nova-3 overall) | ✓, the only June provider to get it (general Nova-3 mangled it) | ✓, no hallucination on `neutral` |
| `parakeet-rnnt-local` (06-14) | ✓ natively | ✗ | ✓ |
| `parakeet-local` TDT 0.6b, boost ≤10 (06-14) | ✗ | ✗ | Garbles at boost ≥8 |
| Parakeet TDT 0.6b v3, no hint, ± the 21-term list at the default boost (09-24, CUDA) | ✗ "hematochesia" / "hematocesia" | ✗ "ureter with ISIS" | ✓ (a stray "a" in one sentence); the list changed nothing |
| Parakeet TDT 0.6b v3 on CrispASR v0.8.38, its encoder input no longer scaled 32× (09-28) | ✗ "hematochesia" ×2 | ✗ "ureter with ISIS" | ✓ all three; the list changed nothing. In the same A/B it was 38 % faster than on v0.8.30, as were Orukeet and Ultra, whose transcripts didn't change |
| **Orukeet** q4_k, the drop-in way, same run (09-24) | ✗ "hematochesia" ×2 | ✗ "uretero with ISIS" | ✗ **"ureteral colic" → "ureter alcolic"**, both reps, with or without the list: a control its base model gets right. Not for charting |
| **Parakeet Ultra** q4_k (moondream's post-trained v3), the drop-in way, one back-to-back run with the two above (09-24) | ✗ "hematochesia" ×2 | ✗ "ureter with ISIS" | ✓ all three. Identical to its base but for one comma; the list changed nothing. Same speed: median 312 ms a clip vs 291 (v3) and 315 (Orukeet) in that run |
| **Voxtral Mini 3B** q4_k (`voxtral-local`), no list, back to back with Qwen3 (09-24, CUDA) | ✓✓ natively | ✗ "ureteral with iasis" | ✗ **"ureteral colic" → "urethral colic"**, both reps; the other two ✓ |
| Voxtral Mini 3B + the 21-term list (09-24) | ✗ | ✗ | ✗ Every clip, `neutral` included, came back as ~520 `<unk>` (2,600 characters) after ~6 s: a CrispASR tokenizer bug set off by "epigastric" ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)) |
| Voxtral Mini 3B + the list without "epigastric" and "syncopal" (19 terms, 09-24) | ✓✓ | ✗ "urtero with isus" (a one-off request with "ureterolithiasis" as the only term fixed it) | ✓ ("ureteral colic" right) |
| Voxtral Mini 3B + the full 21-term list, on CrispASR v0.8.38 (09-28) | ✓✓ | ✗ "urtero with isis" | ✓ all three ("ureteral colic" right). Without the list, byte-identical to v0.8.30, though the fix also changed how it tokenizes its prompt |
| Voxtral 4B Realtime (`voxtral4b-local`) ± the 21-term list, same day (09-24) | ✗ "hematokinesia" ×2 | ✗ "be reader with ISIS" | ✓; the list changed nothing. 520–850 ms a clip |
| Gemma 4 E2B q8_0 (`gemma4-e2b`), no hint, ± the 21-term list, on CPU (09-28) | ✓✓ natively, but **`hematochezia_1` came back with six invented sentences** ("The patient had a history of chronic constipation. …"), numbered | ✗ "a reruatitis" | ✗ "ureteral colic" → "ocular"; `neutral` numbered "1..". The list changed nothing. 7–17 s a clip on CPU |
| **Canary-Qwen 2.5B** q8_0 (`canary-qwen`, no hint), ± the 21-term list, CUDA (09-28) | ✗ "hematychosis" / "haemorrhage" | ✗ "uretero with ISIS" | ✓ all three. The list changed nothing: its backend reads neither `hotwords` nor `prompt`. In the 32 s takes it got *hematochezia* 3 of 4 times but split *ureterolithiasis* ("uretero lithiasis"), and it ran sentences together ("pain.On"). 190–320 ms a clip, Qwen3's speed |
| **VibeVoice-ASR 7B** q8_0 (`vibevoice`, no hint), no list, GPU (09-28) | ✗ "menorrhea", "hematemesis" | ✗ "[Unintelligible Speech]" | ✗ `biliary_colic` → "[Unintelligible Speech]"; "ureteral colic" → "Hey, reports a very original colleague right heading to the grind". 1/6. 550–850 ms a clip |
| VibeVoice-ASR 7B + the 18-term list as `--context` at server start (09-28) | ✗ "metachasia" / ✓ in a garbled sentence ("Alexander was bright red blood, correct, and consistent with hematochezia") | ✗ "[Unintelligible Speech]" | ✗ "irritable colic, right? I need to get to the groin". 3/6. The 16 kHz copies of the clips did no better: "[Music]" for a whole clip, invented text ("To take it from your radio with us, it's on the website"). **On the 111 s take in one pass (`chunk_seconds=0`) with the list it was perfect**: 3/3 sentences, 6/6 *hematochezia*, 3/3 *ureterolithiasis*, no tags. In the server's 30 s pieces it wrote *menorrhea* and *hematemesis* and a "[Music]" tag. Without the list, *hematemesis* throughout. 2.6 s for 32 s, 9 s for 111 s |
| **Omi Edge** (`omi-medical-edge-1`: the open Omi Med STT v1, hosted), live API (09-28) | ✗ "hematochesia" ×2, like its base family | ✗ "uretherethiasis" | ✓ all three. Same misses in the 32 s and 111 s takes. 0.7–2.1 s a clip, 4.1 s for the first |
| **Omi flagship** (`omi-medical-1`), no list, live API (09-28) | ✗ **"haematemesis" ×2** (clinically opposite, British spelling) | ✗ "ureteral atresia" | ✗ "ureteral colic" → "urticarial colic". 300–430 ms a clip |
| **Omi flagship** + the 18-term list, live API (09-28) | ✓✓ | ✓ | ✗ "ureteral colic" → "uricrol colic". The 32 s take was all right; **in the 111 s take Omi dropped the list** (its safety fallback) and wrote *hematemesis* for every *hematochezia*, all lowercase ([4.13](#413-omi-health)) |
| `cohere-local-q6k` (06-14) | ✗ "hematokesia" | ✗ "ureter with Isis" | ✓; biasing byte-identical |
| `smallest-pulse-pro` (08-29) | ✗ **hematemesis** (clinically opposite) | ✗ | ✓ |
| `smallest-pulse` (08-29) | ✗ "hematochesia" | ✗ "ureterithiasis" | ✓ |
| `reson8`, no phrases (08-29) | ✗ "hematokesia" ×2 | ✗ "ureter with Isis" | ✓ |
| `reson8` + 3 targeted terms (08-29) | ✓✓ | ✓ | ✓ unchanged |
| `reson8` + the 17-term list (08-29) | ✗ **hematemesis** / ✓ | ✓ | ✓ |

**Longer takes (09-24).** `_join_clips.ps1` joins the clips into longer takes: all six in one 32 s take, forwards and reversed, and the `neutral` sentence followed by one clip (9 s). Qwen3 and Voxtral 3B ran back to back through `_local_bias_ab.ps1 -Only qwen3,3b -Extra .\joined -Drop epigastric,syncopal`, two reps each. Greedy decoding made every rep identical, so n is one per condition.

| | Both 32 s takes | `neutral` then `ureterolithiasis` | `neutral` then `ureteral_colic` | `neutral` then `hematochezia_1` |
|---|---|---|---|---|
| Qwen3, no list | ✗ *hematemesis* ×2, "ureteral atresis" | ✗ "ureteral atresis" | ✓ | ✗ *hematemesis* |
| Qwen3 + the 19-term list | ✓ all six | ✓ | ✓ | ✓ |
| Voxtral 3B, no list | **✓ all six, in both orders** | ✓ | ✗ "urethral colic" | ✓ |
| Voxtral 3B + the 19-term list | ✓ all six | ✓ | ✓ | ✓ |
| Qwen3 and Voxtral 3B + the full 21-term list, on CrispASR v0.8.38 (09-28) | ✓ all six, both | ✓ | ✓ | ✓ |
| Voxtral 4B, ± the 21-term list (forwards only, earlier run) | ✗ "hematokinesia" ×2, "ureterothiasis" | — | — | — |

**Qwen3 recites the list into a piece of silence (found 2026-09-24, fixed 2026-09-25).** The server transcribes a take longer than `chunk_seconds` (30 s by default) in pieces, cutting each at the quietest 100 ms in the last 5 s before the mark. The silence after the last word is the quietest spot there is, so a take that runs past a mark after the speech has stopped ends in a piece of pure silence. Qwen3 answers such a piece with its prompt: the whole list, "Ascites, syncopal, pleuritic, … periwound.", pasted after the dictation. A real take on 2026-09-23 ended exactly that way. Even 0.3 s of silence does it. With no list, a silent piece gets invented text instead: "Okay, so we're gonna talk about the benefits of having a pet." (2 s of silence), "We are a family of four, and we are a family of four, and …". Measured on the takes `_join_clips.ps1 -Tails` builds (the clips at 16 kHz with the owner's room tone): the server's own pieces through `_local_bias_ab.ps1 -Only qwen3 -Extra .\tails [-Fields chunk_seconds=30]`, two reps each, identical; the shipped path through the harness's `qwen-live` mode (2026-09-25):

| Take, with the 21-term list | Server's 30 s pieces (its default) | Server's 60 s pieces | WhisperInk's own cuts, 60 s (shipped) |
|---|---|---|---|
| One sentence, then 3 s held | ✓ | ✓ | ✓ |
| 27.6 s of speech, then 2 s held | ✓ | ✓ | ✓ |
| 27.6 s of speech, then 5 s or 12 s | ✗ the list appended | ✓ | ✓ |
| 111, 147, 184, 220, 257 s (the six sentences 3–7 times, 0.8 s pauses) | ✗ the list appended at 111 s and 220 s; *ureterolithiasis* missed once at 147, 184 and 257 s | ✓ every sentence and term | ✓ every sentence and term (2–5 pieces of 12–59 s) |
| Speech ends at ~55 s, released at 57.4 s / 61.4 s | — | ✓ / ✗ **the list appended**: the release straddled the 60 s cut | ✓ / ✓ (one 59 s piece, and the 2.5 s of silence past it left out) |

So the fix has two parts. With 60 s pieces no take under a minute is cut at all, and WhisperInk cuts a longer take itself so that no piece is silent ([5.3](#53-how-whisperink-runs-it-crispasrservertranscriber)). Where it cuts matters. At the longest pause, every piece of these takes began with the same sentence and *ureterolithiasis* came back only 1–2 times in 3–7; at the latest pause of 300 ms or more (shipped), the pieces run 55–59 s and every term came back. The other alternatives did worse: one piece for the whole take (`chunk_seconds=0`) was clean to 147 s, but at 184 s and beyond it wrote *hematemesis* for every *hematochezia* and dropped or repeated sentences; 120 s pieces dropped a third of one piece's sentences. The server's slicer was reported upstream ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)) and fixed in v0.8.38.

**Upstream's fix, in the deployed v0.8.38 (measured 2026-09-28).** CrispASR now drops a piece it cut that holds no speech (#471, `ee38c7a5`). The same `-Tails` takes went through the server's own 30 s pieces on both binaries, back to back (`_local_bias_ab.ps1 -Only qwen3,granite -Extra .\tails -Fields chunk_seconds=30`, two reps, identical):
- **v0.8.30:** the list came back 14 times in 288 transcripts. Qwen3 did it on the 5 s and 12 s tails and at 111 s and 220 s, and so did **Granite**, which WhisperInk still sends in the server's pieces: 2B at 220 s, 2B Plus at 111 s.
- **v0.8.38:** only on `room_tone_only`, a take with no speech at all. The silence gate never sends one, and upstream leaves a recording that is all noise alone.
- **With the list, no sentence or term was lost.** Qwen3 in 30 s pieces still missed *ureterolithiasis* once in each 111–257 s take, on both binaries.

WhisperInk's own cuts stay for Qwen3: upstream judges a piece by its loudest 100 ms, so a tail holding a key-up click would still be sent ([10.3](#103-backlog)). The shipped path passed `qwen-live` on v0.8.38.

Voxtral 3B uses the rest of a take. With any speech before it, it got *ureterolithiasis*, and after "biliary colic" it got *ureteral colic*; it had missed both on the clip alone. Without the list, context never fixed a word for Qwen3 (`hematochezia_1` went from *hematuria* alone to *hematemesis* in the longer takes): it gets the hard terms from the list or not at all. With the list, context still helps a little: the 16 kHz `ureterolithiasis` clip alone came back as "ureteral lithiasis", and right inside a longer take (2026-09-25). Speed in the same run, warm: Qwen3 165–335 ms a clip and 1.0–1.1 s for 32 s; Voxtral 3B 258–386 ms and 1.3 s. Voxtral 4B, in the earlier run: 517–849 ms and 3.7 s.

**Real dictation (2026-09-28).** Sixteen of the owner's own takes ([7.3](#73-other-tools); 173 s, 294 words, 25 focus-term chances: 9 on the shared list, 16 on neither). The reference is Scribe Medical's text, which the owner confirmed as said, so **Scribe scores 0 by construction and every number here is a distance from it**. `_local_bias_ab.ps1 -Extra <corpus wav>` on CrispASR v0.8.38, CUDA, the ten local models (346 s), scored with `_score_corpus.ps1`. The two reps were identical (0 of 320 pairs differ). Two cross-checks: an independent Python count agreed on all 20 error totals, and the six scripted clips in the same run matched the tables above. WER ignores case and punctuation.

| Run | WER, list on | WER, no list | Clips with no error | Listed terms | Other terms | Median ms |
|---|---|---|---|---|---|---|
| `qwen3-asr-1.7b-local` | **3.4 %** (10 of 294 words) | 4.1 % | 10/16 | 8/9 | 14/16 | 132 |
| Cohere q6_k | 4.1 % | 4.1 % | 11/16 | 6/9 | 13/16 | 132 |
| Voxtral Mini 3B | 4.1 % | 4.4 % | 11/16 | 8/9 | 15/16 | 226 |
| Granite 2B | 4.4 % | 7.5 % | 10/16 | 9/9 | 14/16 | 287 |
| Voxtral 4B Realtime | 6.1 % | 6.1 % | 10/16 | 6/9 | 15/16 | 428 |
| Parakeet RNNT 1.1B + `fullstop` | 6.5 % | 6.5 % | **12/16** | 8/9 | 12/16 | 98 |
| Parakeet Ultra | 9.2 % | 9.2 % | 5/16 | 1/9 | 7/16 | 48 |
| Granite 2B Plus | 9.5 % | 11.9 % | 8/16 | 7/9 | 8/16 | 280 |
| Orukeet | 9.5 % | 9.5 % | 5/16 | 1/9 | 8/16 | 46 |
| Parakeet TDT 0.6B v3 | 11.2 % | 11.2 % | 4/16 | 1/9 | 8/16 | 47 |

- **Nothing local reaches Scribe.** The best, Qwen3 with the list, has 10 word errors and 10 of 16 clips perfect. A third to a half of the top four models' errors are style, not recognition (Qwen3 6 of 10, Voxtral 3B 5 of 12, Granite 2B 5 of 13, Cohere 4 of 12): "We'll provide" for "Will provide" (twice in the long take), "ccs", "cleanout", and a false start (a verb said twice) that Scribe's `no_verbatim` removes and every local model keeps. What is left is 4 recognition errors for Qwen3 and for Voxtral 3B (one of Voxtral's is *voiding* heard as "avoiding"), 5 for Granite 2B and 7 for Cohere.
- **The list can swap a term for its neighbour.** Qwen3 with the list wrote *hematochezia* for the single spoken word *hematemesis* (a 2.2 s take; deterministic; without the list it wrote "hematomesis"). It also wrote "antihemetics" and "pantoprazol", both right without the list. The list fixed three listed terms (*Algidex Ag*, *hematochezia*, *melena*: 8 of 9 against 5 of 9) and cost two unlisted ones (*antiemetics*, *pantoprazole*) while fixing a third (*Mag citrate*): 14 of 16 against 15 of 16. Voxtral 3B did the same on a smaller scale: with the list it lost *Mallory-Weiss* on the 2.8 s take, and it wrote "hematomasis" for *hematemesis* either way. Granite 2B and 2B Plus went the other way and improved with the list (7.5 → 4.4 % and 11.9 → 9.5 %), though the 2B writes no capital letters at all (0 of 16 takes; Qwen3 and RNNT capitalise and punctuate all 16).
- **Short takes are where local models fail.** Qwen3 and Voxtral 3B both missed the 2.2 s *hematemesis* take and got the same word right inside the longer ones, the effect the six-clip tables already showed. Words that most models miss: *Foley* ("fully"; 6 of 10 miss it with the list), *flatus* (6 of 10), *Algidex Ag* (7 of 10), and *Senna* on every Parakeet model.
- **Parakeet TDT v3, Orukeet and Ultra** ignore the list (1 of 9 listed terms) and sit at 9–11 %. RNNT has the most clean clips at 98 ms but misses three of the long take's product names (*Senna*, *Fleet enema*, *Mag citrate*). Granite adds words that weren't said and swaps a verb for a near-synonym, which is part of why its recognition errors count higher than they look.
- **Reading it.** n is 16 clips, so 10 against 12 against 13 errors among the top four is noise. The separations that count are the top four (3.4–4.4 %) against RNNT and Voxtral 4B (6–6.5 %) against the rest (9–12 %), and the kind of error above. It does not support making a local model the primary. The cloud providers on the same corpus are below.

**Real dictation, cloud (2026-09-28).** The same 16 takes through `_scratch\corpus-cloud`, which links the shipping transcriber classes (one POST per take): 2,942 s of audio uploaded to five hosts (Omi, Deepgram, Soniox, Google, ElevenLabs), one rep each except ElevenLabs's two. Every request succeeded and Omi raised no list warning (the longest take is 52 s, under its 60 s job threshold). ElevenLabs "list on" is the app's real request (the shared list plus its 228 Scribe keyterms); "no list" sends no keyterms at all. Scored together with the local runs by one `_score_corpus.ps1`; an independent Python count agreed on all 57 (run, condition, rep) error totals.

| Run | WER, list on | WER, no list | Clips with no error | Listed terms | Other terms | Median ms |
|---|---|---|---|---|---|---|
| ElevenLabs Scribe v2 Medical | **0.0 %** | 1.0 % | 16/16 | 9/9 | 16/16 | 424 |
| ElevenLabs Scribe v2 | 1.4 % | 1.7 % | 14/16 | 9/9 | 16/16 | 666 |
| ElevenLabs Scribe v3 (2026-12-06, [4.4](#44-elevenlabs-scribe-v2-scribe-v2-medical)) | 2.0 % | 2.4 % | 13/16 | 9/9 | 16/16 | 351 |
| Mistral Voxtral Mini Transcribe 3, preview (2026-12-06, [4.11](#411-mistral-openai-cohere-cloud)) | 2.0 % | 33.0 % (the 52 s take timed out; 1.0 % on the other 15) | 13/16 | 9/9 | 16/16 | 704 |
| **Omi flagship** | 2.4 % | 3.7 % | 13/16 | 9/9 | 14/16 | 218 |
| Google Chirp 3 | 3.1 % | 3.7 % | 11/16 | 9/9 | 16/16 | 838 |
| Mistral Voxtral Small Transcribe 3, preview (2026-12-06) | 3.1 % | 2.4 % | 12/16 | 9/9 | 14/16 | 613 |
| Soniox async v5 | 3.4 % | 3.7 % | 12/16 | 9/9 | 16/16 | 1,970 |
| Soniox async v6, strict English + medical context (2026-12-06, [4.6](#46-soniox)) | 3.4 % | 4.1 % (2.7 % without the context) | 12/16 | 9/9 | 16/16 | 1,114 |
| Zoom Scribe Pro (measured 2026-10-30, [4.14](#414-zoom-scribe); identical on 2026-12-06) | 3.4 % | 3.4 % | 13/16 | 8/9 | 15/16 | 1,026 |
| Deepgram Nova-3 Medical | 4.4 % | 4.8 % | 12/16 | 8/9 | 14/16 | 198 |
| Omi Edge (takes no list) | n/a | 7.5 % | 6/16 | 2/9 | 9/16 | 221 |

For comparison, the best local model was Qwen3 with the list at 3.4 %. Times include the network and are one POST per take (the app streams ElevenLabs from the key press, so its real latency is lower).

- **The reference is a stable target.** Scribe Medical with its keyterms reproduced it exactly on both reps (0 errors twice). ElevenLabs's reps differ by at most a word (8 of 64 pairs differ), which is the noise floor: a gap of one or two words between two runs means nothing.
- **Omi flagship with the list is the best result outside ElevenLabs.** It has 7 errors in 294 words: two real term errors (*flatus* as "fleatus", *Miralax* as "similax"), one article and four style ones (we'll/will, cc's, the false start). The list is what does it: listed terms 4/9 without it, 9/9 with it. Without it, it wrote *hematochezia* as "haematemesis" inside a list of symptoms the patient denied (the clinically opposite term), *hematemesis* as "haematemesis" twice (British spelling) and the single word *hematemesis* as "hematymesis". That is the failure recorded in [4.13](#413-omi-health), and it is why the flagship needs the list. Its other known weakness, dropping the list on takes over a minute, isn't exercised here. **Edge**, the open model, is not competitive: 7.5 %, five drug names garbled, and *hematemesis* garbled or British in every take that has it.
- **The rest.** Chirp 3 and Soniox get all 9 listed terms with the list, but both hear "bloody stool" as "body stool" (or "store"), which changes what the patient denied, and Soniox takes 2 s. Deepgram Medical misses *Algidex Ag* even with its keyterm, *Foley* ("fully") and drops "have him" from the ED-course take. General Scribe v2 with keyterms is nearly as good as Medical (4 errors against 0), and 5 without.
- **Scribe Medical needs its keyterm list for one term on these takes.** With no keyterms at all it got everything right except the brand *Algidex Ag* ("AzurexAG"), plus a false start that its two reps disagreed on. That is one GI-heavy corpus with one brand, so it says nothing about the wound-care products in the 228-term list, but it bears on [10.1](#101-waiting-on-the-owners-call).
- **Reading it.** Omi flagship (2.4 %), Chirp 3 (3.1 %), Qwen3 (3.4 %) and Soniox (3.4 %) are within noise of each other on 16 takes. What separates them is the kind of error and what each depends on: Omi needs the list and drops it on long takes, Chirp 3 refuses audio over about a minute, Soniox is slow, Qwen3 swaps neighbouring terms. None beats Scribe Medical.

**Read-aloud script, set 2 (2026-09-28).** The owner read `RECORD_THESE_2.md`, so the **reference is the script itself, independent of every transcriber** (Scribe included). 139 scored clips, 1,652 words, 249 focus-term chances (64 on the shared list, 130 only on the Scribe list, 55 on neither), plus 3 non-speech takes. Method: `_local_bias_ab.ps1 -Reps 1 -Extra <script2 wav>` for the ten local models, `_scratch\corpus-cloud --wav <script2 wav>` (four processes at once) for Omi, Soniox, Chirp 3 and both ElevenLabs models, one rep each, then `_score_corpus.ps1 -Units -SplitScribe`. Reps were identical for every local model. ElevenLabs ran three ways: no keyterms, the shared list only, and its real request (shared plus 228 keyterms). Deepgram's rows are in the data without commentary (the owner wrote it off).

| Run | WER, list on | Takes under a minute | No list | Non-speech takes given text |
|---|---|---|---|---|
| ElevenLabs Scribe v2 Medical | **1.0 %** | 0.7 % | 3.6 % (2.2 % with the shared list only) | 0/3 |
| ElevenLabs Scribe v2 | 1.0 % | 0.9 % | 4.3 % (2.6 % shared only) | 0/3 |
| ElevenLabs Scribe v3 (2026-12-06, [4.4](#44-elevenlabs-scribe-v2-scribe-v2-medical)) | 1.2 % | 1.1 % | 4.3 % | 0/3 |
| Mistral Voxtral Small Transcribe 3, preview (2026-12-06, [4.11](#411-mistral-openai-cohere-cloud)) | 2.4 % | 2.9 % | 3.6 % on the 137 that came back (2 timed out) | 0/3 |
| Zoom Scribe Pro (measured 2026-10-30, [4.14](#414-zoom-scribe); identical on 2026-12-06) | 2.5 % | 2.9 % | 3.6 % | 0/3 |
| Soniox async v6 (2026-12-06, [4.6](#46-soniox)) | 2.5 % | 3.1 % | 3.4 % | 0/3 |
| Mistral Voxtral Mini Transcribe 3, preview (2026-12-06) | 3.3 % | 3.9 % | 4.5 % | 0/3 |
| Soniox async v5 | 3.6 % | 4.2 % | 5.4 % | 0/3 |
| Omi flagship | 5.8 % | 6.6 % | 7.6 % | 1/3 (2/3 without the list) |
| Mistral Voxtral Mini Transcribe 2 (measured 2026-09-29) | 5.2 % | 6.1 % | 7.3 % | 0/3 |
| Deepgram Nova-3 Medical | 5.7 % | 5.9 % | 6.4 % | 0/3 |
| Qwen3 1.7B | 7.3 % | 8.7 % | 8.8 % | 3/3 |
| Voxtral Mini 3B | 8.6 % | 10.3 % | 9.1 % | 0/3 (1/3 without) |
| Cohere q6_k | 9.0 % | 10.6 % | 9.0 % | 2/3 |
| Granite 2B | 10.8 % | 12.7 % | 13.1 % | 3/3 |
| Voxtral 4B Realtime | 11.8 % | 14.5 % | 11.8 % | 0/3 |
| Parakeet Ultra, Granite 2B Plus | 12.2 % | 13.3–13.9 % | 14.1 % (Plus) | 0/3, 3/3 |
| Orukeet, Parakeet TDT v3, RNNT | 13.6–13.7 % | 15.0–16.0 % | same | 0/3, 0/3, 3/3 |
| Omi Edge (takes no list) | n/a | n/a | 10.7 % (11.9 % under a minute) | 0/3 |
| Google Chirp 3 | 28.0 % | 2.7 % | 29.7 % | 0/3 |

- **The ranking is the same shape as on real dictation, and the gap is wider.** This script is dense in rare products and eponyms. The best local model (Qwen3 with the list) is at 7.3 % against Scribe Medical's 1.0 %. Among the cloud systems, Soniox is next (3.6 %), then Omi's flagship and Deepgram (5.7–5.8 %).
- **What the 228-term Scribe list buys (the 10.1 question).** Of the 130 chances that exist only on the Scribe list, Scribe Medical gets 112 right with **no** list at all, and 128 with the full list. The shared 18-term list alone gives the same 112 there, and fixes the shared-list terms (49/64 with none, 64/64 with it). So 17 occurrences of 14 distinct terms are what the extra list bought: *Vashe*, *Hydrofera Blue Classic*, *Aquacel Ag ribbon* (heard as "algidex ag ribbon"), *Endoform*, *Xtrasorb*, *Profore*, *Darco shoe*, *Mepilex Border Flex*, *Marjolin's ulcer*, *probe-to-bone*, *epibole*, *eschar*, *serosanguineous* (spelled "serosanguinous") and *ureteral colic* (heard "ureteric colic"). The script exercised 123 of the 246 entries, so the other 123 are untested, and a list chosen from what this test showed is circular: testing a trim needs new takes that use the untested entries.
- **Candidate keyterm lists, tried on Scribe Medical (2026-09-28; `corpus-cloud --terms <file> --terms-name <n>`, one rep, the same 139 clips).** The list is sent instead of both the shared list and the provider's own.

  | List (terms sent) | WER | Errors | Clips with no error | Terms right |
  |---|---|---|---|---|
  | none (0) | 3.6 % | 59 | 104 | 212/249 |
  | shared list only (18) | 2.2 % | 36 | 116 | 227/249 |
  | **minimal (33):** the 18 plus the 15 Scribe-only entries missed without the list | 0.9 % | 15 | 130 | 244/249 |
  | **recommended (78):** minimal plus 14 untested product-family members, 18 untested drug brands, the 9 people's names, 3 place names, *VEXAS syndrome* | 0.9 % | 15 | 130 | 244/249 |
  | **recommended + 7 extras (85):** *hypoglycemic*, *hyperglycemic*, *pleural effusion*, *ElevenLabs*, *CrispASR*, *Voxtral*, *Parakeet* | **0.6 %** | 10 | 134 | 248/249 |
  | the full list today (246) | 1.0 % | 16 | 129 | 243/249 |

  No trimmed list did worse than the full list on any clip. The extras fixed four lines the full list did not: E03 (Scribe Medical wrote "hypoglycemic"; the sibling E04 stayed right with both words in the list), A22 ("pleural effusion"), G02 (CrispASR) and G04 (Voxtral). **Caveat:** the 15 needed terms and the 7 extras were chosen from misses on this same script, so those gains are in-sample. What the run shows out of sample is that dropping the 97 tested entries Scribe already gets right cost nothing. The 122 entries the script never exercised are unknown: 45 were kept (product families, drug brands, names, places), 77 dropped (ordinary clinical words and abbreviations, because tested ones of that kind were fine). Under 100 terms sent, so ElevenLabs's 20 s billing floor and 20 % surcharge no longer apply. The lists are in `%APPDATA%\.WhisperInk\ab-corpus\script2\lists\` (`recommended-scribe-only.txt` is the 60 to paste into the Scribe keyterms box; add the 7 extras for 67).
- **Scribe Medical wrote the opposite word for E03.** Script: "hypoglycemic" (glucose 48). Scribe Medical wrote "hyperglycemic" in all three of its conditions and in the delivered text at recording time; 30 of 33 outputs from eleven other systems wrote "hypoglycemic", so it is not the list and probably not a misread. Confirm by ear (`script2\wav\E03.wav`). The sibling line E04 (script "hyperglycemic") was reversed only by Qwen3 and Granite 2B Plus without the list.
- **Non-speech takes (a throat clear, a cough, 3 s of silence).** With the list, **Qwen3 recited the whole bias list for all three**, and Granite 2B, Granite 2B Plus and Parakeet RNNT wrote something for all three ("thank you", "the film was directed by …", "Mhm"). Cohere wrote text for two. Omi's flagship wrote "Cough." and "I'm sorry, I didn't understand you." ElevenLabs, Soniox, Chirp 3, Deepgram, Omi Edge, Voxtral 4B and the other Parakeet models wrote nothing. The throat clear and the cough passed WhisperInk's silence gate (360 ms and 330 ms of speech-like sound) and reached ElevenLabs, which returned nothing, so the app logged "returned NO TEXT" and kept them for a retry; only the silent hold was judged silent (RMS 0.0004). So on a local Qwen3 with the list, one cough during a hold would paste the whole list into the chart. **Guarded since the same day** by `TranscriptGuard` ([3.10](#310-dispatch-and-the-transcriber-contract)): that answer is now refused. The other models' short made-up words are not caught.
- **Takes over a minute** (C01 68 s, C02 83 s). Chirp 3 fails both (Google's synchronous API rejects audio over about 60 s with an HTTP 400, so every word counts as an error; 430 of its 463 errors are these two takes). It agrees with the first corpus once they are set aside: 3.1 % on the real dictation (longest take 52.6 s) and 2.7 % on the 137 script takes under a minute. Omi's flagship raised its list-dropped warning on both and gained nothing from the list (3.3 % against 3.0 % without). Soniox 2.1 %, ElevenLabs 1.4–1.6 %. The local models did better on these than on short takes (Qwen3 3.3 %, Voxtral 3B 3.7 %), the usual effect of context. Caveat: the A/B script sends the whole take to the server, not through WhisperInk's own splitter.
- **One- and two-word takes scatter.** A second read of the same nine terms moved Voxtral 3B from 79 % to 27 % and Qwen3 from 36 % to 7 %, so set A's per-model numbers are a range, not a ranking. Local models are far better on longer takes than on single terms.
- **Formatting is not recognition.** Qwen3 writes decimals as words on short takes ("three point two by two point one"), with or without the list; with `-Units` folding it costs nothing, without it about 25 errors on one long take.

**Granite Speech 5.0 2B (2026-11-22).** Method:
- **Model and binary:** IBM's 5.0 2B in F16 (`cstr/granite-speech-5.0-2b-GGUF`, 5.6 GB). It was kept in `%APPDATA%\.WhisperInk\staging-models\` so the running app wouldn't offer it under ➕, and run on a staged CrispASR v0.8.55, since it needs v0.8.45 or later.
- **Inputs:** `_local_bias_ab.ps1 -Only qwen3,granite -Exe <v0.8.55> -ModelDir <staging> -Reps 1` over the six clips, the joined takes and both corpora. Decoding is greedy, so one rep (0 of 1,529 rep pairs differed).
- **Scoring:** `_score_corpus.ps1`, with `-Units -SplitScribe` for the read-aloud set.

**The prompt decides a lot.** CrispASR builds Granite's prompt from 4.1-era strings: with `language=en` it asks "can you transcribe the speech into English?", and with the list it adds " Keywords: a,b,c". IBM's 5.0 card calls that the raw-transcript prompt and gives its own prompts for punctuated output and for keywords. The server has no per-request prompt, so IBM's ran through `--ask` at server start, with the list written into the prompt.

| Run | Six clips (list on, where the run has one) | Real dictation, list / no list | Read-aloud, list / no list | Takes starting with a capital (list on, where the run has one) |
|---|---|---|---|---|
| Qwen3 1.7B, same run | 6/6 | 3.4 / 4.1 % | 7.3 / 8.8 % | 99 % |
| Granite 5, CrispASR's prompt (what WhisperInk would send) | 4/6: *ureteral colic* → *ureterolithiasis*, *biliary colic* → "bile duct colic" | 5.1 / 6.5 % | 7.7 / 8.8 % | 0 % |
| Granite 5, IBM's keyword prompt ("transcribe the speech to text. Keywords: …") | 6/6, controls untouched | 4.4 % | 7.4 % | 0 % |
| Granite 5, IBM's punctuation prompt plus keywords | 6/6 | 4.8 % | 7.3 % | 25 % |
| Granite 5, IBM's punctuation prompt ("transcribe the speech with proper punctuation and capitalization."), no list | 5/6 | — / 5.1 % | — / 9.1 % | 93 % |
| Granite 4.1 2B, same run | 5/6 | 4.4 / 7.5 % | 10.8 / 13.1 % | 0 % |

- **Better than Granite 4.1, not better than Qwen3.** On the read-aloud set it ties Qwen3 at 7.3 %; on real dictation it trails, 4.4 % against 3.4 %.
  - With the list it gets more shared-list terms (62/64 against Qwen3's 51/64) and fewer Scribe-only ones (80/130 against 92/130).
  - It spells brands and drugs by sound: "santeel", "kotoralac", "on densitron".
  - On the six clips IBM's prompts stopped the paraphrasing that CrispASR's prompt caused ("on examination," for "On exam", "gallstone colic" for *biliary colic*).
- **Opposite-meaning words, in every prompt, with the list or without it:**
  - *hyperkalemia* for *hypokalemia* (line E01);
  - *hypertensive* for *hypotensive* (E05). Qwen3 got both right; Granite 4.1 also wrote *hypertensive*;
  - *perineal* for *peroneal*, and *dysphagia* for *dysphasia* (Qwen3 makes that one too);
  - with the list, *ascites* for *eschar* (Q05), pulled toward a list term.
- **With the list it writes no capitals or punctuation.**
  - With IBM's keyword prompt 0 % of takes start with a capital, and 25 % with punctuation plus keywords ("ct confirmed …", "copd").
  - Parakeet RNNT's `--punc-model fullstop` (run `card-kwb+fullstop`) puts sentence case and periods back, but breaks acronyms: "Ct. Confirmed ureterolithiasis on the left side."
- **Non-speech takes:**
  - It wrote "uh", "un" or "Eh" for the throat clear and the cough. TranscriptGuard doesn't catch these.
  - With the list it wrote "mvc" for 3 s of silence. In the app the silence gate stops that take before it reaches a model.
  - For comparison, Qwen3 with the list recited the whole list for all three, which the guard refuses.
- **Speed:** a median of 280–300 ms a take in F16, against Qwen3's 134 ms; the server is ready in 4 s.
- **To ship it** WhisperInk would need IBM's prompt. The server takes that only at start (`--ask`), with the list baked in, so the server would need a restart whenever the list changes. Not built: not worth it on these numbers ([9.2](#92-decided-against-dont-re-propose-without-new-evidence)).
- **Side check of v0.8.55:** Qwen3, Granite 4.1 2B and 2B Plus scored exactly the WER they had on v0.8.38 on both corpora.

**Qwen3-ASR-1.7B-EN-Medical (2026-11-23).** `yuriyvnv/Qwen3-ASR-1.7B-EN-Medical` (Apache-2.0) is a full fine-tune of Qwen3-ASR 1.7B on MultiMed English (about 84 h of medical videos) mixed with Common Voice 17, which is 97.5 % of its clips. Its card's own table shows no medical gain: 16.41 % zero-shot against 16.50 % fine-tuned on MultiMed's test set; the gain is on Common Voice (7.54 → 6.68 %). Method:
- **Conversion:** the safetensors at revision `b74ebb73`, SHA-256 checked against Hugging Face. They were converted with CrispASR v0.8.38's `convert-qwen3-asr-to-gguf.py` through `_scratch\biasing\_qwen3_convert.py` (no torch needed) and quantized with `crispasr-quantize <f16> <out> q4_k` (from v0.8.55).
- **Check:** the result matches cstr's base Q4_K in every metadata key, tensor name, type and shape, with an identical tokenizer and mel filters equal to float rounding. The checkpoint ships no output layer (it's tied), so the converter copies the embedding.
- **Run:** `_local_bias_ab.ps1 -Only qwen3 -Reps 1 -ModelDir <staging>` on the deployed v0.8.38 with the Qwen3 preset's settings, beside base Qwen3, over the clips, the joined takes and both corpora. Base Qwen3's transcripts matched the previous day's run exactly. Scored with `_score_corpus.ps1`.
- **Reference run (the same day, after the owner doubted the Q4_K numbers):** the original safetensors in BF16 through Qwen's own `qwen-asr` 0.0.6 (transformers 4.57.6, torch 2.6 CUDA, built offline from the uv cache), forced English, on both corpora. Context was given two ways: CrispASR's system-turn string ("The following words may appear in the audio: …") and the bare comma-joined list. Then the same F16 GGUF, and a Q8_0 made from it, were run through CrispASR.
- **What else was ruled out:** the prompt (CrispASR builds the one `qwen-asr` does: the list in the system turn, "language English<asr_text>" prefilled); the conversion (all 710 tensors within cosine 0.995 of base Qwen3); and F16 storage (relative error 1e-7 against the BF16 weights, nothing overflows).

| Run | Six clips, list / none | Real dictation, list / none | Read-aloud, list / none | TranscriptGuard would refuse (list on) |
|---|---|---|---|---|
| Qwen3 1.7B (Q4_K, the shipped preset) | 6/6 / 3/6 | 3.4 / 4.1 % | 7.3 / 8.8 % | 3 of 169 (the three non-speech takes) |
| EN-Medical, Q4_K | 5/6 / 3/6 | 38.8 / 14.6 % | 57.1 / 11.5 % | 40 of 169 |
| EN-Medical, Q8_0 | 5/6 / 4/6 | 38.8 / 7.1 % | 19.7 / 7.2 % | 13 of 169 |
| EN-Medical, F16 | 6/6 / 4/6 | 44.2 / 11.6 % | 21.9 / 7.3 % | 16 of 169 |
| EN-Medical, the original in `qwen-asr` (BF16) | — | 47.3 / 8.2 % | 22.0 / 7.4 % | 16 of 158 (no clips) |

- **Q4_K damages this fine-tune; Q8_0 doesn't.** Q8_0 and F16 match the original within noise: read-aloud without the list 7.2, 7.3 and 7.4 %. Q4_K's extra errors sit on the short takes. So the first Q4_K numbers measured the quantization, not the model. Whether the shipped base Qwen3 Q4_K also loses accuracy that way is untested ([10.3](#103-backlog)).
- **With the list it recites it, original included.** After a short take it writes the words and then all 18 terms: TranscriptGuard would refuse 13–16 takes. That is the model, not WhisperInk or CrispASR. The bare list (the `qwen-asr` way) is worse than CrispASR's sentence (29 recitals against 16). Its fine-tuning never showed it a list.
- **Without the list, at full precision**, it does better than base Qwen3 on the read-aloud set (7.2 % against 8.8 %; base with the list 7.3 %) and worse on real dictation (7.1 % against 4.1 %; base with the list 3.4 %). It still invents words after short takes at every precision: the one-word *hematemesis* take comes back as six words, original included.
- **Verdict unchanged:** a model that can't take the list doesn't beat base Qwen3 with it.

**Qwen3 1.7B at Q8_0 (2026-11-23): the shipped Q4_K costs accuracy.** Prompted by the fine-tune above, which lost heavily to Q4_K.
- **File:** cstr's `qwen3-asr-1.7b-q8_0.gguf` (2.5 GB, SHA-256 checked by `get-model.ps1 -Folder <staging>`), kept out of `cohere-gguf\`.
- **Run:** beside the shipped Q4_K, back to back, through `_local_bias_ab.ps1 -Only "qwen3-asr 1.7b" -Reps 1 -ModelDir <staging>` on the deployed v0.8.38 with the preset's settings. Inputs: the clips, the joined takes and both corpora. Q4_K's transcripts matched every earlier run exactly.

| Run | Real dictation, list / none | Clips with no error, list | Read-aloud, list / none | Clips with no error, list | Shared-list / Scribe-only terms, list | Median ms (real) |
|---|---|---|---|---|---|---|
| Q4_K (shipped) | 3.4 / 4.1 % (10 / 12 errors) | 10/16 | 7.3 / 8.8 % | 84/139 | 51/64, 92/130 | 131 |
| **Q8_0** | **1.7 / 2.4 %** (5 / 7 errors) | **14/16** | **5.0 / 7.3 %** | **95/139** | **60/64, 101/130** | 136 |

- **Recognition errors on the real takes, with the list:** Q4_K made five ("attested" → "tested", "antihemetics", "pantoprazol", "clean out" run together, and *hematochezia* written for a spoken *hematemesis*). Q8_0 made one: *Senna* → "syna". Its other four errors are style that Scribe's `no_verbatim` also removes: "we'll" for "will" twice, "ccs", and a repeated verb.
- **The clinically opposite swaps get fewer, not more.** Q8_0 doesn't make Q4_K's *hematemesis* → *hematochezia* swap. On E04 Q4_K without the list wrote *hypoglycemic* for *hyperglycemic*, and Q8_0 gets it right. E01, E03 and E05 are right in both.
- **Nothing gets less safe.** The list comes back only for the three non-speech takes, in both versions, and TranscriptGuard refuses them. The six clips are 6/6 with the list in both. All four joined takes have every term right with the list in both. Without the list, Q8_0 also gets *ureterolithiasis* in both 32 s takes, which Q4_K misses.
- **Cost:** the same speed (a median of 136 against 131 ms) and about 1 GB more VRAM. CPU speed isn't measured; the laptop runs Parakeet RNNT anyway.
- **To ship it:** `qwen3-asr-1.7b-local`'s glob `qwen3-asr-1.7b-*` takes the first match in the folder, which is `-q4_k` before `-q8_0`. So dropping the file in isn't enough: the preset has to point at the Q8_0 file ([10.1](#101-waiting-on-the-owners-call)).

**Cohere Transcribe 2 (2026-12-13).** Cohere's second ASR model, 2.15B, Apache-2.0, 14 languages. CrispASR runs it from v0.8.57 on a new runtime, `cohere_v2` ([5.1](#51-current-deployment)). Its card claims 4.98 % word error against the old Cohere's 6.58 % on a general 7-language benchmark, not medical audio. Method:
- **File:** cstr's Q8_0 (`cstr/cohere-transcribe-2.0-GGUF`, 2.2 GB, the card's recommendation), SHA-256 checked by `get-model.ps1 -Folder <staging>`. It's kept in `staging-models\` because `cohere-gguf-server`'s glob would take it ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)). CrispASR picked `cohere_v2` from the file with no `--backend`, as a ➕ provider would run it.
- **Runs** (`_local_bias_ab.ps1 -Only "cohere transcribe 2" -Reps 1 -ModelDir <staging>`, v0.8.59, CUDA, greedy):
  - verbatim, the default, with the list sent per request (what a ➕ provider would send);
  - clean mode (`--transcript-mode clean`, which drops fillers, false starts and repetitions);
  - clean mode with the list given at server start (`--hotwords`).
- **Inputs:** the six clips, the joined takes, both corpora, and the 650-take short-utterance set.
- **Scored** with `_score_corpus.ps1` (`-Units -SplitScribe` for the read-aloud set) and `score-web-takes.ps1 -Web <short1>`, beside the runs already on file.

**The list sent with each request does nothing.** Verbatim and clean mode gave identical text with and without it on every input, as v0.8.59's source says: the adapter reads hotwords only at server start. So WhisperInk can't give it the list without code that restarts its server when the list changes, as with Granite 5. Clean mode is a server-start setting too.

| Run | Six clips | Real dictation, 16 takes | Read-aloud, 139 clips | Read-aloud terms: shared / Scribe-only | Short takes, all 630 | Clinical short takes, 225 | Non-speech takes given text |
|---|---|---|---|---|---|---|---|
| Transcribe 2, verbatim (what ➕ would give) | 5/6 | 3.1 % | 6.0 % | 41/64, 93/130 | 86.0 % | 77.3 % | 0/3 |
| Transcribe 2, clean | 5/6 | 2.7 % | 6.0 % | 41/64, 93/130 | 86.0 % | 77.8 % | 0/3 |
| Transcribe 2, clean + list at server start | 6/6 | **2.0 %** | 5.4 % | 49/64, 93/130 | 87.0 % | 80.4 % | 0/3 |
| Qwen3 1.7B Q4_K, list (shipped) | 6/6 | 3.1–3.4 % | 7.3 % | 51/64, 92/130 | 88.3 % | 85.8 % | 3/3 (the list; refused) |
| Qwen3 1.7B Q8_0, list (2026-11-23) | 6/6 | **1.7 %** | **5.0 %** | 60/64, 101/130 | **91.0 %** | **89.8 %** | 3/3 (the list; refused) |
| Qwen3 Q4_K / Q8_0, no list | 3/6 | 4.1–4.4 / 2.4 % | 8.8 / 7.3 % | 33/64, 91/130 (Q4_K) | 82.1 / 86.0 % | 68.9 / 75.6 % | — |

- **The best local model without a list.** On the read-aloud set it makes 99 errors against Qwen3's 146 (Q4_K) and about 120 (Q8_0). It gets *hematochezia* on both clips alone with no list (though "hematochesia" twice in the reversed 32 s take), and *ureterolithiasis* in two of the three longer takes. It writes nothing for a cough, a throat clear or silence, where Qwen3 with the list recites the list. It's fast: a median of 80–115 ms a take, against Qwen3's 105–135.
- **With the list, Qwen3 Q8_0 still beats it everywhere.** On the owner's short clinical takes it's the weakest model tested, local or cloud: 80.4 % with its list against 89.8 % for Qwen3 Q8_0.
  - Single words come apart: "He made it easier" for *Hematochezia*, "Mona" for *Melena*, "Osiris" and "besides" for *ascites*, "Singapore" for *syncopal*.
  - On real short takes: "positive CVA tinnitus" for *tenderness*, *epinephrine* for "EpiPen", *bronchitis* for *bronchiolitis*, "coin demarson" for *clindamycin*.
- **Clinically different words on the read-aloud set, in every run:**
  - *melanoma* for *melena* ("He denies hematemesis, melanoma, or hematochezia", even with the list; "Rectal exam shows melanoma" without it);
  - *perineal* for *peroneal*, *dysphagia* for *dysphasia*, *ilium* for *ileum*.
  
  The hypo/hyper lines (E01, E03, E04, E05) and *hemoptysis* are right.
- **The list at server start fixes more than it breaks, but it breaks things.** It changed 16 of 169 transcripts. Most were fixes: *melena*, *hematochezia*, *ureterolithiasis*, *Algidex Ag*, *periwound*, *syncopal*. The breaks:
  - in the 32 s take it wrote "He reported severe **ureterolithiasis** radiating to the groin" for *ureteral colic*: the control swap that ruled Granite out;
  - "Poor dick chest pain" for *pleuritic chest pain*;
  - "Cena" for *Senna*.
- **Clean mode** changes nothing on read text, and removes false starts on real dictation (3.1 → 2.7 %).
- **Verdict: not worth wiring in.** It would need server-start plumbing for both the list and clean mode, and the list it would get can swap a control. If a local model is to improve, Qwen3 Q8_0 is better on every set that uses the list, and is waiting on the owner ([10.1](#101-waiting-on-the-owners-call)). Transcribe 2 Nano (0.45B) was not tried.

**Single utterances (2026-12-06).** The owner's questions: which provider gets right the words Scribe Medical missed, and which is good at short utterances as well as medical speech. Two sets:
- **The read-aloud set's 55 takes under 3 s**, scored against the script (an independent reference). Most are one or two medical terms, many of them on the shared list, so "list on" is partly in-sample there.
- **The web takes:** the 266 takes elevenlabs-web saved to R2 (`eleven-takes`) from 2026-12-01 to 12-07. That's 33 minutes of the owner's voice through the browser mic, all on the desktop, as webm/opus converted to 16 kHz WAV. Not patient audio (owner, 2026-12-06). **139 are under 3 s: half of the owner's takes are single utterances.** No human checked them. The answer key is the agreement of ten systems, with hand judgments on the 21 short takes they split on; 3 wait for the owner's ear. The 8 takes the owner reported as wrong through elevenlabs-web's "Report a mistake" (D1 `eleven-reports`, 14 reports on 2026-12-06) were each matched to their recording by text.

Method: `_scratch\web-takes\` ([7.3](#73-other-tools)), with corpus-cloud's shipping classes, one POST per take, list on and off, one rep, nine providers at once, plus local Qwen3 Q4 and Q8 through `_local_bias_ab.ps1`. Scored with `score-web-takes.ps1`. List on (the shipped request):

| Run | Read-aloud, under 3 s (55) | Web takes under 3 s, right (136) | Reported misses right (8) | Median ms, short take | Read-aloud set WER, all lengths |
|---|---|---|---|---|---|
| Soniox v6, strict English + medical context | 53 | **131** | **8/8** | 1,952 | 2.5 % |
| Scribe v3 | 50 | **131** | 7/8 | 313 | 1.2 % |
| Google Chirp 3 | **54** | 130 | **8/8** | 651 | 2.7 % under a minute; refuses longer |
| Zoom Scribe Pro | 50 | 130, plus text for 2 silent takes | **8/8** | 837 | 2.5 % |
| Mistral Voxtral Small 3 (preview) | 49 | 127 | 5/8 | 443 | 2.4 % |
| Deepgram Nova-3 Medical | 51 | 125 | 7/8 | 146 | 5.7 % |
| Scribe v2 | 53 | 125 | 4/8 | 292 | 1.0 % |
| Qwen3 1.7B Q8 (local) | 48 | 122, plus the list for 4 silent takes | 5/8 | 103 | 5.0 % |
| Scribe v2 Medical, WhisperInk's request (246 terms) | **54** | 121 | 2/8 | 262 | 1.0 % |
| Scribe v2 Medical as elevenlabs-web delivered it | — | 119/132 | 0/8 (by construction) | — | — |
| Omi flagship | 47 | 116, plus text for 2 silent takes | 4/8 | 1,426 | 5.8 % |

With no list: read-aloud under 3 s, Soniox v6 50, Deepgram 48, Scribe Medical 42, Zoom 41, Scribe v2 41, Chirp 40, Scribe v3 38. Web takes under 3 s, Soniox v6 126, Deepgram 125, Zoom 125, Scribe Medical 118, Scribe v3 113.

- **Four providers tie on the real short takes:** Soniox v6, Scribe v3, Chirp 3 and Zoom, at 130–131 of 136. They separate elsewhere.
  - **Soniox v6** is the only one near the top in every test, and the best with no list. So it's the safest on a word nobody put on the list. But a short take waits about 2 s (upload, job, polling, cleanup), against 0.3 s for Scribe. It ran at 1.1 s a take alone earlier that day, so part of the 2 s may be the nine runs sharing the network.
  - **Scribe v3** matches Soniox on the real short takes and beats it on long dictation and speed. But it leans on the list (38/55 and 113/136 without one). When it doesn't know a single word it writes a wrong one rather than nothing ("So you are" for *cellulitis*).
  - **Chirp 3** refuses takes over about a minute, so it can't be the only provider.
  - **Zoom** writes "okay" or "right" for a silent take, and it wrote *ulcerative colitis* for *trichomoniasis*.
- **Scribe v2 Medical is the weakest ElevenLabs model on short real takes.** It made the reported mistakes again through WhisperInk's own request: "And they say" for *MVC*, "Her egg" for *headache*, "Past well" for *possible*. So it's the model, not the browser mic. Six of the 8 reported words were wrong both ways.
  - With WhisperInk's 246-term list it writes list terms into takes: "MVC" for *CBC*, "Unsloth" before *knee sprain*, "Qwen3 ASR" for *clindamycin*. Scribe v2 does the last two as well.
  - The list neither helps nor hurts it on short takes overall (121 against 118 without). It swaps one kind of error for another.
- **Clinically different words on the real short takes, list on:**
  - Scribe Medical: *thromboangiitis* for *thrombophlebitis*, and *bronchitis* for *bronchiolitis* (twice).
  - Scribe v2: *spondylolisthesis* for *spondylodiscitis*.
  - Scribe v3: "spongy keratosis" for *spondylodiscitis*, and "any coagulation".
  - Chirp: "acute bowel ischemia" for *acute blood loss anemia*.
  - Soniox: *pleurisy* for "where is he".
  - Qwen3 Q8: *pyelonephritis* for *laryngitis*.
- **Four takes held nothing at all** (0.1–1.6 s). Zoom and Omi wrote a word for them, and Qwen3 recited the list, which TranscriptGuard refuses. In WhisperInk the tap and silence guards stop most such takes before they reach a provider.
- **Reading it:** n is 136 and the key is consensus plus one judge, so a take or two between runs is noise.

**Short-utterance set (2026-12-07).** At the owner's request, a test set of short takes only: every delivered take of four words or fewer, 650 in all, in `ab-corpus\short1\` ([7.3](#73-other-tools)). 510 are from WhisperInk's archive (the VEC mic, 2026-09-23 to 12-06, about 2 s each, whichever provider was active) and 140 from elevenlabs-web (the browser mic).
- **The answers, in order of trust:**
  - the read-aloud script line (53 clips) or the owner's checked text (9), for clips from those corpora;
  - yesterday's web key (116);
  - agreement, at least 70 % of 20 outputs (the 9 cloud providers and Qwen3 Q8, list on and off) once normalised: 376 clips, and 1 silent;
  - hand judgments of the 86 clips they split on (75), from context. For example, "Veracruz Seal" then "Hydro Seal" was *varicocele* then *hydrocele*, and "Voxtral Small" was the model being tried that evening.
  - Every answer also takes every output that says it in another form: spacing ("night light"), number words, contractions, "mg/kg".
  - **On the 50 clips with an independent answer, agreement was right 50 times out of 50.**
  - 19 are set aside: 14 non-clinical takes that can't be told from text, the 3 web takes waiting for the owner's ear, and two clinical ones for the owner's ear: `a-20261023-133636-135` ("Anything with Xarelto?", which only Scribe v2 and Medical wrote, with the list) and `a-20261204-200642-168` (*heroin*, or *hernia* before *varicocele* and *hydrocele*?).
- **Clinical or not, labelled by hand:** 225 clinical (what goes into a chart: terms, findings, products, documentation phrases) and 405 other (the owner's chat, smart home, finance, baby care, AI tools, and medical topics talked about rather than charted). The other session's topic labels for `arch1` agree on 336 of the 432 clips both sets share. 82 of the differences are clips it calls unclear, and most of the rest are that definition.
- **Method:** the outputs came from runs already made on the same audio: the other session's archive run (`arch1`, 2026-12-07), the web run (12-06) and the read-aloud runs. 10 clips were run fresh. Scored with `score-web-takes.ps1 -Web <short1>`.
- **No result counts as an empty answer.** Soniox, Deepgram and Chirp 3 report an empty transcript as no result ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)), and Omi refuses one it can't hear (422), so those are scored as empty. Zoom's server errors are left out.

| Run | List on: all 630 | Clinical 225 | Other 405 | No list: clinical | Median ms |
|---|---|---|---|---|---|
| Google Chirp 3 | 87.0 % | **94.7 %** | 82.7 % | 80.9 % | 658 |
| Soniox v6, strict + medical context | 85.4 % | 94.2 % | 80.5 % | **89.3 %** | 1,939 |
| Zoom Scribe Pro | **93.2 %** | 94.2 % | **92.6 %** | 86.2 % | 995 |
| ElevenLabs Scribe v3 | 92.4 % | 93.3 % | 91.9 % | 77.8 % | 322 |
| ElevenLabs Scribe v2 | 91.6 % | 92.9 % | 90.9 % | 77.8 % | 324 |
| Deepgram Nova-3 Medical | 87.3 % | 91.1 % | 85.2 % | **89.3 %** | 58 |
| Mistral Voxtral Small 3 (preview) | 91.3 % | 91.1 % | 91.4 % | 78.7 % | 458 |
| ElevenLabs Scribe v2 Medical | 91.0 % | 90.7 % | 91.1 % | 82.2 % | 273 |
| What the app pasted at the time | 92.1 % | 90.2 % | 93.1 % | — | — |
| Qwen3 1.7B Q8_0 (local) | 91.0 % | 89.8 % | 91.6 % | 75.6 % | 106 |
| Qwen3 1.7B Q4_K (local, shipped) | 88.3 % | 85.8 % | 89.6 % | 68.9 % | 110 |
| Omi flagship | 88.6 % | 84.0 % | 91.1 % | 79.6 % | 1,330 |

- **Clinical short takes, list on:** Chirp, Soniox, Zoom, Scribe v3 and Scribe v2 are within 4 clips of each other (213 to 209 of 225), which is noise. Scribe v2 Medical is 6 clips behind Scribe v3.
- **Clinical, no list:** Soniox and Deepgram (201 each) hold up. Scribe v3 drops to 175, so it leans on the list more than they do. That's the most robust choice for a word nobody put on the list.
- **Everything else:** Soniox (80 %), Chirp (83 %) and Deepgram (85 %) fall behind Zoom and Scribe (91–93 %).
  - Soniox's misses there lean medical: *urology* for "virology", "clot and Crohn" for "Claude in Chrome", "visit" for "vent".
  - The medical `context.general` it is sent may cause that. Not tested: plain Soniox v6 was not run on this set ([10.1](#101-waiting-on-the-owners-call)).
- **No model wrote *varicocele* or *paraovarian*.** Scribe v3 and Zoom also miss *hydrocele* ("hydroseal", "hydro seal").
- **Clinically different words, list on:**
  - Scribe v3: *Hematochezia* for *hemoptysis* (again), "any coagulation".
  - Soniox: *dysphagia* for *dysphasia*.
  - Zoom: *dysphagia* for *dysphasia*, "ulcerative colitis" for *trichomoniasis*, "alias" for *ileus*.
  - Chirp: "acute bowel ischemia" for *acute blood loss anemia*, *esomeprazole* for *omeprazole*.
  - Scribe v2 Medical: *thromboangiitis*, *bronchitis* (twice), "MVC" for *CBC*, "Qwen3 ASR" for *clindamycin*, "Unsloth knee sprain".
- **Reading it:** one clip is 0.45 % of the clinical column. The key is mostly agreement, checked against the 50 independent answers. The time column is the median over clips run on different days.

**Short phrases (2026-12-07).** Every delivered WhisperInk take under 6 s from the audio archive, 2026-09-23 to 12-06: 1,395 takes, in `ab-corpus\arch1\` ([7.3](#73-other-tools)). The read-aloud session is left out. The set includes 448 of the short-utterance set's archive clips and adds takes of five words and more.
- **The answers:**
  - **Shared clips:** the short-utterance key, for the 448 clips both sets have.
  - **Agreement:** for the other 947, at least 7 of the 10 jurors (the 9 cloud providers and Qwen3 Q8, list on) wrote the same thing, loosely normalised. That settled 754.
  - **Judgments:** the 193 takes the jurors split on were judged from text by subagents. They also took a second look at the 104 agreed answers where two or more jurors wrote something else.
  - **What the second look changed:** 38 answers. 33 accepted another form of the same words, 1 fixed a majority error (*Bayeux tapestry*), and 4 were set aside.
  - **Where meaning overruled the majority:** "newport breathing" → *newborn breathing*, "venus studies" → *venous studies*, SID → *SIDS*.
  - **Scored:** 1,369 takes. 26 are set aside for the owner's ear.
- **Most of the archive isn't clinical.** Labelled from text: 126 clinical, 1,179 everyday (dictation to Claude, messages, home and family) and 90 too short to tell. "Clinical" here is any medical content where medical words matter, including medical questions and talk ("what diagnosis codes", "the radiology tech"), not only text for a chart. The short-utterance set counts only chart text. Five labels were corrected against its labels on the shared clips.
- **Fillers and stutters don't count** ("I mean", "like", "no no"). WhisperInk asks ElevenLabs for clean text (`no_verbatim`), so leaving them out isn't an error. `score-takes.ps1 -Verbatim` counts them.
- **Method:** corpus-cloud's shipping classes, one POST per take, list on and off, one rep, the 9 providers at once; local Qwen3 on the GPU.

| Run | All 1,369, list on | Under 3 s | 3–6 s | Clinical 121 | Everyday | No list: all | No list: clinical | Word errors |
|---|---|---|---|---|---|---|---|---|
| Zoom Scribe Pro | **93.0 %** | **93.1 %** | **92.9 %** | **107** | **93.7 %** | **92.7 %** | **104** | 1.7 % |
| Mistral Voxtral Small 3 (preview) | 91.9 % | 92.2 % | 91.6 % | **107** | 92.2 % | 92.2 % | 100 | **1.6 %** |
| ElevenLabs Scribe v3 | 91.7 % | 91.4 % | 91.9 % | 105 | 92.4 % | 89.8 % | 89 | 2.1 % |
| ElevenLabs Scribe v2 | 91.3 % | 90.0 % | 92.5 % | 106 | 91.6 % | 90.8 % | 94 | 2.4 % |
| ElevenLabs Scribe v2 Medical | 90.8 % | 89.6 % | 91.9 % | **107** | 91.0 % | 90.5 % | 100 | 2.5 % |
| Omi flagship | 90.7 % | 90.5 % | 90.9 % | 96 | 91.7 % | 90.7 % | 96 | 1.9 % |
| Qwen3 1.7B Q8_0 (local) | 90.4 % | 90.3 % | 90.5 % | 99 | 91.3 % | 89.6 % | 91 | 2.6 % |
| Qwen3 1.7B Q4_K (local, shipped) | 87.9 % | 88.5 % | 87.4 % | 94 | 88.7 % | 86.1 % | 85 | 3.1 % |
| Deepgram Nova-3 Medical | 84.1 % | 84.2 % | 84.0 % | 96 | 84.8 % | 83.8 % | 94 | 4.0 % |
| Google Chirp 3 | 83.6 % | 84.4 % | 83.0 % | 97 | 84.0 % | 82.1 % | 87 | 3.7 % |
| Soniox v6, strict + medical context | 81.1 % | 81.3 % | 80.9 % | 99 | 81.1 % | 81.1 % | 96 | 5.1 % |

- **The same order as the short-utterance set.** Zoom, Mistral Small 3 and the ElevenLabs models lead at 91–93 %, and Deepgram, Chirp and Soniox trail at 81–84 %. The gap is on everyday speech: names, products, tech words.
- **Clinical, list on:**
  - Zoom, Mistral, Scribe v2 Medical, Scribe v2 and Scribe v3 are within 2 takes of each other (105–107 of 121), which is noise. Soniox has 99 and Chirp 97.
  - Scribe v2 Medical is level on clinical phrases: 62 of the 69 at 3–6 s, the most. Its weakness is the single word: 45 of 52 under 3 s against v3's 46, and the short-utterance set.
- **Without the list, Scribe v3 falls from 105 to 89 clinical**, as on the short-utterance set. Zoom (104), Mistral and Medical (100) hold up.
- **Extra words at the start.** WhisperInk's recording starts 400 ms before the key press, and some systems write what was said then. They'd be pasted, so they count. Soniox did it on 17 takes, Scribe v2 Medical 14, Scribe v2 9, Deepgram 7, Scribe v3 5, Chirp 4, Zoom 3.
- **Clinically different words, list on, found by the judges:**
  - *cefuroxime* (Deepgram) and *cefdinir* (Scribe v2) for *cefpodoxime*; Chirp, Scribe v3 and Mistral got it;
  - Deepgram, *hematochezia* for "hematoma blocks";
  - Chirp and Soniox, "water" for *lido*, twice;
  - Scribe v2 Medical, "DKA" for "daycare".
  
  Only the ElevenLabs models spelled *Vashe*.
- **Reading it:** one take is 0.8 % of the clinical column. The key is agreement plus judgment from text, without audio, so a mistake every system shares survives.
- **Why Soniox and Chirp tie for the top of the short-utterance table's clinical column and sit lower here.** That column is mostly browser takes (132) and read-aloud lines (53), which is where those two do best: on the read-aloud lines Chirp got 53 of 53. Only 38 of its clinical clips are archive takes. This one is all archive takes through WhisperInk's mic, pre-roll included. Both tables reach the same conclusions: Scribe v3 is within noise of the best with the list and leans on it without one, and Soniox trails on everyday speech.

**How list length behaves**, which differs by provider:

| Behaviour | Providers | Effect of a long list |
|---|---|---|
| Ignored | Smallest.ai, Cohere, Voxtral 4B, and Parakeet below a boost of 8 | Wasted |
| Dilutes | Qwen3, Voxtral 3B | Qwen3: a 40-term list still fixed 5 of 6, and so did 249 terms (09-28), which lost *ureterolithiasis* on the clip alone and cost ~70 ms a clip. Adding one term ("Qwen3-ASR") to the 21 changed nothing on the clips, and fixed "Quin three asr" in a take of the owner's. Voxtral 3B: one term fixed *ureterolithiasis*, the 19- and 21-term lists didn't |
| Degrades | Reson8 | Worse transcripts, per upstream and measured: the 17-term list turned *hematochezia* into *hematemesis* |
| Costs | ElevenLabs | Over 100 terms, a 20 s billing floor per take |

Keep the shared list tight when a specific term matters.

## 4.4 ElevenLabs (Scribe v2, Scribe v2 Medical)

- **Request** (`HttpTranscriber`, gated on `ApiProvider.IsElevenLabs`, i.e. `xi-api-key` auth or an `elevenlabs.io` host). It mirrors what elevenlabs-web runs in production:
  - `model_id`;
  - `language_code` (omitted for `auto`; a bare `language` returns 422);
  - `temperature=0` unless configured;
  - `diarize=false` and `num_speakers=1`;
  - `timestamps_granularity=word` (feeds `TranscriptCoverage`);
  - `tag_audio_events` (sent explicitly because the API default is true) and `no_verbatim`;
  - keyterms.
  
  String fields come before the file part.
- **Auth resolution.** A blank `AuthHeaderName` on an ElevenLabs host resolves to `xi-api-key`, a blank model field to `model_id`, and the bias mechanism to keyterms (`ResolvedAuthHeaderName` and friends). A hand-added entry used to send Bearer and get 401.
- **Cleanup.** elevenlabs-web's `cleanTranscript`: pause ellipses and line breaks become spaces, space runs collapse, no space before punctuation (`HttpTranscriber.CleanElevenLabsText`).
- **Streamed upload** by default ([3.6](#36-cloud-connections-and-the-streamed-upload)): chunked raw PCM with `file_format=pcm_s16le_16`.
- **Medical** (`scribe_v2_medical`): GA 2026-09-11, same price, batch only. ElevenLabs claims 35% fewer clinical errors. It returns word timing.
- **Scribe v3** (`scribe_v3`, released 2026-07-01): the same endpoint, fields and $0.20/h as v2, plus `numbers_format` (not sent) and `secondary_language_codes`. There is **no batch v3 Medical**; ElevenLabs' only medical v3 is realtime and agents-only. The owner switched the desktop's `elevenlabs` entry to it in the settings dialog on 2026-12-06 (17:26), and it has been the active provider since; `CreateDefaults()` still ships v2. In the app it streams like v2: 207–310 ms after release on that evening's first four takes. Measured the same day (`corpus-cloud elevenlabs-v3`, the app's real request, one rep; [4.3](#43-context-biasing)):
  - **Real dictations:** 2.0 % with its keyterms, 2.4 % without (Scribe v2 1.4 / 1.7 %; Medical is the reference). With the list every difference is style ("we'll" for "will", an article, "cc's"). Without it, *hematemesis* became *hemoptysis* on the one-word take.
  - **Read-aloud set:** 1.2 % with its keyterms (19 errors; v2 Medical 16, v2 17), 4.3 % without (v2 4.3, Medical 3.6). No text for the three non-speech takes.
  - **Each model has its own clinically opposite word**, deterministic over 3 reps on 2026-12-06. v3 with the list writes ***Hematochezia* for the one-word *Hemoptysis*** (A16; without the list it garbles it), and "Hemerocasia" for *hematochezia* (A02). v2 Medical writes ***hyperglycemic* for *hypoglycemic*** at a glucose of 48 (E03) and "Nepinephrine" for *epinephrine* (D12), which v3 gets right, as it does "Pleural effusion" (A22). v3's misses are one-word takes of blood-related terms; in sentences it made none.
  - Verdict: within a few words of v2 and v2 Medical, with different failure points. Neither is clearly safer.
- **Realtime** (`scribe_v2_realtime`) was evaluated and is unfit: keyterms are capped at 50 terms of ≤20 characters, ElevenLabs says batch is more accurate, it costs more, and there's no medical variant.
- **Routing.** Served from `x-region: us-central1` through Google's front end. `api.us.elevenlabs.io` only opts out of global routing and gains nothing here. Residency hosts are Enterprise-only.

## 4.5 Deepgram

- **Request** (`DeepgramTranscriber`): one POST to `api.deepgram.com/v1/listen` with the WAV as the raw body (`audio/wav`) and `Authorization: Token <key>`.
  - Options go in the query: `model`, `smart_format=true` (baked in), and `language` (omitted for `auto`).
  - Transcript: `results.channels[0].alternatives[0].transcript`.
- **Biasing**: repeated `keyterm` params (≤100) on Nova-3, legacy `keywords` on older models.
- **`DeepgramExtraParams`** passes anything else into the query, config only. Reserved keys: `model`, `smart_format`, `language`, `keyterm`, `keywords`.
- **`deepgram-medical` ships with no extra params on purpose.** A live A/B on clinical clips rejected every calibration knob for text pasted straight into a chart:
  - `dictation=true` stripped the final period and downcased `CT` to `Ct`. It is *not* reserved, so an opt-in passes through;
  - `measurements` risks ISMP-banned unit abbreviations;
  - `numerals` turned "cranial nerve two" into "2";
  - `filler_words` isn't supported on Medical;
  - `paragraphs` is covered by `smart_format`.
- **Quirk:** the API reports `arch: nova-3` for `nova-3-medical`. That's expected, not a fallback.

## 4.6 Soniox

No synchronous endpoint, so each take is a job on `api.soniox.com/v1` (Bearer), in `SonioxTranscriber`:

1. `POST /files`;
2. `POST /transcriptions` (`BuildCreateBody`) with:
   - `model` and `file_id`;
   - `language_hints` (omitted for `auto`), plus `language_hints_strict: true` when it's a single language (since 2026-12-06, at the owner's request: Soniox then transcribes only in that language; with two or more listed it isn't sent, since Soniox calls restriction robust only with one);
   - `context.general`, two key/value pairs (`domain: medicine`, `setting: clinician dictating clinical notes`; since 2026-12-06), which Soniox documents as steering toward the domain's vocabulary;
   - `context.terms`: the shared list, ≤100;
3. poll `GET /transcriptions/{id}` every 400 ms;
4. `GET …/transcript`, whose `tokens[]` are concatenated because each carries its own spacing.

A `finally` best-effort DELETEs the job and the file, each with its own 10 s budget, since the take's token may already be cancelled.

- **Model:** `stt-async-v6` since 2026-12-06 (`ApiProvider.SonioxModel`). Soniox removes `stt-async-v5` on 2026-12-15 and routes its requests to v6 from then on, so `RepairSupersededDefault` moves a config still naming v5 to v6. v4 was removed 2026-06-30. It's a config value.
- **v6 writes spoken punctuation commands as words** ("period" stays "period"), per Soniox's notes. Nothing here dictates punctuation, so it doesn't matter for this owner.
- **Not sent:** diarization, language identification, translation, webhooks, `context.text`. Context is capped at 8,000 tokens in all.
- **Measured 2026-12-06** (`corpus-cloud soniox,soniox-v6,soniox-v6-strict,soniox-v6-general,soniox-v6-both`, the shipping class, one rep each; [4.3](#43-context-biasing)):
  - **v6 against v5.** Real dictations: 3.4 % with the list for both, 2.7 against 3.7 % without, at 1.1 s a take against 2.0 s. v5 heard "bloody stool" as "body stool" in a list of symptoms the patient denied; v6 gets it right, and writes "Mallory-Weiss terrors" for *tears*. Read-aloud set: **2.5 against 3.6 %** with the list (Zoom's level; every shared-list term right), 3.4 against 5.4 % without. v6's clinically different words there: *dysphagia* for *dysphasia* (E17), "prostatic joint infection" for *prosthetic* (B30), "mepinephrine".
  - **Strict English and the medical context change little.** On the real takes, strict, context and both together all made v6's 10 errors with the list; without it, context made 12 against 8. On the read-aloud set, with the list: plain 42 errors, context alone 42, strict alone 43, both 45; without it 56–57 for all four. Strict alone changed 5 of 284 transcripts, both together 19, so the context does most of what little changes. The changes cut both ways: it fixed *labetalol*, *ascites* and *pleural effusion* without the list, and misspelled *hematochezia* once with it ("Hematchezia"). No opposite-meaning word appeared or went away.
  - **Non-speech takes:** nothing written for all three, in every variant. The transcriber reports that as a failed request ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)), so in the app a cough that passes the silence gate gets "Failed — saved ↻" on Soniox rather than "No text! Saved ↻" (both Error, both kept).
- **Rate limit:** an organisation-wide cap on async requests per minute answers HTTP 429 (`limit_exceeded`). One take at a time never reached it; seven corpus runs at once (each polling every 400 ms) did, on 2026-12-06. A 429 fails the take, which stays journaled.

## 4.7 Google Chirp 3

`GoogleChirp3Transcriber`: STT v2 with OAuth from a **service-account JSON** (the `ApiKey` field holds a path to the file or its raw contents; it's not an API key).
- Base64 audio in a JSON body; bias terms go in inline `adaptation.phraseSets`.
- `BaseUrl` picks the region (`us-speech.googleapis.com` or `eu-…`).
- It has its own 30 s `HttpClient`: the sync API refuses audio over ~60 s, and it logs a warning above that. So it gets no pre-warm and no shared-pool benefits.
- The phrase list is capped at 1000 (`[chirp3] bias list truncated`).
- Pasting an `AIza…` API key fails at construction with `invalid JSON: 'A' is an invalid start of a value`.
- HTTP errors are logged as `GoogleChirp3 HTTP <code>: …`. They used to go to stderr and vanish; `9e745c7` fixed that.

## 4.8 Modulate (rejected, kept in code)

`ModulateTranscriber`: a multipart POST whose audio part is named `upload_file`, with the filename ending in `.wav` because the format is validated by extension. Auth is a bare `X-API-Key`, and the transcript is top-level `text`.

**The model is the endpoint path.** The three presets differ only by URL, and the transcriber derives the field set from it:

| Variant | Fields sent |
|---|---|
| Multilingual | `speaker_diarization=false` (the default is true), `language`, and `config.custom_terms` |
| English Fast | `upload_file` only |
| Multilingual Fast | `language` |

- The paths are `public const` on `ModulateTranscriber` and presets are built from them, so they can't drift.
- Every enrichment signal is off. `pii_phi_tagging` would paste entity tags into the chart.
- There is deliberately no passthrough.
- Auth failures are 401 on Multilingual Fast and 403 on the others; `DescribeError` names the cause.

## 4.9 Smallest.ai

`SmallestTranscriber`: raw-body POST to `https://api.smallest.ai/waves/v1/stt/`. The **trailing slash is required**. Bearer auth, query-param options, transcript at top-level `transcription`. `model` is a real query param (`pulse-pro` / `pulse`).

**`language` can kill every take, so it is always sent explicitly:**
- Pulse Pro accepts only `en`, and anything else is coerced to it.
- On Pulse, an omitted language falls back to `multi`, which is region-gated (400 `LANGUAGE_NOT_ENABLED_IN_REGION`). So `auto` maps to `multi-eu`, which is verified enabled.
- The real enum has 46 codes; the docs list 26.
- `DescribeError` surfaces `error_code`.

**Also:**
- **No biasing field exists.** The transcriber logs the ignored count on every take.
- All enrichments are off. `redact_pii`/`redact_pci` would paste `[FIRSTNAME_1]` tokens, and `webhook_url` would return no transcript.
- **Content is retained by default.** The opt-out header is Enterprise-only.

## 4.10 Reson8

`Reson8Transcriber`: raw-body POST to `https://api.reson8.dev/v1/speech-to-text/prerecorded` with `Authorization: ApiKey <key>`, a third auth scheme alongside `Token` and Bearer. Query-param options, top-level `text`. Errors are RFC 7807 `problem+json` with a lowercase `code`.

- **One preset.** There's no `model` param; the customization axis is `custom_model_id` (up to 50,000 phrases, built in their console).
- **Language:** auto-detect means *omitting* the param.
  - Only 10 languages are supported (`de en es fr fy it nl pl pt sv`), so `ResolveLanguage` drops unsupported codes, some of which WhisperInk's dropdown offers (`ja ko zh ru ar hi`), and logs it.
  - The preset pins `en`, because detection is unreliable on short utterances.
- **`Reson8ExtraParams`** passthrough, worth using for `custom_model_id`, `filler_mode` and `patterns`. Reserved keys: `language`, `phrases`, `encoding`, `sample_rate`, `channels`. The last three are reserved because we post a full WAV: declaring raw PCM would make the header play as noise.
- **Proof so far:**
  - `_scratch/reson8/` checks 53 wire-format properties against a local listener.
  - `run-clips.ps1` ran the six clips live on 2026-08-29 (CSV in `results\`), with the results in the clips table in [4.3](#43-context-biasing).
  - It's the provider where list length matters most: a tight list helped, a long one hurt.

## 4.11 Mistral, OpenAI, Cohere cloud

All three go through `HttpTranscriber` on OpenAI-style multipart.

**Mistral** (Voxtral Mini Transcribe 2), set up and measured live on 2026-09-29 (`_scratch\mistral\mistral-probe.ps1`):
- **Request:** `model=voxtral-mini-2602` (pinned; `voxtral-mini-latest` gave identical text that day, and `RepairSupersededDefault` moves a config off `latest`), `language=en`, `timestamp_granularities=segment`, one `context_bias` field per term, the WAV last. Bearer auth. No temperature: 0 gave identical text.
- **`context_bias` rules, found live:** a term with a space or a comma fails the **whole request** (400, code 3051), so `MistralContextBias` writes a phrase with underscores (`Algidex_Ag`, as Mistral's docs write `American_people`); ≤100 terms. Until that fix every take with the owner's list would have failed.
- **Timestamps make the list work.** With `timestamp_granularities=segment`, the list fixed *ureterolithiasis* on the clip alone 3 times in 3; without, 0 in 3 ("ureter with ISIS"), the rest identical. The docs say timestamps can't be combined with `language`; the API takes both. Word granularity dropped a comma. The last segment's `end` feeds the incomplete-transcript check; `usage.prompt_audio_seconds` doesn't (it came back short of the audio, 3 for 4.0 s and 109 for 110.9 s, and may leave silence out).
- **Response:** `{model, text, language (null), segments[], usage, finish_reason}`; the text is trimmed.
- **Not streamed.** A chunked upload with an open-ended WAV header was accepted, but time is mostly fixed server overhead (a 4–6 s clip 0.7–1.3 s, the 32 s take 1.1–1.7 s, 111 s in 1.5 s), so streaming the upload would save little.
- **Six clips (2026-09-29):** 6/6 with the list and timestamps; *hematochezia* ×2 right natively; controls right; room tone empty (no invented text, no list recital); the 111 s take 6/6 *hematochezia* and 3/3 *ureterolithiasis*.
- **Read-aloud set (2026-09-29, `corpus-cloud mistral --wav <script2 wav>`, the shipping request, one rep):** 5.2 % WER with the shared list (6.1 % on takes under a minute, 2.6 % on the two long ones), 7.3 % without; 89/139 clips perfect; shared-list terms 61/64, Scribe-only terms 90/130; nothing written for the three non-speech takes; median 0.41 s. Fourth of the cloud providers, behind Scribe (1.0 %) and Soniox (3.6 %), just ahead of Deepgram Medical (5.7 %) and Omi (5.8 %) ([4.3](#43-context-biasing)). With the 85-term recommended list sent instead (`--terms`), 4.4 % and Scribe-only terms 104/130, in-sample like every list chosen from this script.
- **What it gets wrong matters clinically**, in every condition and deterministically: "Expressive dysphagia" for *dysphasia*, "Nepinephrine 0.3 milligram intramuscular for anaphylaxis" for *epinephrine*, "Perineal nerve palsy" for *peroneal*, "We'll bet a little 10 milligram IV" for *labetalol*, "on Dancetron" for *ondansetron*, "hypodermatosclerosis". It got E03's *hypoglycemic* right, which Scribe Medical didn't. **Not a primary for charting**; a working second opinion.
- **Voxtral Transcribe 3 (public preview, measured 2026-12-06).** Two models, `voxtral-small-transcribe-3-0` and `voxtral-mini-transcribe-3-0`, on the same endpoint and request; the underscore `context_bias` rule still holds. The owner set the desktop's `mistral` entry to Small 3 that evening; the shipped preset still pins `voxtral-mini-2602`. Method: `corpus-cloud mistral-small-3,mistral-mini-3` over both corpora, the shipping request, one rep.
  - **Read-aloud set, with the shared list:** Small 3 2.4 % (Zoom's level, against Transcribe 2's 5.2 %), Mini 3 3.3 %. Without it: Small 3 3.6 % on the 137 takes that came back, Mini 3 4.5 %. Nothing written for the non-speech takes.
  - **Real dictations, with the list:** Mini 3 2.0 %, Small 3 3.1 % (Small 3 misses *flatus* and *Foley*).
  - **The shared list causes its clinically different words.** Without the list both models write *dysphasia* (E17), *peroneal* (E12) and *hemoptysis* (E30, E31) correctly. With the 18-term list, both write *dysphagia* for *dysphasia*, Small 3 writes *perineal* for *peroneal*, and Mini 3 writes *hematemesis* (a list term) for *hemoptysis* in both lines. *Dysphagia* isn't on the list: the medical words in the prompt tip it toward the more common word. Transcribe 2 wrote *dysphagia* in every condition, so this is the first Mistral model that gets *dysphasia* right, and only without the list.
  - **Adding *dysphasia* to the list doesn't fix it; it moves the error.** With *dysphasia* added (and with both words added), both models wrote *dysphasia* for E16, which says *dysphagia*, 2 reps of 2 (`ab-corpus\dysph\`).
  - **Speed and failures:** median 0.4–0.9 s a take, but the preview sometimes stalls: 3 takes (5.7, 52.6 and 83.3 s long) ran past their deadlines (22, 38 and 48 s), which the app would report as "Timed out — saved ↻". The other cloud providers had none that day.
  - Verdict: much better than Transcribe 2 overall, and still not a primary. With the list it makes the swaps above; without it, more errors elsewhere. Preview models can change without notice.
- **Privacy:** Mistral keeps API inputs 30 days for abuse monitoring unless zero data retention is granted (paid plans, by written request). The owner has a BAA with every provider in use (2026-10-30); none of them shows on a provider's public pages, so don't take a missing public BAA as a reason to hold a provider back.
- **OpenAI** `whisper-1` gets a "Glossary: …" prompt and temperature 0.
- **Cohere Transcribe v2** needs string fields before the file (a hard 4xx otherwise), temperature 0.1, and **has no biasing field**. The old `cohere_terms` was a phantom the server silently dropped.

## 4.12 Local presets (CrispASR)

Each local preset runs its own `crispasr.exe --server` on its own port ([Part 5](#part-5--local-asr-crispasr)). The notes that matter when choosing or changing one:

- **`qwen3-asr-1.7b-local`:**
  - **60 s pieces** (`LocalExtraParams` `chunk_seconds=60`; `RepairSupersededDefault` adds it to a config whose Qwen3 entry has no extra params), **and a longer take is cut by WhisperInk at its own pauses** into pieces that each hold speech ([5.3](#53-how-whisperink-runs-it-crispasrservertranscriber)). In the server's default 30 s pieces a take over 30 s could end in a piece of silence, which Qwen3 filled with the whole bias list ([4.3](#43-context-biasing)). Both 2026-09-24/25.
  - The glob is pinned to `qwen3-asr-1.7b-*`, so a future 0.6b can't hijack it.
  - The backend hint `qwen3-1.7b` is pinned to document intent (auto-detect gives `qwen3`).
  - Native punctuation and casing, so no punctuation model.
  - The terms are spliced into the ChatML system turn as "The following words may appear in the audio: …". Upstream has no per-request "verbatim context" field.
- **`parakeet-rnnt-local`:**
  - It emits no punctuation, so `LocalPuncModel="fullstop"` (FireRedPunc, server-side) restores it.
  - `-t` is capped at `Min(8, ProcessorCount)`.
  - With v0.8.30, RNNT plus punctuation got 2.3× faster (749 → 325 ms).
- **`parakeet-local`** (TDT 0.6b):
  - The glob `parakeet-tdt-*` is pinned because `parakeet-*` would match RNNT first.
  - The boost trie never flipped a hard term. ≥8 garbles, so `HotwordsBoost` is off (null = server default 2.0, inert). On 2026-09-28 the 21-term list changed none of 24 transcripts at the default boost, and none of 22 at 5, the boost this desktop's config gives `parakeet-local`; RNNT, Orukeet and Ultra were the same at the default. In practice Parakeet ignores the list.
  - Its GGUF (v3) predates the `parakeet.xscaling` key, and every CrispASR before v0.8.38 took a missing key as true, scaling the encoder input by 32 before layer 0. Upstream's stage diff against NeMo: cos 0.594 at the encoder output, 0.99995 once fixed (`e82b8bbf`). v0.8.38 takes a missing key as false and says so in the server output (`GGUF has no parakeet.xscaling key - assuming false`); `CRISPASR_PARAKEET_XSCALING=1` would restore the old behaviour. Orukeet and Ultra record the key as false and RNNT 1.1b as true, so only this model changed (2026-09-28).
- **`cohere-local-q6k` / `cohere-gguf-server`:**
  - The backend hint `cohere` is required (metadata doesn't auto-detect).
  - `cohere-gguf-server` pins `cpu` (`-ng`), port 8766.
  - Biasing is byte-identical on and off.
  - A June experiment conditioning Cohere's decoder on a prompt ("Route B") worked once and then broke controls. It's shelved.
- **`voxtral-local` / `voxtral4b-local`:**
  - Upstream treats the 4B realtime checkpoint as a separate backend (`voxtral4b`).
  - Only the 3B splices hotwords. It puts them between `lang:en` and `[TRANSCRIBE]`. The Voxtral paper says transcribe mode was trained with no text prompt at all, so the model never learned to read this.
  - **The 3B's tokenizer emitted token ids past the model's vocabulary** on CrispASR v0.8.30 through v0.8.37 (`src/voxtral.cpp`, [10.2](#102-known-bugs-found-in-the-2026-09-23-audit)), so a list containing such a word ("epigastric") broke every take. Fixed in v0.8.38 (`5433cb0d`), deployed 2026-09-28: the full 21-term list now transcribes normally. `_scratch\biasing\_tekken_ids.ps1` still shows which terms reach the tail of the vocabulary, for testing another binary.
  - The same fix moved the 3B onto the shared mistral-common pre-tokenizer, which splits prompt text into tokens differently. Its no-list transcripts of the clips and the joined takes were byte-identical before and after (2026-09-28).
  - The 3B decodes long audio in one pass (the encoder works in 30 s windows, then one LLM decode over all of them), so the rest of the take is context for every word in it ([4.3](#43-context-biasing)).
- **`granite-local`:**
  - `granite`, `granite-4.1` and `granite-4.1-plus` are one code path; plus is detected from the GGUF.
  - The glob is pinned to the plain 2B (`granite-speech-4.1-2b-q*.gguf`), and `RepairSupersededDefault` fixes old configs.
  - Upstream's comments suggest the plain 2B might be on the wrong chat template, which could explain the lowercase and paraphrased output. Unverified. v0.8.38 made Granite's prompt token ids match transformers' `apply_chat_template` (`08eec59d`). Re-measured on the clips on 2026-09-28: still lowercase, and the `ureteral_colic` control still rewritten with the list ("ureteroliths"), so it's no more chart-safe than before ([4.3](#43-context-biasing)).

## 4.13 Omi Health

`OmiTranscriber`: an OpenAI-style multipart POST to `https://api.omi.health/v1/audio/transcriptions` with Bearer auth (docs: `docs.omi.health`). Two presets on one endpoint, differing only by the `model` field:
- **`omi-medical`** (`omi-medical-1`): the flagship. It takes the shared list as `vocabulary`.
- **`omi-medical-edge`** (`omi-medical-edge-1`): the open Omi Med STT v1 weights, hosted ([10.1](#101-waiting-on-the-owners-call)). English only, with no `vocabulary` (a 400) and no language detection.

**Why it isn't an `Http` provider:**
- The default `response_format` is `diarized_json`, not `{"text": …}`, so the transcriber sends `json`, or `verbose_json` when it sends a list (for the audit, below).
- `vocabulary` is a JSON array string, which no `HttpTranscriber` mechanism produces.
- Audio over 60.000 s is answered **202** with a job envelope instead of text. The transcriber long-polls `poll_url?wait=20&include_result=true` until `succeeded` or `failed`, reading `result.content`, or `result.download_url` when the result is over 4 MiB. The key goes only to Omi's hosts, never to a signed storage link. Without this, every take over a minute would fail. Omi's v1 has no job cancellation, so a take that hits its deadline just stops polling.

**Language.** Both presets pin `en` at the owner's request. For the flagship, `auto` means omitting the field (dominant-language detection). Edge always gets `en`.

**Errors.** Every error is `{"error": {"code", "message"}}`, logged as `[omi] HTTP <status>: [<code>] <message> (<hint>) request <x-request-id>`. On 429 or 503 (capacity: Edge yields to the flagship), the first POST is retried once when `Retry-After` is 3 s or less. Anything else fails the take, which stays journaled. Empty text comes back as `""`, not as a failure.

**Cost and data.**
- 25 audio-hours a month are free across both models, then $0.10/h (Edge) and $0.29/h (flagship batch). There's no per-request minimum like ElevenLabs' 20 s over 100 keyterms.
- Processing is in the EU (eu-central-1). Uploaded audio is deleted once processed. A job's result is kept until the expiry set in the console (24 h default, 1–72 h).
- **For patient audio, Omi asks for its self-serve BAA to be signed in the console first.** A GDPR DPA is accepted at signup.

**Proof so far.** Harness section 1c (20 checks against the fake server): the field set, vocabulary, Edge's limits, the job flow, the result-link host rule, errors, the retry and the deadline. Live (2026-09-28, `omi-live`, 25/25 checks): every take came back, and the 111 s take went through a job (4.7–8.1 s after upload). The accuracy is in the clips table ([4.3](#43-context-biasing)).

**Revision, later the same day: on real dictation the flagship is a credible second opinion.** On 16 of the owner's own takes ([4.3](#43-context-biasing)) it scored 2.4 % WER with the list, second only to ElevenLabs and ahead of the best local model, with all 9 listed terms right. Without the list it scored 3.7 % and wrote *hematochezia* as "haematemesis". Edge scored 7.5 %. The list dependence and the long-take list drop below still stand, and the longest of those takes was 52 s, so the drop wasn't exercised. Whether that earns it a place is the owner's call ([9.2](#92-decided-against-dont-re-propose-without-new-evidence)).

**Verdict on the six scripted clips (2026-09-28): not for charting.**
- **The flagship drops the list on long takes; WhisperInk now says so.** On `long_3x_six` (111 s) with the 18-term list, Omi's own audit (field `vocabulary`) reported `"safety_fallback": true`: "hinted output was not retained; safety fallback returned the plain transcript". All 18 terms were dropped, and the plain transcript wrote *hematemesis* for every *hematochezia*, in lowercase. It did the same on all three runs that day. On a 5 s clip the same list was prompted and applied.
  - **The warning (2026-09-28):** `OmiTranscriber` implements `ITranscriptWarning`. It reads the audit and sets a warning on `safety_fallback`, or when none of a sent list was prompted. The app then delivers the text with the Warn cue, "⚠ Check the text!" and a balloon, and keeps the take as `unchecked` for a retry ([2.3](#23-outcomes-and-what-the-user-hears)). Verified live with `omi-live long`.
  - **Why `verbose_json` with a list:** an inline answer carries the audit in plain `json` too, but a job's (a take over 60 s) carries only `text` and `model_build`, so the audit needs `verbose_json`. Without a list the transcriber asks for plain `json`.
  - `application_status` reads `partial` even on a right transcript, so it isn't used.
- **Without the list** it wrote *haematemesis*, the clinically opposite term, for *hematochezia*.
- **With or without the list** it broke the `ureteral_colic` control.
- **Edge**, the open model, is no better than Parakeet v3 on the hard terms, so it isn't worth running locally ([10.1](#101-waiting-on-the-owners-call)). It was also slow, at 0.7–2.1 s a clip (4.1 s for the first).

## 4.14 Zoom Scribe

`ZoomScribeTranscriber`: Zoom AI Services' speech-to-text (the "Scribe API" on Zoom's Build platform; **not** ElevenLabs Scribe), in Fast mode: one synchronous `POST https://api.zoom.us/v2/aiservices/scribe/transcribe` per take, transcript in the answer. Live mode is WebSocket captions (realtime, decided against, [9.2](#92-decided-against-dont-re-propose-without-new-evidence)); Batch, the only asynchronous mode, is a job that reads files from S3 and writes its results back there. One preset, `zoom-scribe` ("Zoom Scribe Pro"). The key is a Platform Studio API key (platform.zoom.us → Credentials → API keys), sent as Bearer (Bearer also takes a Zoom JWT; `x-api-key` works too). 20¢ an audio-hour standard, 35¢ Pro, no per-request minimum.

**The request, as measured live on 2026-10-30** (`_scratch\zoom\zoom-probe.ps1`), not as documented:
- **Multipart works, and is what's sent:** a `config` field holding the JSON settings, then the WAV as `file`. It's undocumented. The docs offer only a JSON body whose `file` is a URL or a `data:audio/wav;base64,…` URL; that's a third bigger, and the transcriber falls back to it once if Zoom ever refuses the upload (a 415, or a 400 `UNSUPPORTED_CONTENT_TYPE`, `CODEC` or `UNSUPPORTED_MEDIA`).
- **The documented 2 MB cap on a data-URL body isn't enforced:** a 111 s take went as 4.7 MB. A raw WAV body is refused (400 `CODEC`), and so is base64 without the `data:` prefix (400 `UNSUPPORTED_MEDIA`).
- **`language` must be a locale:** `en` is a 400 `UNSUPPORTED_LANGUAGE`. The dialog's 13 two-letter codes are mapped (en → `en-US`, es → `es-ES`, …); `auto` becomes `language_detection: {mode: once}` with no model (Zoom refuses a model with `once`); a non-English language drops the English-only model and lets Zoom pick.
- **`config`:** `language`, `model`, `segmentation_mode: none`, `word_time_offsets: true` (feeds the incomplete-transcript check, [3.5](#35-reliability-never-lose-a-dictation)) and `vocabulary.phrases` (≤100). Nothing else:
  - **Zoom's voice-activity detection is off, because it deleted a first word; an empty answer is asked for again with it on.** With `segmentation_mode` at its default `auto`, "**Naloxone** 0.4 mg IV with improvement in his respiratory rate" came back as "0.4 milligram IV …", with or without the list, 3 times in 3; with `none`, right 3 in 3 (read-aloud line D11, 2026-10-30). `none` also fixed "Maller-Weiss" and "Algidex AG". But `none` returned **nothing** for three 2.7–3.1 s takes that `auto` got right ("Positive CVA tenderness", "The patient is a 16 year old male", the same with 60), also 3 in 3, and wrote Q02 with British spellings and numbers as words ("one centimetre … tunnelling at six o'clock"). Zoom is deterministic per setting, so this isn't noise. The two settings fail on different takes, and off fails visibly (empty), so: off first, and on once more when the answer is empty. Scored from the two full runs (both deterministic), off-then-on matched the better setting on each corpus (table below). A real two-sentence take on 2026-10-30 (5.55 s, speech from 1.2 s) lost its whole first sentence with detection on, and kept it with detection off, where Scribe Medical agreed. So text that came with detection on, from the retry or from a long take that can't be cut, is delivered with the Warn cue, "⚠ Check the text!" and the take kept as `unchecked` (`ITranscriptWarning`). With the list on, as the app sends it, that's 3 of the read-aloud set's 139 spoken takes (A10, E25, E26; live through `corpus-cloud`, each warned, and D11 not). X01–X03, the non-speech takes, are retried too and come back empty, so they have nothing to warn about.
  - **Takes over 29 s are cut here.** Zoom refuses `none` for 30.0 s of audio or more (29.96 s accepted, 30.16 s refused: "Raw data size exceeds max audio segment duration after disabling VAD"). So `LocalTakeSplitter`, the cutter the Qwen3 preset uses ([5.3](#53-how-whisperink-runs-it-crispasrservertranscriber)), cuts a longer take at its own pauses into pieces of at most 29 s that each hold speech. The pieces go out at once, so a long take costs about one request's time, and their texts are joined in order. One failed piece fails the take. A long take with nothing to cut at (no speech found, or not 16-bit mono) goes out whole with Zoom's detection on, since `none` would only be refused. Logged as `[zoom] 69.8 s take sent in 3 pieces cut at pauses (28.6 + 28.8 + 12.4 s)`.
  - **Text Polishing is never asked for.** It's an LLM rewrite ("condense unnecessarily verbose speech", "reorganize spoken thoughts"): the post-processing ruled out for clinical text ([9.2](#92-decided-against-dont-re-propose-without-new-evidence)).
  - Diarization, channel separation and the profanity filter stay off.
- **The response:** `{request_id, duration_sec, result: {text_display, segments: [{id, start, end, channel, speaker, text, words: [{word, start, end}]}]}, model, metrics, usage: {input_units (seconds), …}}`. Punctuation comes back as its own zero-length "word", which the coverage check skips. Errors are `{code, reason, message, metadata}`, logged as `[zoom] HTTP 400: [REASON] message (hint)`.

**Standard vs Pro, on the six clips at 16 kHz mono (2026-10-30, one rep each):**
- **Both got every clip's term right, with or without the list:** *hematochezia* ×2, *ureterolithiasis*, and the three controls. Only Scribe Medical had done that without a list. Room tone came back empty in every condition.
- **The standard model (`zoom-scribe-en`) deletes words.** It wrote "bright red blood per , consistent with hematochezia" on the clip without the list, and in the 57 s and 111 s takes even with it: *rectum* gone, a comma and a half-second gap where it was, the profanity filter explicitly off. With the list it also wrote "ureterocolic" for *ureteral colic* in the 32 s and 111 s takes.
- **Pro (`zoom-scribe-en-pro`) got both right every time** (3/3 *rectum* in the 111 s take), so the preset ships Pro. Like Scribe Medical, it sometimes drops a final period ("…mild abdominal pain"), and once a mid-text one ("left side He reported").
- **Not measured:** Zoom's `zoom-scribe-multilingual` (ten languages) and `whisper` (36) models, which are for other or mixed languages.
- **Speed:** about 1 s a 4–7 s clip either way (median 995 ms; 0.7–1.2 s), 1.4 s for 57 s, 1.8–2.0 s for 111 s, over a warm connection. Roughly half a second slower than Scribe Medical's streamed 0.25–0.5 s ([2.5](#25-timing-desktop-2026-09-23-scribe-medical)). The upload isn't streamed.

**On the corpora (2026-10-30):** the 16 real dictations and the read-aloud set ([4.3](#43-context-biasing)), through the shipping class (`_scratch\corpus-cloud zoom-scribe`, one rep each). Zoom is deterministic per setting (8 clips × 3 reps each way agreed word for word), so one rep is the answer, and off-then-on could be scored from the two runs before it shipped. The shipped run then reproduced that score exactly, with no retries on the real takes and, on the read-aloud set, 6 with the list and 10 without (each count includes the three non-speech takes).

| Setting | Real dictations, list on / off | Read-aloud, list on / off | "Naloxone 0.4 mg" |
|---|---|---|---|
| Detection on (`auto`, Zoom's default) | 5.1 / 4.8 % | 2.5 / 3.4 % | Drug name deleted |
| Detection off, long takes cut here | 3.4 / 3.4 % | 3.7 / 4.8 % (3 and 7 takes empty) | Right |
| **Off, then on when empty (shipped)** | **3.4 / 3.4 %** | **2.5 / 3.6 %** | Right |

- **Where that places it.**
  - Real dictations: 3.4 % ties Soniox and the local Qwen3, behind Scribe Medical (0, the reference), Scribe v2 (1.4 %), Omi (2.4 %) and Chirp 3 (3.1 %). With 13/16 clips perfect, it's second only to ElevenLabs on that count.
  - Read-aloud set: second only to ElevenLabs (1.0 %), ahead of Soniox (3.6 %), Mistral (5.2 %), Deepgram (5.7 %) and Omi (5.8 %). It scores 2.9 % on takes under a minute and 1.6 % on the two long ones (cut into 3 and 4 pieces). With no list at all, 3.6 % ties Scribe Medical's own no-list score.
- **What it gets wrong.**
  - Mostly wound-care brands from Scribe's own list, which Zoom isn't sent: *Vashe* ("vosh"), *Xtrasorb*, *Drawtex*, *Profore*, *Unna boot*, *Darco*, *Marjolin's*, *serosanguineous*, *epibole*, *Mepilex Border Flex*. That's 114/130 Scribe-only terms, against Scribe Medical's 128 with its own list (112 with the shared list only).
  - Clinically different words, every run: *dysphasia* → "dysphagia" (as Mistral), *ileus* → "alias", "4-0 nylon" → "40 nylon", *pleural* → "plural", *Foley* → "fully" (as most), and one inserted word in a real HPI. Also "haematuria", and on Q02 British spelling with numbers as words.
- **Non-speech takes:** nothing written for all three, with or without the list.
- **Speed:** median 1.0 s a take on both corpora (one POST, not streamed), against 0.42 s for Scribe Medical's POST and 0.25–0.5 s streamed in the app.
- **Re-run 2026-12-06** (after Zoom announced Scribe 2.1 Pro; the model id stays `zoom-scribe-en-pro`): the same shipping request over both corpora gave word-for-word the October text on all 32 real-take rows and 283 of 284 read-aloud rows (the other moved one period to a comma), so the same scores. Whatever 2.1 changed doesn't show on this audio.
- **Verdict: a credible second opinion, not a replacement for Scribe Medical.** It's the best non-ElevenLabs result on the read-aloud set and mid-pack on real dictation, about half a second slower, at 35¢ an hour. A Zoom-only phrase list sent beside the shared one (≤100 together, like `ScribeKeytermsRaw`) would probably close part of the brand-name gap. That's untested ([10.1](#101-waiting-on-the-owners-call)).

---

# Part 5 — Local ASR (CrispASR)

[CrispASR](https://github.com/CrispStrobe/CrispASR) is a ggml-based, multi-backend ASR engine: one `crispasr.exe` runs Parakeet, Cohere, Qwen3-ASR, Voxtral, Granite, Whisper and more. The deployed binary's `--list-backends` shows 131. WhisperInk runs it as a local HTTP server per preset.

## 5.1 Current deployment

- **Desktop:** the prebuilt release **v0.8.59** (git `c7c452ce`, built 2026-12-11), CUDA asset (SHA-256 `ad27af31…`, as GitHub publishes it), deployed 2026-12-13 20:20 into `%APPDATA%\.WhisperInk\cohere-gguf\` with `scripts\update-crispasr.ps1 -Tag v0.8.59 -Zip …`, from the zip that was A/B'd ([5.2](#52-updating-prebuilt-releases-the-normal-path)). It replaced v0.8.38 (git `5592ede8`, deployed 2026-09-28), at the owner's request, to run Cohere Transcribe 2 ([4.3](#43-context-biasing)).
  - It's a release artifact, so there are **no local patches** on the binary. The ggml-blas PkgConfig patch in the sibling clone only matters for source builds.
  - `--version` lists its CUDA archs: `60/61/70/75/80/86/89/90/120`, so sm_86 (the 3090s) is covered. CUDA toolkit 12.8; the CUDA runtime DLLs are byte-identical to v0.8.38's. The DLL set is the same ten files.
- **Never deploy a GPU release older than v0.8.30.** Every Windows CUDA build through v0.8.29 was compiled `-march=native` on an AVX-512 runner and dies with `SIGILL` on other CPUs (upstream #374).
- **What v0.8.31–v0.8.38 changed for WhisperInk.** Through v0.8.36, nothing that touched biasing. v0.8.31 added a CUDA-13 package. v0.8.36 fixed a command injection in the server's ffmpeg fallback (`6409647a`), which WhisperInk's WAV uploads never reach. v0.8.38 (2026-09-28) changed four of WhisperInk's local models:
  - #472's fix (`5433cb0d`): Voxtral 3B's vocabulary bound, and the 3B moved to the shared pre-tokenizer;
  - #471's fix (`ee38c7a5`): a server-cut slice with no speech in it is dropped. `CRISPASR_ENERGY_SILENCE_GATE=0` restores the old behaviour;
  - `08eec59d`: Granite's prompts tokenized the way transformers does, and Qwen3's pre-tokenizer corrected for a few whitespace cases (upstream: "normal prompts unchanged");
  - `e82b8bbf`: a Parakeet GGUF without `parakeet.xscaling` is taken as false, which changes `parakeet-local` ([4.12](#412-local-presets-crispasr));
  - `70fb1a62`: transformers-style semantics when beam search runs. WhisperInk's presets decode greedily, so it doesn't apply.
- **v0.8.39–v0.8.43: read on 2026-10-13, not deployed, nothing to gain.** 843 commits. By file hash, v0.8.43's Voxtral 3B and 4B, Qwen3-ASR model, Granite, Cohere and FireRedPunc sources, `core/audio_chunking.h` and `crispasr_server.cpp` are byte-identical to v0.8.38's. What did change that WhisperInk's models run through:
  - **Qwen3 hotwords** (#488, `7531dc32`, v0.8.42): a fix for the C library API, which put the list in the question and so lost the language prefill. The server already put the list in the system turn; its prompt builder moved to `core/qwen3_prompt.h` and builds the same string.
  - **Parakeet** (`parakeet.cpp`, v0.8.40): CPU paths for Phonon-2, a Parakeet TDT 0.6B v3 derivative (English only, architecture `parakeet`). Upstream says other Parakeet models keep their decoder defaults. Phonon-2 wasn't tried: the v3 family misses the hard terms and ignores the list ([4.3](#43-context-biasing)).
  - **ggml synced to upstream v0.26.0** (`bb0f5071`, v0.8.42), the arithmetic under every backend. Upstream's own notes record a Canary layer at cosine 0.9977 after it and wav2vec2 GPU transcripts drifting. So the first update past v0.8.41 needs the full A/B, and a changed word on the clips would be no surprise.
  - The rest is other models (Index-Echo, Dia, Nemotron, MiMo, VoxCPM2, Breeze), macOS builds, bindings, and UTF-8 fixes that show on Chinese text. The CUDA zip keeps its name (749 MB), with a CUDA 12.6 variant beside it. No issue opened since 2026-09-28 reports a regression in a model WhisperInk runs.
  - Update when a release brings something WhisperInk needs: a Granite Speech 5.0 TurboCTC backend, a slice gate a click can't fool ([10.3](#103-backlog)), or a fix to a model in use.
- **v0.8.44–v0.8.48: read on 2026-10-30, not deployed.** 832 more commits. Against v0.8.38, the Voxtral, Qwen3-ASR model, Cohere and FireRedPunc sources, `core/audio_chunking.h` and `crispasr_server.cpp` are still byte-identical, and nothing in Qwen3's prompt path has changed since v0.8.43. What did change:
  - **Parakeet: a regression, not a fix.** Word-grouping code added on 2026-10-18 (`aaa5f21a`, `core/parakeet_word_ranges.h`, so in v0.8.44–v0.8.47) drops the space between some words in long natural speech ("the3090", "couldutilize."), on TDT v2 and v3 alike (#558, reported on v0.8.46). v0.8.48 carries a fix (`688dc17b`) that upstream says still awaits the reporter's confirmation, and #558 is open. v0.8.38 predates that code. Don't take a release until #558 is closed.
  - **Granite:** `f948fec0` (v0.8.45) changes the prompt tokens on the 4.1 path too, so `granite-local` and 2B Plus would change words. They aren't chart-safe either way.
  - **New: Granite Speech 5.0 2B** (IBM, released 2026-10-20, Apache-2.0), runnable from v0.8.45 as backend `granite` (`cstr/granite-speech-5.0-2b-GGUF`: Q4_K 3.9 GB, F16 5.3 GB; CrispASR rejects other quantizations). IBM's card says it was trained for keyword-biased ASR with lists of up to 2,000 and capitalizes better than 4.1, and that quantizations below Q8_0 lose accuracy past about a minute. Measured on a staged v0.8.55 on 2026-11-22: it doesn't beat Qwen3 and writes opposite-meaning words ([4.3](#43-context-biasing)).
  - Granite Speech 5.0 TurboCTC (`granite_speech5_ctc`) is still not in the backend map ([10.1](#101-waiting-on-the-owners-call)). The rest is TTS, translation, Python wheels, Nemotron, CANN and language ID. The CUDA zip keeps its name (750 MB).
- **v0.8.49–v0.8.55: read on 2026-11-10 and 2026-11-22, not deployed.** Method: blob hashes per tag, then the commits touching what WhisperInk's models run through.
  - **Unchanged:** against v0.8.38 the Voxtral and Cohere sources and `core/audio_chunking.h` are still identical, and ggml hasn't changed since v0.8.53.
  - **Qwen3:** its prompt is byte-identical for Qwen3-ASR. v0.8.55's new `qwen3asr.system_prefix` is empty for it. The server now reads a per-request `context` field for Qwen3 (#588, `30d03c39`); WhisperInk doesn't send one.
  - **Parakeet:** #558 was closed on 2026-11-09, its fix verified on v0.8.53. The changes since are for Japanese and KDA models, VAD slicing and Fluid Speech Pro's extra block, none of which WhisperInk uses.
  - **Punctuation:** FireRedPunc's spacing fix (`c3a992a8`, "so,my") shows nothing in WhisperInk's English output: 0 missing spaces in 384 RNNT + `fullstop` transcripts on v0.8.38.
  - **New models:**
    - Musci-ASR-qwen-1019: a GRPO fine-tune of Qwen3-ASR 1.7B by researchers at Fudan University (per the leaderboard's maintainer), trained on the Open ASR Leaderboard's public training sets and non-native English speech. Its tokenizer, chat template and preprocessor are byte-identical to the base's: it's a weights-only fine-tune, and its Q4_K (`cstr/musci-asr-qwen-1019-GGUF`, 1.4 GB) runs on the deployed v0.8.38 as `qwen3-1.7b`. **Measured on 2026-11-22: worse than its base on both corpora** (`_local_bias_ab.ps1 -Only qwen3,musci`, same run, v0.8.38, the Qwen3 preset's settings, one rep, greedy):
      - **Word error:** with the list, 4.1 % against Qwen3's 3.4 % on real dictation and 9.0 % against 7.3 % on the read-aloud set; without the list, 5.4 against 4.1 % and 10.0 against 8.8 %.
      - **Spoken form:** it writes digits in 2 of 166 takes, against Qwen3's 20 ("blood pressure is one fifty over ninety"), and spells acronyms as letters ("C V A", "C O P D").
      - **Recognition errors Qwen3 didn't make**, on the 68 s take: *pentosan* (a different drug) for *pantoprazole*, 50 for 58, "signs" for *ascites*.
      - **Without the list:** *hematemesis* for both *hematochezia* clips, and the *ureteral colic* control written as "urinary colic".
      - **Non-speech takes:** it recites the list for all three, as Qwen3 does.
      
      The Open ASR Leaderboard's English table, read on 2026-11-22, explains why:
      - average 5.70 against the base's 6.15;
      - the gain sits on the public sets whose training data it used: AMI 8.31 → 6.53, VoxPopuli 2.85 → 1.47, SPGISpeech 2.57 → 1.86;
      - it is no better on the private held-out sets (scripted 2.87 → 2.96, conversational 12.29 → 12.32) and worse on noisy URGENT24 (9.93 → 10.49).
    - Reson8 Rumble-2-Flash: 0.5B, needs v0.8.55.
    - Fluid Speech Pro: Parakeet v3 plus one block, which v0.8.38 would silently skip.
  - **Granite Speech 5.0 2B:** measured on a staged v0.8.55 (`%TEMP%\crispasr-v0.8.55\`, digest checked) and didn't earn an update ([4.3](#43-context-biasing)).
  - The CUDA zip is 788 MB.
- **v0.8.56–v0.8.59: read on 2026-12-13, v0.8.59 deployed.** 232 commits since v0.8.55.
  - **Cohere Transcribe 2 and Transcribe 2 Nano** (v0.8.57, 2026-12-07): a new runtime, `cohere_v2` (`src/cohere_v2.cpp`, GGUF architecture `cohere-transcribe-v2`), beside the old `cohere` one, whose GGUFs still load. v0.8.58 added its hotwords (the Parakeet-style boost trie, `apply_bias_ar`) and stopped an all-zero recording coming back as one invented sentence repeated. Measured in [4.3](#43-context-biasing).
  - **How its server takes settings, read in v0.8.59's source and confirmed by the run:** the adapter (`crispasr_backend_cohere_v2.cpp`) sets hotwords in `init()`, at server start (`--hotwords`), and never per request, so the `hotwords` field WhisperInk sends with each take changes nothing. `--transcript-mode verbatim|clean` is a server-start setting too; the default is verbatim, which keeps fillers, false starts and repetitions.
  - **The old Cohere:** only its pre-v0.7 attention path changed (`ggml_soft_max_ext` for the removed `DIAG_MASK_INF`). Its transcripts were identical in the A/B, and 26 % faster.
  - **Qwen3:** the CLI's `-l auto` retry and the registry's re-quantized Q4_K files (`attn_v`/`ffn_down` at Q6_K), which reach only automatic downloads, not the file in the model folder. v0.8.59 reads the KV cache in place on CUDA for Qwen3, Voxtral and twelve others ("byte-identical", per upstream). In the A/B Qwen3's transcripts with the list matched v0.8.38's on the clips and joined takes, and on the 16 real takes it made one error fewer ([5.2](#52-updating-prebuilt-releases-the-normal-path)).
  - **Everything else in between** (v0.8.39–v0.8.55) is in the bullets above: the ggml sync, Granite's prompt tokens, and the Parakeet spacing bug, fixed in v0.8.53 before this release.
  - The CUDA zip is 839 MB. A CUDA 13 build (615 MB) and a CUDA 12.6 build sit beside it.
- **Upstream rewrote its history** between 2026-09-26 and the v0.8.38 release: the hashes quoted from `main` before then (`471fb14d`, `32503229`, `4628cea7`, `5f6f9967`) now sit on a line that diverges from the release by about 5,300 commits. The same changes are in v0.8.38 under the hashes above. Quote release hashes.
- **Laptop:** a pre-v0.7 binary. v0.7+ features (server hotwords, beam, auto-warmup) don't apply there.
- **Also running from the same exe:** the owner's own servers, **not WhisperInk's**, on ports 8001 (Qwen3) and 8880 (Kokoro TTS), pinned with `--device 1`. Leave them alone. A CrispASR update swaps the exe under them too. Neither was running on 2026-09-28, when v0.8.38 went in, nor on 2026-12-13, when v0.8.59 did.
- **Rollback sets** in `cohere-gguf\`: `.old-2026-12-13-2020\` (v0.8.38, the one to go back to), `.old-2026-09-28-1302\` (v0.8.30), `.old-2026-08-29-1706\` (v0.7.1), plus older `.old-*` and `.v0.7.1-cuda-regressed\`.

## 5.2 Updating: prebuilt releases (the normal path)

**A/B before accepting any release,** then deploy the zip you A/B'd. Releases have shipped broken: #374, and v0.7.1's cohere 10× regression.

```powershell
# 1. Download the CUDA asset outside the model folder, check it against the digest GitHub publishes, unzip it
gh release download <tag> -R CrispStrobe/CrispASR --pattern crispasr-windows-x86_64-cuda.zip --dir <stage>
gh api repos/CrispStrobe/CrispASR/releases/tags/<tag> --jq '.assets[] | select(.name=="crispasr-windows-x86_64-cuda.zip") | .digest'
# 2. A/B: the deployed exe and the release on the same inputs (4-6 min each on the desktop). On the desktop's two
#    3090s run them at once, one per GPU (-Device), the second on other ports (-PortOffset); one after the other also works
cd _scratch\biasing
pwsh .\_local_bias_ab.ps1 -Device 0 -Extra ..\..\..\CrispASR\samples\jfk.wav,.\joined -Csv results\ab-old.csv -Label old-
pwsh .\_local_bias_ab.ps1 -Device 1 -PortOffset 100 -Exe <stage>\x\crispasr-windows-x86_64-cuda\crispasr.exe -Extra ..\..\..\CrispASR\samples\jfk.wav,.\joined -Csv results\ab-new.csv -Label new-
#    and the silence tails: -Only qwen3,granite -Extra .\tails -Fields chunk_seconds=30, compared with -Expect granite -ReportOnly tail,straddle,long_
pwsh .\_ab_compare.ps1 -Old results\ab-old.csv -New results\ab-new.csv -Score   # -Expect <runs the release is meant to change>
# 3. Deploy that same zip
scripts\update-crispasr.ps1 -Tag <tag> -Zip <stage>\crispasr-windows-x86_64-cuda.zip
# 4. With it in place: the harness's full run (the real crispasr.exe on CPU) and `qwen-live` (GPU), Part 7
# Rollback
scripts\restore-crispasr.ps1 -Backup "$env:APPDATA\.WhisperInk\cohere-gguf\.old-<stamp>"
```

`-Tag` is required; it used to default to `v0.7.1`, below the v0.8.30 floor, so a bare run downgraded. Without `-Zip` the script downloads `-Asset` with `gh` (the CUDA zip by default; `crispasr-windows-x86_64-vulkan.zip`, `-cpu.zip` or `-cpu-legacy.zip` otherwise). Read the release's commits as well as its notes (`gh api repos/CrispStrobe/CrispASR/compare/<old>...<new>`): v0.8.38's notes gave its Parakeet fix one line, and only the commit (`e82b8bbf`) said that `parakeet-local`'s GGUF was one of those affected.

The script:
1. uses the zip from `-Zip`, or downloads the asset with `gh` into `%TEMP%`;
2. **force-stops every crispasr server running from `cohere-gguf`**. That includes the owner's own 8001 and 8880 servers, which have to be restarted by whatever started them. WhisperInk respawns its own on the next take. The A/B's own servers for the deployed exe run from there too, so finish the A/B first;
3. backs up `crispasr.exe` and `*.dll` to `cohere-gguf\.old-<stamp>\`;
4. swaps in `crispasr.exe` and every DLL from the zip, leaving the GGUFs alone (the zip's `crispasr-quantize.exe` isn't copied);
5. smoke-tests `--help`. Empty output is the `STATUS_DLL_NOT_FOUND` signature and triggers an automatic restore.

`restore-crispasr.ps1` does steps 2, 4 and 5 from a backup folder. Backups and temp folders are never pruned: each CUDA backup is about 1 GB. Keep both scripts **pure ASCII**: PowerShell 5.1 reads BOM-less files as ANSI.

The v0.8.59 acceptance run (2026-12-13). Every local model in the model folder, with the six clips, `jfk.wav` and the five joined takes, each with and without the 18-term list, two reps (greedy, so identical): 480 transcripts per binary. Then Qwen3 and both Granites over the `-Tails` takes in the server's 30 s pieces, and Qwen3 over the 16 real takes. v0.8.38 ran on GPU 0 and v0.8.59 on GPU 1, at the same time.

| Run | v0.8.38 → v0.8.59, median | Transcripts |
|---|---|---|
| Qwen3 1.7B (60 s pieces) | 279 → 242 ms | With the list, identical on the clips and joined takes. Real takes with the list: 3.4 → 3.1 % (10 → 9 errors: *antiemetics* now right); without it 4.1 → 4.4 % ("crepidus" for *crepitus*). On the tails, every long take had every sentence and term with the list on both binaries, up to 257 s. One 16 kHz single sentence (`ureterolithiasis+tail3s`) lost its term with the list ("ureteral lithiasis"), as it had in the 249-term run in September |
| Cohere q6_k | 246 → **182 ms** | Identical |
| Voxtral Mini 3B, 4B Realtime | 401 → 346 ms, 944 → 825 ms | Only already-missed *ureterolithiasis* written differently, and one comma for a period |
| Parakeet TDT v3, Orukeet, Ultra, RNNT + `fullstop` | 110 → 104, 113 → 105, 107 → 100, 198 → 187 ms | TDT v3: two joined takes changed ("ureteryl colic" → *ureteral colic*); Orukeet one word; Ultra one comma; RNNT identical |
| Granite 2B, 2B Plus | 467 → 464, 480 → 458 ms | Their misses worded differently. 2B Plus without the list dropped the second sentence of `neutral_then_hematochezia_1`. Neither is chart-safe either way |

- **The gate said FAIL** only for changed words: no regression, no missing row, and the clinical-clip grid (each clip's own term, per run, binary and condition) was identical cell for cell.
- **List recitals:** 4 on each binary, all on `room_tone_only`, a take with no speech that the silence gate never sends.
- **With v0.8.59 deployed:** the harness's full run passed (54 s) and so did `qwen-live` (30 s).

The v0.8.38 acceptance run (2026-09-28). Every local model on the desktop, with the six clips, `jfk.wav` and the five joined takes, each with and without the 21-term list, two reps (greedy, so identical). v0.8.30 ran first, then v0.8.38, warm, CUDA. Medians cover the requests both binaries answered properly:

| Run | v0.8.30 → v0.8.38 | Transcripts |
|---|---|---|
| Qwen3 1.7B (60 s pieces) | 296 → 292 ms | With the list, word for word the same (one comma gone). Without it, the missed *ureterolithiasis* came out differently ("bursitis with edema" → "bursitis with IISIS") |
| Voxtral Mini 3B | 398 → 414 ms (no-list requests) | With the list: a page of `<unk>` on all 24 requests → right. Without it: identical |
| Parakeet TDT 0.6B v3 | 179 → **110 ms** | 12 of 48 changed by the encoder-scaling fix; the hard terms are still missed |
| Orukeet, Parakeet Ultra | 183 → **111 ms**, 188 → **107 ms** | Identical, but for one comma in Ultra |
| Parakeet RNNT 1.1B + `fullstop` | 192 → 195 ms | Identical |
| Cohere q6_k | 242 → 252 ms | Identical |
| Voxtral 4B Realtime | 925 → 945 ms | Identical |
| Granite 2B, 2B Plus | 457 → 485 ms, 452 → 488 ms | Changed by the prompt fix, both ways; still not chart-safe ([4.3](#43-context-biasing)) |

`_ab_compare.ps1` said **FAIL**, on two things that aren't regressions: Qwen3's changed miss without a list (WhisperInk always sends Qwen3 the list), and, on the `-Tails` takes, Granite 2B Plus now answering pure room tone with nothing instead of "The city is located on the east bank of the Danube." (the gate counts any empty text as bad). The same run's tails check is in [4.3](#43-context-biasing). With v0.8.38 deployed, the harness passed its full run (199) and `qwen-live` (22).

The v0.8.30 acceptance run (2026-08-29):

| Preset | Before | After | Transcripts |
|---|---|---|---|
| cohere q6_k | 381 ms | 402 ms (noise) | Identical |
| parakeet-rnnt + `fullstop` | 749 ms | **325 ms** | Identical |

Compare numbers from the same harness only: an older 317–352 ms figure came from a different one.

## 5.3 How WhisperInk runs it (`CrispAsrServerTranscriber`)

The first take on a local preset lazily spawns the server below. A model just added from the model folder is spawned straight away instead (`WarmUpAsync`), so a model that won't load says so before anyone dictates.

```
crispasr.exe --server --host 127.0.0.1 --port <port> -m <model> -t <min(8, cores)> -np
             [--backend <LocalBackendHint>]
             [-ng  when the effective GPU backend is cpu | --gpu-backend X  when it's a named GPU]
             [--punc-model X] [--truecase-model X]
```

**Backend.** With no `LocalBackendHint`, crispasr picks the backend from the model file: its name first, then its `general.architecture` (one table in upstream's `src/core/arch_backend_map.h`). Checked 2026-09-24 on the v0.8.30 deploy, and again for all 11 GGUFs on disk on the v0.8.38 deploy (2026-09-28), no hint, CUDA, `jfk.wav`: both Granites → `granite`, cohere q6_k → `cohere`, voxtral 3b → `voxtral`, voxtral 4b → `voxtral4b`, qwen3-asr → `qwen3`, gemma4-e2b → `gemma4-e2b`, and Parakeet v3, RNNT, Orukeet and Ultra → `parakeet`, each transcribing correctly. The old need for hints on Cohere, Voxtral and Granite is gone; the shipped hints now only pin a choice. `CrispAsr(<id>): healthy on port N (backend X)` records what it picked.

**Port.** `LocalServerPort`, then the port in the URL, then 8103. Health checks prefer the `BaseUrl` port, which agrees for every shipped preset.

**Startup.**
- The effective GPU backend is the preset's `LocalGpuBackend`, else the global `CrispGpuBackend`. On the desktop that's `cuda`.
- `auto` passes nothing, and ggml's `init_best` picks CUDA > Vulkan > CPU.
- It then waits up to **120 s** for `/health`: v0.7+ warms the model at startup, and a cold CUDA load includes the VRAM upload.

**Model.** `ResolveModel` takes the **first** `Directory.EnumerateFiles(folder, LocalModelGlob)` match. The folder is `LocalModelFolder`, else `cohere-gguf`.
- A loose glob therefore silently loads the wrong model ([6.1](#61-add-a-provider)).
- The model is resolved **once per cached transcriber**. A GGUF dropped in after a failed take isn't seen until the transcriber is recreated (provider switch, settings save, GPU change or restart).

**Requests.** Each take POSTs to `/v1/audio/transcriptions` with, in order:
- `language`;
- `hotwords` (comma-joined, only when there are bias terms), plus `hotwords_boost` if `HotwordsBoost` is set;
- `beam_size` if `LocalBeamSize` is set (null = greedy, the server default since `f1b5e546`);
- `response_format=json`;
- any `LocalExtraParams`. Reserved keys are skipped: `language`, `hotwords`, `hotwords_boost`, `beam_size`, `response_format`, `file`;
- `file` last.

The OpenAI `prompt` field is not sent. The whisper backend would read it as an initial prompt, but there's no whisper preset.

**Long takes, for a preset that sets `chunk_seconds`** (only `qwen3-asr-1.7b-local`, at 60). The server transcribes audio longer than `chunk_seconds` in pieces, and its cut can leave a piece of pure silence, which a speech-LLM fills with its prompt or invented text ([4.3](#43-context-biasing)). So WhisperInk cuts such a take itself first (`LocalTakeSplitter`):
- pieces are at most `chunk_seconds` − 1 s, so the server never cuts one again;
- each cut falls mid-pause: the latest pause of 300 ms or more in the 25 s before the limit, else the longest pause there;
- every piece holds speech, by the silence gate's own test (`SpeechDetector`);
- the silence after the last speech stays in the last piece while it fits and is left out past that, as is a stretch with no speech at all.

Each piece is posted as above and the texts are joined with spaces. One failed piece fails the take, which stays journaled for a retry. The log line is `CrispAsr(<id>): 110.9 s take sent in 2 pieces cut at pauses (55.8 + 55.1 s)`, or `sent as one 59.0 s piece; 2.5 s of silence after the last speech left out`. A take that fits, isn't 16-bit mono PCM, or has no speech in it at all goes out whole, as before.

**Lifecycle.**
- The server stays resident.
- Switching away drops it (`TranscriberFactory.Drop`), and `Dispose` kills the process tree.
- A request cancelled mid-inference (the take's deadline: 180 s plus the audio length) marks the server not-ready, so the next take respawns it instead of queueing behind a wedged inference.

**Failure evidence.** The transcriber keeps the last 20 lines each server printed. It logs them with the exit code when a server dies at startup or is found dead at the next take, and without one when a live server returns empty text. A `/health` timeout is logged with the output but without an exit code, and a non-2xx answer with only a body preview. Search `debug.log` for `CrispAsr(`.

## 5.4 DLLs

**Deploy every `*.dll` from the release zip or `build\bin\Release\`**, never a hand-picked subset. A missing DLL makes `crispasr.exe` exit with `-1073741515` (`0xC0000135`, `STATUS_DLL_NOT_FOUND`) before printing anything. That shows up as "`--help` prints nothing" or as empty transcripts.

| Version | DLL set |
|---|---|
| Every backup from June 2026 on, v0.7.1 and v0.8.30 included | `crispasr`, `whisper`, `ggml`, `ggml-base`, `ggml-cpu`, `ggml-cuda`, plus `cublas64_12`, `cublasLt64_12`, `cudart64_12` on CUDA |
| The April 2026 build (`.old-2026-04-18`) | Per-backend DLLs (`parakeet`, `cohere`, `canary`, …) |

"Diagnose active provider" still checks for the old per-backend names.

## 5.5 Punctuation and truecasing (server-side post-processors)

- **`LocalPuncModel`** → `--punc-model`: `fullstop`, `auto`/`firered`, `punctuate-all`, `pcs`, or a path. It restores punctuation and sentence case for backends that emit none, such as Parakeet RNNT/CTC. Server-mode support has been upstream since §166 (`36f35f2a`, PCS/CTC auto-enable `8d803f04`).
- **`LocalTruecaseModel`** → `--truecase-model`: wired, validated and **off everywhere**. On test audio `auto`/`crf` over-capitalize ("my Fellow americans ask Not what Your Country Can…") and `lstm` does nothing. Revisit when upstream's models improve.
- Speech-LLM backends (Qwen3, Voxtral, Granite) punctuate natively. Don't add a punctuation model to them.

## 5.6 Building from source (rarely needed)

`scripts\build-crispasr.ps1` does the following:
1. enters the VS developer shell;
2. clones or pulls `..\CrispASR`;
3. auto-detects CUDA and Vulkan;
4. configures with `-G "Visual Studio 17 2022" -A x64` (newer generators fail on a Build-Tools-only install) and `-DWHISPER_BUILD_TESTS=OFF` (a Catch2 FetchContent fails offline);
5. builds `--target crispasr-cli`, whose output is named `crispasr.exe`;
6. copies the exe and every DLL into `cohere-gguf\`.

**Prefer the release path.** This script:
- makes no backup, stops no servers, runs no smoke test, and leaves stale DLLs in place;
- doesn't check git failures. The clone sits at `9eecfd43` with one uncommitted patch (ggml-blas PkgConfig optional), so a failed pull quietly builds old code;
- would replace the tested v0.8.38 release with an untested build;
- has a `whisper-cli.exe` fallback branch, which is dead code.

`whisper-server` is a different, legacy target. Server mode is `crispasr.exe --server`.

**The clone** is a sibling directory rather than a submodule, so updating it is a plain `git pull`.

**Upstream documentation** is in `README.md`, `docs/server.md`, `docs/cli.md`, `PERFORMANCE.md` and `ARCHITECTURE.md`, and the clone tracks a 47-line upstream `CLAUDE.md`.

## 5.7 History that still explains the settings

- **v0.7.1 regression.** v0.7.1 made cohere ~10× slower on CUDA and 2× on CPU. The cause was a `beam_size=5` default whose beam search snapshotted the KV cache through host memory (upstream #161, fixed by `4b27392f`). Upstream `f1b5e546` then made greedy the server default, so `LocalBeamSize: null` means greedy.
- **Resampling fix.** The v0.8.30 headline fix (`ac4aa478`, non-16 kHz input aliased by linear resampling) doesn't affect WhisperInk, which records 16 kHz mono. It matters for audio fed to crispasr by hand.
- **Deferred:** WebSocket realtime dictation over `--ws-port`. It is whisper-only upstream and would need a whisper GGUF preset, a streaming float32 mic path and a partials UI.
- **Dropped:** translation, which needs Granite AST or a ~502 MB m2m100 model plus a second server.
- **Unused:** the `/load` model hot-swap endpoint.

---

# Part 6 — Recipes

## 6.1 Add a provider

Work out which of four cases you're in **before editing anything**. Only one of them needs a new class, and assuming a new provider means new code has been the recurring time sink.

| You want to add… | Work |
|---|---|
| **A.** Another GGUF that CrispASR already supports | **No code and no config edit.** Put the file in the model folder (`scripts\get-model.ps1`) and click ➕ in 🔌 Provider. A `CreateDefaults()` entry (C#, rebuild) only to ship it to every install |
| **B.** A cloud API that speaks OpenAI-style multipart | **No new class.** A hand-written `config.json` entry (see A, by hand), with `TranscriberKind` left at `Http` |
| **C.** A cloud API with its own protocol (Deepgram, Soniox, Chirp 3, Modulate, Smallest, Reson8, Omi) | Four edits: an enum value, an `ITranscriber` class, one factory arm, a preset |
| **D.** A new *knob* on existing providers | Three **mandatory** edits ([6.2](#62-add-a-field-to-apiprovider)). Independent of A–C |

**What you never touch.** `HealthProbe` and `ProviderDiagnostics` dispatch on `TranscriberKind`, never on the provider id, so new providers are picked up automatically. `InferKindFromLegacyId` only matters for hand-written `config.json` entries with no `TranscriberKind`, since `CreateDefaults()` always writes one. Listing a new id there is harmless insurance.

**A new preset beside an existing one** (another model on a service the user already has) needs no key step. On first merge, `ApiProvider.InheritFromSibling` copies the API key from a same-kind, same-host provider, preferring the one whose id prefixes the new id. Between ElevenLabs entries it also copies `ScribeKeytermsRaw`, `TagAudioEvents` and `NoVerbatim`. The values are copied, not linked.

### A. Another CrispASR GGUF

**The drop-in way (one machine, no code):**

1. **Check the deployed binary runs it.** `& "$env:APPDATA\.WhisperInk\cohere-gguf\crispasr.exe" --list-backends` lists its backends (left column), and upstream's README says which models each runs. A model added upstream after the deployed release may need a CrispASR update first ([5.2](#52-updating-prebuilt-releases-the-normal-path)); one that only adds a registry entry for an existing runtime, like Orukeet (v0.8.36, the Parakeet runtime), doesn't.
2. **Get the file:** `scripts\get-model.ps1 <owner/repo>` lists a repo's GGUFs with sizes; `scripts\get-model.ps1 <owner/repo> <file>` downloads one. It only lands in `cohere-gguf\` once its size and SHA-256 match Hugging Face's, so the app never sees a partial file. Downloading needs the owner's go-ahead: say the file, the source and the size.
3. **Add it:** 🔌 Provider ▸ ➕ *name*. `LocalModels.CreateProvider` makes:
   - `Id` `local-<file stem>` (`-2`, `-3` … if taken), `Name` from the file name ("Orukeet Q4_K (local)");
   - `LocalModelGlob` = the exact file name, so no later download can hijack it;
   - the first port from **8200** that no provider uses and nothing listens on (`LocalModels.FirstAutoPort`; shipped presets keep 8103 up);
   - no `LocalBackendHint`: crispasr detects the backend from the file ([5.3](#53-how-whisperink-runs-it-crispasrservertranscriber));
   - `LocalPuncModel` `fullstop` when the vocabulary has **no cased word piece** (a capital inside a token of two or more characters). A model trained on lowercase text has none: Parakeet RNNT 1.1b's 1,024 tokens and Granite Speech 5.0's 16,384 don't, while Parakeet TDT v2 has 38, v3 431, and the speech-LLMs thousands (checked 2026-09-24). Single capitals don't count, because a byte-level vocabulary carries the whole alphabet regardless;
   - `BiasMechanism` `none` for the families measured to ignore hotwords (Cohere, Voxtral Realtime), `hotwords` otherwise; `Language` `en`.

   It's switched to and loaded at once. If it won't load, the previous provider is switched back and the added one stays in the list.
4. **Measure it before trusting it:** the six clips through `_scratch\biasing\_local_bias_ab.ps1` (add it to `$runs`), with and without the bias list ([6.7](#67-measure-latency-or-accuracy)).

Files that aren't speech-to-text (a `general.architecture` matching the voice, punctuation, language-ID, translation or music patterns in `LocalModels`) aren't offered. An architecture WhisperInk doesn't know is offered anyway, because crispasr is the judge of what it can run, and the load check catches the rest.

**By hand, or to ship it to every install:**

1. Put the GGUF in `%APPDATA%\.WhisperInk\cohere-gguf\`, or in a sibling folder and set `LocalModelFolder`.
2. Pick the next free port from the table below and add the entry (to `config.json` with WhisperInk closed, or to `CreateDefaults()` to ship it):
   ```json
   { "Id": "canary-local", "Name": "Canary Local (CrispASR)",
     "BaseUrl": "http://localhost:8113", "TranscriptionEndpoint": "http://localhost:8113/v1/audio/transcriptions",
     "TranscriberKind": "LocalCrispAsrServer", "LocalServerPort": 8113,
     "LocalModelGlob": "canary-1b-*.gguf", "LocalBackendHint": "canary",
     "BiasMechanism": "none", "Language": "en" }
   ```
3. Restart WhisperInk. The server spawns on the first take.
4. **Verify by hand first**, using the exact command WhisperInk will run, so any failure belongs to the model and not the plumbing:
   ```bash
   crispasr.exe --server --host 127.0.0.1 --port <PORT> -m <MODEL.gguf> -t 8 -np --backend <HINT> --gpu-backend cuda
   curl -s http://127.0.0.1:<PORT>/health
   curl -s -F "file=@jfk.wav" http://127.0.0.1:<PORT>/v1/audio/transcriptions
   curl -s -F "hotwords=termA,termB" -F "file=@clip.wav" http://127.0.0.1:<PORT>/v1/audio/transcriptions
   ```
   Then run the six clips through `_scratch\biasing\_local_bias_ab.ps1`, after adding the model to its `$runs`. Sample audio lives in `..\CrispASR\samples\jfk.wav`.

**The fields that bite:**
- **`LocalModelGlob`: pin it to the model, not the family.** Presets share one folder, and the first `EnumerateFiles` match wins, so this fails *silently* and looks like poor model quality. `parakeet-*` matches both Parakeet GGUFs; `granite-speech-*` loaded 2b-plus for four months. When a shipped glob turns out wrong, also add a line to `ApiProvider.RepairSupersededDefault` ([6.3](#63-change-a-shipped-default)).
- **`LocalBackendHint`**: not needed on v0.8.30 or v0.8.38, which detected every model on disk without one ([5.3](#53-how-whisperink-runs-it-crispasrservertranscriber)). Set it only to pin a choice, and check the name against `--list-backends`: a wrong hint is worse than none.
- **`BiasMechanism`** is **informational for local presets**: the transcriber sends `hotwords` whenever the shared list is non-empty, whatever this says. Use `hotwords` for a backend that reads the terms. Every shipped local preset says `hotwords`, including Cohere and Voxtral 4B, whose backends ignore them, so the label doesn't tell you whether biasing works; the table in [4.3](#43-context-biasing) does. **Measure before trusting a no-op claim**: Granite's prompt splice went unnoticed for three months.
- **`LocalPuncModel`**: only for backends with no native punctuation (Parakeet RNNT/CTC → `fullstop`). Leave `LocalTruecaseModel` unset.
- **`LocalGpuBackend`**: blank inherits the global setting. Pin `cpu` only for a deliberate CPU-fallback preset.

**Ports.** Each local preset owns one. **Next free for a shipped preset: 8113.** Models added from the model folder take 8200 and up.

| Port | Preset |
|---|---|
| 8103 | `parakeet-local` |
| 8105 | `cohere-local-q6k` |
| 8106 | `voxtral-local` |
| 8107 | `granite-local` |
| 8108 | `voxtral4b-local` |
| 8109 | `parakeet-rnnt-local` |
| 8112 | `qwen3-asr-1.7b-local` |
| 8200+ | Models added from the model folder (`local-…`), per machine |
| 8766 | `cohere-gguf-server` |
| 8001, 8880 | The owner's own crispasr servers. **Not WhisperInk's** |

Retired: 8102 (the old hand-run `qwen3-asr` Http preset), 8104/8767/8768 (the Q4, CUDA and CUDA-Q8 Cohere presets), 8110 (was the Canary example), 8111 (the LFM2-audio trial). The retired Cohere ids still resolve in `InferKindFromLegacyId`, so an old config entry without a `TranscriberKind` keeps working. `qwen3-asr` falls through to `Http`, which is what it was; `lfm2-audio-local` isn't listed.

**Removing a preset for real** means deleting it from `CreateDefaults()` *and* from `config.json`. The additive default-merge re-adds any shipped default the config lacks, on every launch. A provider added from the model folder is only in `config.json`: delete it in ⚙ Configure Providers, and its file is offered under ➕ again.

### B. Cloud API on OpenAI-style multipart

As A, with `TranscriberKind: "Http"`, plus:
- `BaseUrl`, and `TranscriptionEndpoint` if it isn't `/v1/audio/transcriptions`;
- `AuthHeaderName` (blank = Bearer);
- `ModelFieldName` (`model` or `model_id`);
- `TranscriptionModel`.

`HttpTranscriber` always sends string fields before the file part, because Cohere v2 rejects the other order. Assume any new API might too.

### C. Cloud API with its own protocol

Only when the API isn't OpenAI-shaped (a raw-body POST, query-param options, a job/poll cycle, non-Bearer auth, or a nested response). Four edits:

1. A `TranscriberKind` value in `AppConfig.cs`.
2. `<Name>Transcriber.cs` implementing `ITranscriber.TranscribeAsync(byte[], IReadOnlyList<string>, CancellationToken)`. Copy the closest existing one:
   - `DeepgramTranscriber`, `SmallestTranscriber` or `Reson8Transcriber` for a one-shot raw body with query params;
   - `ModulateTranscriber` for one-shot multipart where the endpoint picks the model;
   - `SonioxTranscriber` for an async job;
   - `OmiTranscriber` for multipart that turns into a polled job past a length limit.
3. One arm in `TranscriberFactory.Create`. Pass the shared `HttpClient` so the pool, keep-alive and pre-warm apply.
4. A preset in `CreateDefaults()`.

**Rules for the transcriber:**
- Route bias terms to the API's native field inside the transcriber, and make `BiasMechanism` a descriptive string.
- Pass the `ct` you're given to **every** request. It is the take's deadline and the only thing that ends a slow call; the client timeout is a 2 h 10 min backstop.
- Give the cancel path two arms:
  - `catch (OperationCanceledException) when (ct.IsCancellationRequested)`, logged as "stopped at the take's deadline";
  - a plain `TaskCanceledException` catch, for the HttpClient's own timeout.
- A request that must outlive a cancelled take, such as cleanup (Soniox's DELETEs), gets its own short `CancellationTokenSource`.

**Probe the live API before trusting its docs.** Smallest.ai's docs listed 26 of 46 language codes and never mentioned region-gated 400s. Send real audio with edge values (the house `auto` sentinel, a wrong model, a bad key) and read the real error bodies.

## 6.2 Add a field to `ApiProvider`

Three places, all mandatory. Miss one and the field misbehaves silently:

1. **`AppConfig.cs`**: the property and its default.
2. **`MainWindow.LoadConfig`**: an explicit `TryGetProperty("<Name>", …)` block. Without it the field never loads from `config.json`. `LocalPuncModel` looked like it worked for weeks only because its default happened to match.
3. **`ProviderSettingsWindow.CloneProvider`**: one assignment. The dialog edits a clone, so a missing line means **opening the settings dialog silently resets the field**. Deep-copy dictionaries and lists.

```bash
grep -c 'TryGetProperty("YourField"' MainWindow.xaml.cs
grep -cE "YourField\s*=\s*src\.YourField" ProviderSettingsWindow.xaml.cs   # CloneProvider aligns its = signs
```

**If the field should come back when a user blanks it** on a shipped preset, add it to the backfill loop in `LoadConfig` too. Nine fields are backfilled today.

Computed properties (the `Resolved*` family, `IsElevenLabs`, `RequiresApiKey`) and static helpers need none of this. Mark any new computed property `[JsonIgnore]`: the existing nine are serialized as noise ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)).

## 6.3 Change a shipped default

`LoadConfig` adds presets missing from a config and backfills *blank* `Local*` and `BiasMechanism` fields. It **never overwrites** a value a config already has. So changing a default in `CreateDefaults()` only reaches new installs and new presets.

To fix a value that is already sitting in existing configs, add a case to `ApiProvider.RepairSupersededDefault`. It must match the *exact old shipped value*, so a user's own edit is left alone. Log what changed and add a harness check. The Granite glob and Qwen3's `chunk_seconds` are the examples.

## 6.4 Add a config knob (root level)

Follow `StreamUpload` or `ClipboardRestoreMs`, the only root knobs read with a `ValueKind` guard. `WarmMicEnabled` and the numeric knobs are read unguarded, which is how one wrong-typed value aborts the load. A new knob needs:
- a field with a default and a comment explaining why the default is what it is;
- a guarded read in `LoadConfig`: check `ValueKind` before `GetBoolean()`/`GetInt32()`, and clamp numbers. An exception there aborts the rest of the load and can end with the API keys overwritten (the warning in [3.2](#32-configuration));
- a line in `SaveConfig`'s anonymous object.

Then list it under the tuning knobs in [3.2](#32-configuration).

## 6.5 Add a menu item

Add one `MenuNode` in `MainWindow.BuildAppMenu()`. Both the tray (WinForms) and the bar's right-click menu (WPF) render the same tree, so the item appears in both. Use `MenuSurface.TrayOnly` or `BarOnly` only when an item makes no sense on the other surface. The tray menu is rebuilt on every open, so labels can show live state.

## 6.6 Touch the press or stop path safely

Before merging, check:
- **Does any exit path lose the WAV?** Every early return after `UnsentTakes.Begin` must `Delivered`/`Keep` the take. The `catch` keeps unresolved takes.
- **Is anything new slow or blocking on the UI thread during the press?** The pre-roll only covers ~400 ms of delay before `BeginCapture`.
- **Does every failure get Error or Warn plus a log line?** Does `Success` still mean "all of it, pasted where you were typing"?
- **Is the target window still captured at the press**, and delivery still verified?
- **Does the `finally` still release modifiers and reset `_recState`?** A stuck Ctrl or a dead hotkey is the cost of forgetting.
- **Any change to `MicCapture`:** the sink and the WAV must get identical bytes in the same order under `_gate`. The streamed upload's byte-count check depends on it.

Then run the harness, deploy ([1.4](#14-build-test-deploy)), and ask the owner to try:
- a tap;
- a silent hold;
- a normal take;
- a take after clicking into another window (expect "Copied — paste it");
- a long take (over 60 s).

`debug.log` should tell the story of each.

## 6.7 Measure latency or accuracy

- **Cloud latency:** `_scratch\scribe-latency` ([7.2](#72-scribe-latency-the-live-elevenlabs-probe)). Interleave variants within one run and compare medians, never numbers across days: server variance is ±150 ms. Every run bills real audio.
- **Accuracy:** the six clips ([4.3](#43-context-biasing)) through the provider, with and without the bias list. For a local model, use `_scratch\biasing\_local_bias_ab.ps1`.
- **Real use:** `debug.log`'s `took …ms` and `Batch pipeline` lines over days. Streamed takes say `after release (streamed)`.
- Record every result in this file with the date, method and n.

## 6.8 Update CrispASR

See [5.2](#52-updating-prebuilt-releases-the-normal-path): A/B first, then the script. The owner's other servers on 8001 and 8880 use the same exe.

---

# Part 7 — Testing

The harnesses compile the **shipping source files directly** (each csproj `Compile Include`s them), so they test the real code, not a copy. When you add a file a harness uses, add it to that csproj.

## 7.1 crisp-harness: the regression suite

```powershell
cd _scratch\crisp-harness
.\make-speech.ps1               # once per machine: writes speech.wav (TTS). It's git-ignored, and every run reads it, even `fast`
dotnet run -c Release -- fast   # 335 checks on the desktop on 2026-12-06, with three capture devices (0m's count depends on them), ~30 s, no API calls, no crispasr
dotnet run -c Release           # full: the fast checks plus 21 (46 s on 2026-09-29, when it had 260), adds the real crispasr.exe on CPU and a 16 s slow-server check
dotnet run -c Release -- guard-csv a.csv b.csv   # TranscriptGuard over what real systems wrote (Run, Clip, Bias, Text columns): counts and which rows tripped it, never a transcript
dotnet run -c Release -- qwen-live   # the shipped Qwen3 preset on the GPU over _join_clips.ps1 -Tails takes (needs the owner's clips)
dotnet run -c Release -- omi-live    # both Omi presets on the LIVE API: the clips, the 32 s joined take, a 111 s take (the job path). Uses Omi hours
```

| Section | Checks | Covers |
|---|---|---|
| 0a | 9 | `TranscriptionDeadline` values and caps |
| 0b | 7 | ElevenLabs transcript cleanup |
| 0c | 11 | `TranscriptCoverage` on synthetic WAVs |
| 0d | 19 | `UnsentTakes`: deliver, keep, crash recovery, orphan WAV, retention, ordering; and the archive: a delivered take moved (byte-identical, with its text, status and provider), an incomplete take's text kept, a retry's text and provider, retention archiving instead of deleting, and an archive that can't be written leaving the take in `unsent\` |
| 0e | 29 | Provider resolution (ElevenLabs auth, model field, bias), `InheritFromSibling`, the Granite glob and its repair, Qwen3's 60 s pieces and their repair, Mistral's pinned model and its repair, Soniox's v6 and the repair of a config on v5 |
| 0f | 16 | `SpeechDetector` on synthetic audio over a noise floor. Dropped as silent: the 2026-09-23 silent take, a fan, clicks. Sent: quiet speech at that evening's level (RMS under 0.003), a cold-mic take with no pre-roll, a short phrase in a 30 s hold, and loud steady noise. Also fail-open, digital zero, and a disabled gate. The recording bars (4): a dead input (2026-10-12's 0.00002 RMS, and digital zero) is flat, a live mic's noise shows low, quiet and normal speech stand above it, and a buffer's RMS matches the take meter's |
| 0g | 4 | Takes judged silent: only the newest 5 kept, never pushing out a real failure, and left out of the startup count |
| 0h | 54 | Drop-in local models. GGUF headers (built in memory): v2 and v3, cased word pieces vs single capitals and marks (Granite 5.0's case), the architecture after the token list, other value types stepped over; v1, not-GGUF, an absurd length, a truncated file and a file still open for writing refused. Architecture → speech-to-text or not; display names; the provider a file becomes (id, port 8200 skipping used and listening ports, exact-file glob, no hint, `fullstop`, bias label, the JSON `SaveConfig` writes); `LocalModelScanner` on a test folder (what's offered, the watcher, the log); the real model folder's headers, each read in under 500 ms |
| 0i | 9 | `LocalTakeSplitter` on synthetic takes: one that fits goes out whole; 105 s and 256 s cut inside pauses into pieces under 59 s that each hold speech; speech to 57 s released at 63.6 s gives one piece and leaves the silence out; a 70 s silence mid-take is left out; 100 s with no pause is still cut; steady noise, an unreadable file and stereo go out whole |
| 0j | 19 | `TranscriptGuard`: the whole list as Qwen3 wrote it (with and without the prompt's frame, any case, cut short, missing a term, multi-word and hyphenated terms) is a recital; a real note naming six list terms, the list's order reversed, three terms in order, four in the wrong order, five terms scattered through a note, a list under four terms, empty text and "Thank you." are not; a recital after real text, and four terms in order inside a long note, are only a warning |
| 0k | 12 | `MicSelection` on the desktop's own device names: the chosen mic at its position; gone, so another input stands in and the missing mic is named (2026-10-12); at a different position; on another USB port ("2- …"), either way round; two mics of one name (the saved position decides); the stand-in is the first device, not the old position; a config with no name yet; no devices at all; a name winmm cut short; a different mic never taken for the chosen one; and 2026-12-05's case, the VEC gone with a webcam's mic first in the list, then back on yet another port |
| 0l | 14 | `SingleInstance`, each "copy" on its own thread under a name of this run's own, so the running app's guard is never touched: the first copy claims it; later copies are refused after their wait and knock once each; a copy started while the last is closing takes over and doesn't mistake its own knock for another copy; a normal quit and a kill both leave the way clear; a knock from before the first copy was listening isn't lost; closing it twice or from another thread doesn't throw |
| 0m | 11, plus 3–4 per capture device | `MicLevel`: a winmm name finds its endpoint (exactly, or cut at 31 characters), and an ambiguous or unknown name finds none; the tick, the steps, the dB wording. Then this machine's own mics, **read only**: the driver names each winmm device's endpoint, it's the mic of that name, a warm read takes under 15 ms, and a level at a whole percent set to itself reads back the same (a level between, like 55.4 %, isn't set: setting 55 % moved it by 0.1 dB) |
| 1 | 28 (+1 full) | `HttpTranscriber` against a fake server on `127.0.0.1:18999`: the ElevenLabs field set and order, keyterm merging and validation, word timing, `auto` language (no field, for ElevenLabs and the others), a non-ElevenLabs provider getting no Scribe fields, Mistral's request (one `context_bias` field per term with no space or comma in it, capped at 100; segment timestamps beside `language`) and response (trimmed text, the last segment's end), the deadline |
| 1b | 16 | `StreamedTranscription` against the fake server: chunked, byte-exact PCM, field parity, and the short-stream / discarded-take / HTTP-error / deadline / 5-minute paths |
| 1c | 25 | `OmiTranscriber` against the fake server, which can answer per request (`route`): the presets, the field set (`verbose_json` with a list, `json` without), `vocabulary` as a deduped JSON array, the list audit (a safety fallback or nothing prompted warns, inline and on a job; a used list reported "partial" doesn't; the warning clears on the next take), `auto`, Edge's limits, a 202 job polled to the end, a result link fetched with the key on Omi's host and without it elsewhere (a second host name, `localhost`), a failed job, a 402, the one retry on 503, and the deadline |
| 1d | 32 | `ZoomScribeTranscriber` against the fake server: the preset and a missing key; the multipart upload (a `config` JSON field, then the WAV byte for byte); `config` (en → `en-US`, the Pro model, `segmentation_mode: none`, word timing, the list deduped as `vocabulary.phrases`, capped at 100; no Text Polishing or diarization); `auto` (one-time detection, no model); `es` (`es-ES`, the English model left out); trimmed text, `""` for nothing heard, the coverage values (punctuation "words" skipped); an empty answer with Zoom's detection off asked for once more with it on, and that text used with a warning, which the next take clears, and none when nothing comes back either way; a 69.8 s take cut into pieces of at most 29 s sent at once, joined in order whatever order they come back in, with coverage in the take's own time, failing whole if one piece fails, and warned if one piece needed the retry; a 40 s take with nothing to cut at sent whole with Zoom's detection on, its text warned too; an upload refusal answered once with the documented data URL; any other 400, a 401 and a 200 with no transcript failing loudly; the deadline |
| 1e | 9 | `SonioxTranscriber.BuildCreateBody`, no network: model and file id; `en` gives `language_hints ["en"]` and `language_hints_strict`; `context.general` carries the two pairs; terms beside it, blanks dropped; no diarization, language ID or translation; `auto` sends no hints or strict but still the context; two languages send no strict; strict and context both off send hints only; 130 terms are cut to 100, logged |
| 2a–2d | 13 (full only) | Real `crispasr.exe` on CPU (ports 18997/18998, needs a `parakeet-tdt-*.gguf`): startup failure, empty text, deadline mid-inference then restart, server killed between takes |
| 2e | 5 (full only) | A provider made the drop-in way for the real Parakeet v3 file (port 18996, no hint): `WarmUpAsync` starts it, the log names the backend crispasr chose, it transcribes; a provider whose file is gone fails the warm-up and names the file |
| 2f | 2 (full only) | A preset with `chunk_seconds=60` (Parakeet on CPU, port 18994): a 75 s take of the TTS sentence goes out in pieces cut at its pauses, and every sentence comes back exactly once |
| `omi-live` | 25 (its own mode) | Both Omi presets through `OmiTranscriber` against the live API, with the key from the Omi presets in config.json: Edge, the flagship without the list and with it, on the six clips, `all_six_joined` and `long_3x_six` (111 s, so Omi's 202 job path). Prints each transcript, any warning, and a clips-right score; checks that every take comes back and that the long one went through a job. `omi-live long` sends only `long_3x_six` to the flagship with the list (2 checks): the case where Omi drops the list |
| `qwen-live` | 22 (its own mode) | The shipped Qwen3 preset on the GPU (port 18993) over the `_join_clips.ps1 -Tails` takes with the real bias list: none comes back with the list recited, and the 111–257 s takes have every sentence and term |

The fake server runs on loopback, so providers pointed at it get the **local** deadline budget. Use a cloud provider object for cloud budgets.

## 7.2 scribe-latency: the live ElevenLabs probe

`dotnet run -c Release -- <mode> [rounds|gapSeconds] [iterations]`. It reads the `elevenlabs` key and the bias list from `config.json`. **Every mode bills real audio**; with more than 100 keyterms, each request bills at least 20 s. Audio comes from `..\CrispASR\samples\jfk.wav` and `crisp-harness\speech.wav`, plus the clinical clips in `medical` mode.

| Mode | Measures |
|---|---|
| `variants` | The shipped request vs no keyterms vs `pcm_s16le_16` (warm) |
| `conn` | Warm vs cold vs pre-warmed connection |
| `idle <sec> [n]` | Does a pooled connection survive an idle gap? |
| `stream` | Today's upload vs a probe-built streamed upload |
| `medical` | `scribe_v2` vs `scribe_v2_medical` latency, then both ± keyterms on the clinical clips |
| `medcheck` | Does Medical return word timing? |
| `preset` | The shipped `elevenlabs-medical`, keyed via `InheritFromSibling`, one request |
| `shipstream` | The **shipping** `StreamedTranscription` vs pre-warm + POST, then whether a cancelled stream is billed (reads the account's usage counter) |

## 7.3 Other tools

| Tool | What | Cost |
|---|---|---|
| `_scratch\reson8\` (`dotnet run`) | Reson8 wire-format probe against a local listener (`127.0.0.1:8899`): 53 checks | Free |
| `_scratch\reson8\run-clips.ps1` | The six clips × (no phrases, 3 terms, the full list) against the live API; CSV in `results\` | **Paid** |
| `_scratch\reson8\setup-reson8.ps1` | Installs a Reson8 key. **It stops WhisperInk, rewrites config.json (with a backup), runs `run-clips`, and relaunches `_publish`** | **Paid** |
| `_scratch\biasing\_local_bias_ab.ps1` | Local models (Granite 2b and 2b-plus, Cohere q6_k, Parakeet RNNT with `fullstop`, Qwen3, Parakeet v3, Orukeet, Parakeet Ultra, Voxtral 3B and 4B, and from 2026-12-13 Cohere Transcribe 2 three ways) × the clips × no list / the real list. `-Device N` puts every server on GPU N and `-PortOffset` moves every port, so two copies run at once, one per 3090. `-Only` picks runs, `-Extra` adds WAV files or folders, `-Drop` leaves terms out of the list, `-Fields` adds form fields to every request (`chunk_seconds=30` reproduces the recited list). `-Exe` runs another crispasr.exe (a release being A/B'd), `-Csv` writes every row to a CSV, `-Label` prefixes the server logs, `-OutDir` puts them somewhere other than `results\`, and `-ModelDir` also looks for a GGUF outside the model folder. A run can set `Conds` (which conditions it sends) and `PromptHasList` (its list is in an `--ask` server prompt, so no hotwords field is sent), as the Granite 5 runs do. Each run sends the preset's `LocalExtraParams`, and a transcript holding four or more list terms is marked `LIST?`. A server that fails, or a request that fails, becomes an `<error: …>` row. Own servers on ports 18207–18217. PowerShell 7, CUDA | Free (GPU) |
| `_scratch\biasing\_ab_compare.ps1` | The gate for a CrispASR release: compares two `_local_bias_ab.ps1 -Csv` files (the deployed exe, then the release) row by row. Fails on a missing row, a regression (empty, error, `<unk>` or the list recited where the old binary was fine), changed words outside `-Expect` (models the release is meant to change) and `-ReportOnly`, or a median over 25 % and 50 ms slower. `-Score` adds each clip's own term per run, binary and condition | Free |
| `_scratch\biasing\_score_corpus.ps1` | Scores a `_local_bias_ab.ps1 -Csv` file against the real-dictation corpus's verified references (the paragraph below): WER per run and condition, clips with no word error, the manifest's focus terms split into on-the-shared-list and on-neither, bad transcripts, the six scripted clips as an anchor, median ms. Words are compared after lower-casing, dropping punctuation and hyphens, `G.I.` = `GI` and spelled-out numbers as digits; a term counts only when its words are aligned in place. `-Misses` shows what was written in place of each missed term, `-Diffs` every word error, `-Grid` a term × run grid, `-Out` a per-row CSV; `-Units` also folds the formats a transcriber chooses between (mg = milligrams, "60%" = "60 percent", "3.2 by 2.1" = "3.2 x 2.1", "96 over 58" = "96/58", "three point two" = 3.2, mmHg, per, "2+", III, non-, apostrophes; off by default so the first corpus's published numbers stay reproducible), `-SplitScribe` splits the terms into on-the-shared-list, only-on-the-Scribe-list and neither, `-BySet` prints word error and term hits per script set, a manifest clip flagged `expectEmpty` is a take with no words and gets a `ghost` column (how many produced text), and a "recited the list" flag now means four or more list terms the reference does not contain; `-SelfTest` runs its 71 checks on the normalizer, the alignment and the term test | Free |
| `_scratch\corpus-cloud\` (`dotnet run -c Release -- --dry`, then `-- [id,...] [--reps N] [--out file]`) | Runs the real-dictation corpus through the cloud providers with the shipping transcriber classes (Omi flagship and Edge, Deepgram Nova-3 Medical, Soniox, Google Chirp 3, ElevenLabs Scribe v2 and v2 Medical, and since 2026-09-29 Mistral, for the scripted sets only), one POST per take, and writes a CSV in `_local_bias_ab.ps1`'s format plus a `Warning` column, for `_score_corpus.ps1`. **It uploads real clinical audio to those providers and bills it**: `--dry` prints exactly what would go to whom, first. The console shows no transcript; the CSV does (default `ab-corpus\results\`). ElevenLabs "BIAS" is the app's real request (the shared list plus its Scribe keyterms), "none" sends no keyterms at all. A provider that fails three requests in a row is abandoned. Left out on purpose: Modulate and Smallest.ai (rejected), Deepgram's general model, Reson8 | **Paid**, uploads audio |
| `_scratch\mistral\mistral-probe.ps1` | Mistral's live API on the six clips, the 32 s joined take, room tone and the 111 s take: wire checks (spaces in terms, chunked upload, `language` + timestamps, the pinned model, temperature), then each condition per clip, scored on the clip's own term. `-Only wire`, `-Reps N`. Transcripts to `ab-corpus\results\`. Mistral keeps inputs 30 days | **Paid** ($0.003/min) |
| `_scratch\zoom\zoom-probe.ps1 [-Bias <dir>]` | Zoom Scribe's live API on the six clips (converted to 16 kHz mono with ffmpeg, as the app records), the 32 s joined take and room tone: wire checks (auth, `en` vs `en-US`, the models, the list, `segmentation_mode`, data URL vs multipart vs raw body, the 2 MB cap on 40–111 s takes), `segmentation_mode none` by length, then each condition per clip (`nolist`, `list`, `segnone`, `pro`). `-Only wire`, `-Reps N`. The clips are git-ignored, so from a worktree pass `-Bias <main checkout>\_scratch\biasing`. Key from `%APPDATA%\.WhisperInk\zoom-api-key.txt`, else the `zoom-scribe` provider | **Paid** (20¢/h, Pro 35¢/h) |
| `_scratch\biasing\_join_clips.ps1` | Joins the clips into longer takes in `joined\` (all six, forwards and reversed; `neutral` then one clip), for `-Extra`. `-Tails` also builds 16 kHz takes padded with the owner's room tone in `tails\` (trailing silence, 30–257 s takes, takes released past the 60 s mark), which is how the recited list was found; the harness's `qwen-live` mode runs them through the app's own code | Free |
| `_scratch\web-takes\get-web-takes.ps1` | Downloads the takes elevenlabs-web saves to R2 (`eleven-takes`) into `ab-corpus\web1\raw\` and converts each to 16 kHz mono WAV in `wav\`. Read-only on the bucket, incremental. It uses this machine's Wrangler login and never prints it (`npx wrangler whoami` refreshes a lapsed one). `cf` wasn't signed in on 2026-12-06 | Free |
| `_scratch\web-takes\run-web-takes.ps1` | Runs providers over `web1\wav\`: each cloud provider in its own corpus-cloud process at once (list on and off), and `-Local` for Qwen3 Q4 and Q8 on the GPU. Results go to `web1\results\` | **Paid**, uploads audio |
| `_scratch\web-takes\score-web-takes.ps1` | Scores runs against `web1\answers.json`: short takes right, wrong, empty, text for silence and list refused; the reported takes; median ms. Also scores the text elevenlabs-web delivered. `-Cond none`, `-Misses` | Free |
| `_scratch\web-takes\consensus-web-takes.ps1` | For takes not yet in the key: scores each run against a leave-one-out consensus of the other strong systems, so the disputes can be read and judged before an answer is added | Free |
| `_scratch\web-takes\key-takes.ps1` | Builds a set's `answers.json` from agreement. A take gets an answer when at least `-Strong` (70 %) of the jurors (every cloud run and Qwen3 Q8, list on) wrote the same thing, compared loosely (`norm.ps1`'s `Loose`). Every form in that group is accepted. Writes `disputes.json` (every candidate and who wrote it, list on and off) and `checks.json` (agreed answers with a minority of two or more). Never overwrites a judged answer. Seeds from the first corpus's checked text. `-Skip` leaves out clips another key owns (short1's) | Free |
| `_scratch\web-takes\judge-takes.ps1` | Puts judged answers (`{clip: {right, ambiguous, note}}` files) into `answers.json`, normalised and marked judged | Free |
| `_scratch\web-takes\score-takes.ps1` | Scores any set against its key and keys from other sets for the same clips (short1's), by length (under 3 s, 3 s and up). Reports exact takes right, word errors, wrong, empty, failed requests, text on silence and refused recitals. `-Topic clinical\|everyday` (from `topics.tsv`), `-Cond none`, `-Only seeded\|judged\|auto`, `-Misses`, `-Out`. Fillers and stutters don't count unless `-Verbatim` | Free |
| `_scratch\web-takes\norm.ps1` | The normalisation the take scripts share: `Norm` (what counts as the same transcript) and `Loose` (number words, spacing and "okay" folded, for grouping only) | Free |
| `_scratch\short-takes\make-short-set.ps1` | Builds the short-utterance set: every delivered take of `-MaxWords` (4) words or fewer from the audio archive (`a-<take id>.wav`) and from `web1` (`w-<12 hex>.wav`), into `ab-corpus\short1\wav\` with `manifest.json`. Incremental, read-only on its sources | Free |
| `_scratch\short-takes\collect-short-results.ps1` | Gathers every line-up model's output for the short set from runs already made on the same audio (`arch1`, `web1`, the read-aloud runs, then `short1\extra\results` for the rest) into `short1\results\roster.csv`, so nothing is uploaded twice. A no-result row from Soniox, Deepgram, Chirp 3 or Omi counts as an empty answer | Free |
| `_scratch\short-takes\build-short-key.ps1` | Builds `short1\answers.json`: the read-aloud script or the owner's checked text where a clip came from those corpora, then the web key, then `judgments.json` (hand judgments), then agreement (70 % of 20 outputs). Each answer is widened to every output that says it in another form. Writes the rest to `disputes.txt`, and reports how often agreement matched the independent answers | Free |
| `_scratch\biasing\_tekken_ids.ps1` | Replays CrispASR's Voxtral 3B tokenizer on the bias list against a Voxtral GGUF's own vocabulary, and flags any term that gets a token id past the model's vocabulary ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)) | Free |
| `_scratch\biasing\_qwen3_convert.py` | Runs CrispASR's own `convert-qwen3-asr-to-gguf.py`, unmodified, without torch or safetensors installed (numpy and gguf only), to turn a Qwen3-ASR fine-tune's safetensors into an F16 GGUF; then `crispasr-quantize <f16> <out> q4_k`. Usage is in the file. Used for the medical fine-tune in [4.3](#43-context-biasing) | Free |
| `_scratch\biasing\_hotwords_ab.ps1`, `_boost_sweep.ps1`, `_cohere_baseline.ps1` | June's Cohere/Parakeet hotword and boost experiments (ports 8201–8213) | Free |
| `_scratch\biasing\_routeb_gate.ps1` | The shelved "Route B" test. Needs a patched binary at a hardcoded path | Obsolete |

**Clips** (`_scratch\biasing\clips\`, git-ignored): the owner's own voice, recorded from `RECORD_THESE.md`. Never substitute TTS for accuracy tests: the misses are speaker- and acoustics-specific. `RECORD_THESE.md` and the June scripts still call `ureterolithiasis` a control; it has since proved to be a hard term.

**Real-dictation corpus** (`%APPDATA%\.WhisperInk\ab-corpus\`, saved 2026-09-28; **not in the repo or OneDrive**, because these are real clinical dictations): 16 takes, 173 s, copied byte-for-byte from `archive\` (the first 16 clinical takes after Keep all audio went on: an attestation, exam and HPI lines, an ED course, an assessment, a plan with five drug names, and single terms). All were transcribed by `elevenlabs-medical`. The 3 takes left out were not clinical. `manifest.json` holds each clip's source take, the text as delivered, its focus terms with whether each is on the shared or Scribe list, and a `reference` for each. **The owner checked the delivered text on 2026-09-28 and said it was 100% correct**, so `reference` equals `asDelivered` for all 16 (the two clips that carried a review question, an odd-looking differential and a brand's casing, were confirmed as said). Run it through the existing tooling: `pwsh .\_local_bias_ab.ps1 -Extra "$env:APPDATA\.WhisperInk\ab-corpus\wav" -Csv "$env:APPDATA\.WhisperInk\ab-corpus\results\<name>.csv" -Label corpus-`, then `pwsh .\_score_corpus.ps1 -Csv <that file>`. The cloud providers go through `_scratch\corpus-cloud` (its `--dry` first), which writes the same format; score several files together with one comma-joined string, `-Csv "<local>,<cloud>"` (`pwsh -File` mangles a real array). **Write the CSV and the console log under `%APPDATA%`, not `_scratch\biasing\results\`**: they hold the transcripts, and the repo is in OneDrive. The server logs the script writes hold no transcript text, only each uploaded file's name (a label for the take, such as `07_mdm-mallory-weiss.wav`) and timings, so they are low-risk; `-OutDir <dir>` sends them elsewhere, and the 2026-09-28 run's are in `ab-corpus\results\server-logs\`. `_ab_compare.ps1 -Score` knows only the six scripted clips' terms, so use `_score_corpus.ps1` for this corpus. Ignore terminal punctuation when comparing, since Scribe Medical drops final periods. Nothing prunes it; add later takes as a new numbered set rather than editing this one. **A second set with an independent reference** is scripted in `_scratch\biasing\RECORD_THESE_2.md` (143 fictional lines in sets A–G, no names, plus optional noise, quiet and non-speech takes): the owner reads it, so the script is the ground truth and no transcriber's editing (Scribe's included) shapes the reference. Set B is built from the Scribe-only keyterm list, to show which entries Scribe Medical needs ([10.1](#101-waiting-on-the-owners-call)); set C's two long takes run over a minute. How to record it, and how it is to be scored (matching takes to lines, unit folding in the scorer first), are in the file. A reading page for it, `_scratch\biasing\read-aloud.html` (generated from that file, and published as a private artifact), shows one line at a time, catches each dictation as WhisperInk's paste lands and moves on, and keeps a timestamped session log the owner can copy and paste back, which makes matching takes to lines reliable. It deliberately shows no transcript, so nobody reads again until it comes out right. **Recorded 2026-09-28** (19:39 to 19:58, all through `elevenlabs-medical`): 142 clips in `%APPDATA%\.WhisperInk\ab-corpus\script2\` (`wav\` named by line id, `manifest.json` with reference = the script line, focus terms derived from the two lists with `onSharedList` / `onScribeList` flags, three non-speech takes flagged `expectEmpty`). The 144 takes matched the script by order and were checked by text; left out are B22 (the owner skipped it), Q04's partial first try, the lines never recorded (A01, A03, F07, F08, D15–D28). Results below in [4.3](#43-context-biasing). Its "noise" takes (N) are not noisy: their measured noise floor equals the quiet ones (0.0002), so treat N as a second read of A01–A10.

**Web-takes corpus** (`%APPDATA%\.WhisperInk\ab-corpus\web1\`, made 2026-12-06): the takes elevenlabs-web saves to R2 (`eleven-takes`, every take since 2026-12-01). It's the owner's real dictation through the browser mic on the desktop, and **not patient audio** (owner, 2026-12-06). There were 266 takes, 33 minutes, on 2026-12-06, and 139 of them are under 3 s.
- **Folders:** `raw\` holds each pair as saved (webm plus the worker's JSON with the delivered text, model and timing); `wav\` holds 16 kHz copies named `w-<12 hex>.wav`; `results\` holds the provider runs.
- **`reports.json`** holds elevenlabs-web's "Report a mistake" rows (D1 `eleven-reports`). A report doesn't name its take, so each was matched to its recording by text.
- **`answers.json`** is the answer key: 142 takes (the 139 short ones and the 3 longer reported ones), each with every acceptable normalised answer.
  - It came from the consensus of ten systems, with hand judgments on the 21 short takes they split on.
  - Three are marked ambiguous and need the owner's ear: `w-0c75a3133631` (*aphthous dermatitis* or *stomatitis*), `w-56379db74366` ("she's not ambulatory" or "denied ambulatory"), `w-c5e4574a4ac7` (*coitus* or *colitis*).
- **To rerun:** `get-web-takes.ps1`, then `run-web-takes.ps1`, then `score-web-takes.ps1`. Later takes have no answers until they're judged (`consensus-web-takes.ps1`). The audio is the owner's voice, so it stays out of the repo like the read-aloud set. Results are in [4.3](#43-context-biasing).
- **On 2026-12-07** the bucket held 289 takes, and nothing else on the Cloudflare account holds dictation pairs (checked read-only: every R2 bucket, D1 database and KV namespace).

**Archive-takes corpus** (`%APPDATA%\.WhisperInk\ab-corpus\arch1\`, made 2026-12-07): every take the audio archive delivered with text that runs under 6 s, from 2026-09-23 to 12-06. That's 1,395 takes and 76 minutes, with the read-aloud session left out. It's the owner's real dictation through WhisperInk's own mic, clinical and everyday mixed, so it stays out of the repo and OneDrive.
- **Files:**
  - `wav\a-<take id>.wav`, copied from `archive\`;
  - `manifest.json`: each clip's length, provider and delivered text;
  - `results\`: the 9 cloud runs and local Qwen3, list on and off. Partial runs a rate limit broke are in `results\partial\`, which nothing reads;
  - `answers.json`: the key for the 947 clips not in short1. short1's key covers the other 448;
  - `topics.tsv`: clinical, everyday or unclear, labelled from text;
  - `judge\`: the dispute batches and the judgments.
- **To rerun:**
  1. `run-web-takes.ps1 -Web <arch1>` (paid).
  2. `key-takes.ps1`.
  3. Judge `disputes.json` and `checks.json`, then `judge-takes.ps1 -Judgments <files>`.
  4. `score-takes.ps1 [-Topic clinical]`.
- **Rate limits:** run one corpus job per provider at a time. Two Soniox or Omi runs at once get HTTP 429s, which is what happened when two sessions started the same set on 2026-12-07.

**Short-utterance set** (`%APPDATA%\.WhisperInk\ab-corpus\short1\`, made 2026-12-07): 650 takes of four words or fewer. 510 come from WhisperInk's archive, which includes real clinical dictation, so the set stays out of the repo and OneDrive; 140 come from `web1`.
- **Files:** `wav\`, `manifest.json` (source take, length, the text pasted and its provider), `results\roster.csv`, `answers.json`, `judgments.json`, `disputes.txt`.
  - `clinical-clips.json` lists the 225 clips labelled clinical by hand.
  - `scored-BIAS.csv` / `scored-none.csv` hold the per-clip scores and `summary.csv` the totals.
- **Shared with another set:** the other session's `arch1` (1,395 archive takes under 6 s, 2026-12-07) covers 448 of the archive clips. Its key reads `short1\answers.json` for those, so they're judged once.
- **To add later takes:**
  1. `make-short-set.ps1`;
  2. run the line-up on the new clips only (copy them to `short1\extra\wav`, then `run-web-takes.ps1 -Web <short1>\extra -Local`; one Soniox run at a time);
  3. `collect-short-results.ps1`, then `build-short-key.ps1`;
  4. judge `disputes.txt` into `judgments.json` and build again;
  5. `score-web-takes.ps1 -Web <short1>` (`-Cond none` for no list).
  
  The answers that tell agreement from truth are the clips with an independent reference, so keep reading the 50-of-50 line.

## 7.4 What no test covers — check by hand

- **The missing-mic warning in the running app** (2026-10-12): only `MicSelection`'s choice is tested. The watch, the tones, the balloons, the labels, the menu and the switch back have **never been tried with a real unplug**. To try it: unplug the dictation mic while idle (within about 10 s: Error tone, balloon, "⚠ Mic not connected"); press and talk (Warn after the chirp, "🎙 REC ⚠ other mic", then "Mic missing!" if the stand-in hears nothing); open 🎙 Microphone (the ⚠ line on top); plug it back in (within about 6 s: "Microphone connected", the provider's name back); dictate normally. Also once: plug it back in and press at once, which should record from it without waiting for the watch. `debug.log` should show an `[mic] opening […]` line for each open.
- **The one-copy guard in the running app.** Checked once on 2026-10-30, on `b099ce7`: with the app running, a second start through `explorer.exe` was heard in 0.7 s and logged the `[startup]` line. One process was left, neither log was touched, and the foreground window stayed the same throughout. Not checked: "Already running" on the bar itself (the handler ran, but nobody reported seeing it), and the bar coming back after being hidden to the tray. To try those, start WhisperInk again while it runs, once with the bar showing and once hidden.
- **🎚 Level in the running app** (2026-11-08): the harness reads every input and sets the VEC to the 100 % it already had, but has never set a *different* level on the dictation mic (it would change the owner's gain mid-session). Its one use from the menu, at 17:48 on 2026-12-05, set the webcam standing in for the VEC (on the build before the mic found by name). After a deploy: open 🎙 Microphone (🎚 Level: 100% (max)), pick 90% (flash "🎚 Mic 90%", a `[mic] input level set to 90% …` line, Windows' slider moved, the bars a little lower), then put it back.
- **`MicCapture` with a real device**, including `PreRollRing` ordering. The "400 randomised trials" verification quoted in older notes was a one-off and **isn't in the repo**; adding it to the harness is on the backlog.
- **The keyboard hook**, suppression and the watchdog.
- **The clipboard restore** (`TextInjector`: the delay and the sequence-number guard). A harness run would clobber the real clipboard.
- **`SpeechDetector` on real silence.** Its silent cases are synthetic; the takes kept under 🔇 Judged silent are the real-world check.
- **WPF UI**: menus, dialogs, the bar, balloons, sounds.
- **The whole press → paste path** in the running app.

After touching any of these, deploy ([1.4](#14-build-test-deploy)) and have the owner try a tap, a silent hold, a normal take, a take after clicking into another window (expect "Copied — paste it"), a take over 60 s, and a take right after switching providers. Then read `debug.log` for each.

---

# Part 8 — Troubleshooting and gotchas

## 8.1 Running the app

- **Closing the bar doesn't quit.** It hides to the tray and the keyboard hook stays live (`Closing` is intercepted). Only ❌ Quit exits, or closing when `QuitOnClose` is on. The hook lives on the main window's thread, so a real exit ends dictation.
- **Two copies answer Ctrl+Space.** `_publish\WhisperInk.exe` plus an old test build (`%USERPROFILE%\WhisperInk-step0\` or `-step1\`) means double recordings and pastes. On a build before the one-copy guard ([3.8](#38-ui-menus-health-history-bundle)), so does starting `_publish` twice: the bar isn't in the taskbar, so a pinned icon doesn't show the app is running and a click starts another copy. The guard can't stop an old build, which doesn't have it. Run one. `Get-Process WhisperInk` shows the count; `MainWindowHandle = 0` is normal for this borderless, taskbar-less window.
- **An old build can be running on its own, and nothing says so.** On 2026-10-30 at 19:29 a new taskbar pin started `WhisperInk-step0` (`b0476ca`, 25 commits behind), and it worked well enough to paste a take. The pin was repointed by rewriting its `.lnk` in `%APPDATA%\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\`. The `Taskband` registry values still named `-step0` afterwards, but a click opened `_publish`, so the `.lnk` is what counts. Check the path with `Get-Process WhisperInk | Select-Object Path`, and the About box's commit. That build's source has no journal (a failed take is lost), no `SpeechDetector` (quiet speech is dropped as silence), no `TranscriptGuard`, no deadlines and no streamed upload. It never archives audio, and its first `SaveConfig` (a menu toggle or provider switch) would write `config.json` without `KeepAudio` or `StreamUpload`. It also truncates `debug.log` at launch instead of rotating it, which is why that morning's session log is gone.
- **Another app owns Ctrl+Space.** PowerToys Peek did (2026-08-28, rebound to Ctrl+Shift+Space). Symptoms: dead or erratic hotkey and `[hook-watchdog]` reinstall lines.
- **The mic used to be chosen by position**, and in any build before the missing-mic warning it still is: the setting stored only an index, so plugging or unplugging a device could shift it onto a different mic with nothing said. A build with the warning finds the mic by name and announces a missing one ([3.4](#34-capture-pipeline-miccapturecs)); check the About box's commit against `git log` to know which is running. What follows is the incident that led to it, and what to do on an older build.
  - **It happened on 2026-10-12** (and the evening before). Windows logged the desktop's dictation mic, "VEC GN-USB", leaving USB at 18:41:05. Index 0 then meant the only input left, "Microphone (Realtek USB2.0 Audio)", which has nothing plugged into it. Every take from 19:37 on was `RMS 0.00002, peak 0.0001`, over ten times below that mic's own noise in a silent room (0.00022 on 2026-09-23), and got "Too quiet? Saved ↻". Three provider switches and two restarts changed nothing, because the provider never saw audio. Those takes hold no speech; they had to be dictated again.
  - **On a build without the warning, plugging the mic back in isn't enough**: WhisperInk keeps the other input open until it's reopened. Pick the mic in 🎙 Microphone (even if it already shows ✓: the tick follows the index, not the device that's open), or restart. The 180 s idle release would also reopen it, but not with Instant start off: that evening the owner turned it off while troubleshooting, and a take made 6 minutes after the one before still ran on the dead input, the mic never having been released ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)).
  - **How to tell from outside the app:** `Get-PnpDevice -Class AudioEndpoint` lists a missing mic as `Unknown`, and `Get-PnpDeviceProperty -KeyName DEVPKEY_Device_LastRemovalDate` says when it left. In the app, the level bars lie flat while you talk ([3.8](#38-ui-menus-health-history-bundle)).
  - **It wasn't the first time.** On 2026-10-11 six takes from 18:21:20 were silent the same way (RMS 0.0000), the VEC arrived on a different USB port at 18:21:37, and dictation worked from 18:23:58. Whether it had dropped or been unplugged isn't recorded. If nobody unplugged it on either evening, suspect its cable, the port or a hub.
  - **A third time, 2026-12-05.** At 17:26:54 something on the VEC's port (root hub port 7) failed to connect: Windows logged an "Unknown USB Device (Device Descriptor Request Failed)" there. Position 0 then became "Microphone (USB Audio Device)", a webcam's microphone (USB VID_1BCF, port 9, plugged in since 2026-11-23). The webcam hears a voice across the desk, about 20 dB too quietly: floor 0.00002 against the VEC's 0.00055, and RMS 0.0006–0.0012 for speech. So most takes were "Too quiet?" and a few came through as quiet text. A 🎚 Level change at 17:48 raised the webcam's gain, not the VEC's. The VEC came back as "3- VEC GN-USB" at 17:58:44, and the restart at 18:00:46 opened it. **A floor near 0.00002 with words still getting through means the webcam, not a quiet voice.** Three drops in two months points at the VEC's cable or port 7.
- **A stuck modifier** should clear through `ReleaseAllModifierKeys()` after every take and every refused press. It releases both Ctrls explicitly: `VK_CONTROL` alone releases only the left one. The symptom is keys doing odd things and apps dinging, because every keystroke is Ctrl+key. If one persists, tap that key once, and capture `debug.log` around it. To see what Windows thinks is held, query `GetAsyncKeyState` for 0xA0–0xA5 (bit 0x8000 = down).
- **The first take after 180 s idle has no pre-roll.** The warm mic is released (`WarmMicIdleSeconds`) and reopening costs ~130 ms, which can clip the first syllable. That's the trade for the Windows mic-in-use indicator; set it to 0 to hold the mic while running.
- **Slow CPU inference on the laptop is usually the power plan.** Balanced pins the Ryzen at base clock even when plugged in, roughly halving ASR speed. Use Ultimate Performance:
  ```powershell
  powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61
  powercfg /setactive 5898ace7-acb8-479d-b9c1-54af0f151d1b
  ```
  The symptom: RTFx 1–1.5× where 2–3× is expected.
- **The .NET 8 *Desktop* Runtime** is needed for framework-dependent builds. The self-contained `_publish` build carries its own.

## 8.2 Dictations

- **"Where did that dictation go?"** Check ↻ Unsent dictations (not delivered, with the reason), then History (delivered, including clipboard-only), then `debug.log` around that time. `[unsent] kept …` gives the reason, with the transcriber's `HTTP` or error line just before it. A failed request logs no `[error]`; a deadline, no text for real sound, or a mic failure does.
- **Every take fails with 401 on a hand-added provider.** Check the `Active provider: … (auth=…)` log line. ElevenLabs hosts now resolve a blank header to `xi-api-key`; any other service needs the right `AuthHeaderName` typed in.
- **A take vanished with a quiet blip, or "Too quiet? Saved ↻".** The silence gate judged it silent. It's under ↻ Unsent → 🔇 Judged silent (the newest 5), ready to retry. If real speech keeps landing there, compare the `[skip]` line's RMS, floor and speech values with [3.4](#34-capture-pipeline-miccapturecs).
- **Your old clipboard was pasted instead of the dictation.** The app handled the Ctrl+V after WhisperInk had put the old clipboard back. Raise `ClipboardRestoreMs` ([3.7](#37-delivery-textinjectorcs-mainwindowdeliverasync)). The dictation itself is in History.
- **"Copied — paste it" when you didn't expect it.** The window the take started in wasn't in front at delivery: you clicked elsewhere, or Windows refused the focus switch. The text is on the clipboard. This is by design.
- **"No text!" on a take with real speech.** The backend answered with nothing. For local models that's almost always a server problem (see 8.3). For cloud, look at the `HTTP` line.
- **A local preset transcribes badly or with the wrong model.** Check which GGUF `LocalModelGlob` actually matches (the first `EnumerateFiles` hit wins). See [6.1](#61-add-a-provider).
- **`debug.log` is per session.** The previous one is `debug.previous.log`, and a second restart overwrites it, so grab a support bundle before restarting after a failure. Timestamps are time-only; the header line has the date.

## 8.3 Local ASR

- **A silent exit or empty transcripts means a missing DLL.** Exit code `-1073741515`. Re-run `scripts\update-crispasr.ps1`, which deploys every DLL and restores on a failed smoke test. For source builds, copy all `*.dll`.
- **The first take on a local preset takes seconds.** It spawns the server and loads the model: 1.5–3 s when warm, up to 120 s for a cold CUDA load. Switching providers drops the old server.
- **Search `CrispAsr(` in `debug.log`.** What each failure logs:
  - a server death: the server's last 20 output lines and the exit code;
  - an empty result: the last output lines, without an exit code (the server is still running);
  - a missed health check: the output, without an exit code;
  - a non-2xx answer: a body preview.
- **A model copied into the model folder isn't offered under ➕.** The `[models]` lines say why: still being copied (⏳ in the menu, and offered once the copy ends), not a readable GGUF (⚠; a truncated download says "ends inside its header"), not speech-to-text (a voice, a punctuation or language-ID model), or a provider already loads it. That last one includes a loose glob: `cohere-gguf-server`'s `cohere-transcribe-*.gguf` takes any Cohere quant ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)). The menu shows the scanner's last result and asks for a new scan each time it opens, so reopening it helps.
- **A take ends with the bias list ("Ascites, syncopal, …") or a sentence nobody said.** The server cut the take after the speech had stopped, and a local speech-LLM filled the silent last piece ([4.3](#43-context-biasing), [10.2](#102-known-bugs-found-in-the-2026-09-23-audit)). Since 2026-09-25 WhisperInk cuts Qwen3's long takes itself, so it shouldn't happen there; look for `sent in N pieces` in the log. Another local speech-LLM (Granite, or one added with ➕) still gets the server's 30 s pieces. On v0.8.30 Granite did this on a 220 s take, but the deployed v0.8.38 drops a piece with no speech in it (#471), and on 2026-09-28 none of the `-Tails` takes brought the list back. A piece holding only a click or a cough could still get through ([10.3](#103-backlog)). The take counted as delivered, so fix the text by hand. **Since 2026-09-28 the app itself catches this** (`TranscriptGuard`, [3.10](#310-dispatch-and-the-transcriber-contract)): a take that is only the list is refused ("List only! Saved ↻", `[error] … returned your term list, not speech`), and a list written after real text is delivered with "⚠ Check the text!". It needs a build with the guard: check the About box's commit against `git log`.
- **A local model returns a page of `<unk>`.** A bias term its tokenizer can't handle, and WhisperInk pastes it ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)). Voxtral 3B did this on CrispASR v0.8.30 through v0.8.37 whenever the list contained "epigastric"; the deployed v0.8.38 fixed it. If it shows up again, first check that `crispasr.exe --version` says 0.8.38 or later (a rollback to `.old-2026-09-28-1302\` brings it back), then find the term: `_scratch\biasing\_tekken_ids.ps1` for Voxtral, otherwise try the list without some terms (`_local_bias_ab.ps1 -Drop`), or switch provider.
- **A model added from the menu didn't load.** Its `CrispAsr(local-…)` lines carry crispasr's own output; the usual cause is a model newer than the deployed CrispASR. WhisperInk switched back to the provider before it and kept the added one in the list; delete it in ⚙ Configure Providers, or update CrispASR ([5.2](#52-updating-prebuilt-releases-the-normal-path)) and switch to it again.

## 8.4 Config and settings

- **`config.json` is rewritten from memory** on every save (provider switch, settings dialog, menu toggles). Edit it by hand only while WhisperInk is **not** running, back it up first (`config.json.bak-<stamp>`), and match the existing JSON types. A wrong-typed value can make the next launch **overwrite the file and drop the API keys** ([3.2](#32-configuration)).
- **`*ExtraParams` values must be strings**: `{"vad": "true"}`, not `{"vad": true}`. Other types are silently dropped.
- **Saving the settings dialog normalizes some fields** on every provider shown in it that session. A language of `auto` or `nl,en` becomes `en`, and a trailing `/` is stripped from URLs, which breaks Smallest.ai's endpoint. Fix those in config.json afterwards.
- **A keyless server elsewhere on the LAN gets "No API key!".** Only `localhost`, `127.0.0.1` and `[::1]` count as local. Give it any placeholder key.
- **A provider field resets every time the settings dialog opens.** `ProviderSettingsWindow.CloneProvider` is missing that field. A field that never loads at all is missing its `LoadConfig` block ([6.2](#62-add-a-field-to-apiprovider)).
- **A deleted default provider keeps coming back.** Delete it from `CreateDefaults()` too.
- **A changed default doesn't reach existing configs.** Use `RepairSupersededDefault` ([6.3](#63-change-a-shipped-default)).
- **`LoadConfig` catches all exceptions.** A malformed value can abort the load and leave defaults in memory, and `Config error: …` in the log is the only sign. Guard new reads by `ValueKind`.

## 8.5 Building and tooling

- **`UseWindowsForms` alongside `UseWPF`** adds global usings that collide (`Application`, `MessageBox`, `Clipboard`, `Color`). The csproj removes them, including in a `BeforeCompile` target for the generated `wpftmp` project. Tray code uses fully qualified WinForms names.
- **The version stamp:** the csproj writes `git rev-parse --short HEAD` into `SourceRevisionId`, and the SDK appends it (`1.0.0+<hash>`). Setting `InformationalVersion` by hand double-appends.
- **In single-file publish `Assembly.Location` is empty.** Use `Process.GetCurrentProcess().MainModule.FileName` or `AppContext.BaseDirectory`.
- **Never run `publish.ps1` while WhisperInk runs**: it deletes `_publish\` first. Use the staged deploy in [1.4](#14-build-test-deploy).
- **An XML comment can't contain `--`.** It broke a csproj once.
- **`_scratch` has its own projects.** The app csproj excludes `_scratch\**` from compile, or a harness `Program.cs` gets compiled into the app (a confusing duplicate-attribute error in a `_wpftmp` project).
- **WAV headers aren't always 44 bytes.** `System.Speech` and NAudio write an 18-byte fmt chunk, making a 46-byte header. Find the `data` chunk (`StreamedTranscription.PcmLength` does).
- **Fake-server tests run on loopback**, so a provider pointed at them gets the *local* deadline budget. Use a cloud provider object when testing cloud budgets.
- **`.claude\worktrees\` holds old session worktrees** with stale copies of the source. Exclude `.claude` from repo-wide searches, or they'll show old code.
- **Line endings:** the working copies are CRLF. The Edit tool preserves them; `sed -i` inserts can create LF lines. Git normalizes the diff, but keep files consistent.
- **This machine** has Python 3.13 (`py`, checked 2026-09-28; it had none before), Node 24, PowerShell 7 (`pwsh`), Git Bash and CMake. Unsloth Studio keeps its own Python in `%USERPROFILE%\.unsloth\studio\`; leave that one alone. `gh` is authenticated for `praxeo`.
- **Unrelated but recorded:** the Home Assistant `update_automation` MCP tool is broken on the owner's instance. Edit its YAML by hand.

---

# Part 9 — History and decisions

## 9.1 Timeline

All 93 commits (as of 2026-12-13) are linear except one merge, `34f8c24` (2026-11-25); otherwise feature branches are fast-forwarded into `main`.

| Date | Commit(s) | What changed |
|---|---|---|
| 2026-04-09 | `5c3cf80`, `07bf155` | First app: ONNX Cohere, a prompt window, a FastAPI Cohere server (`server\`) |
| 04-18 → 04-20 | `9a98afd`, `a0d491f`, `ba65d25`, `e1dc9b8`, `30f9fde`, `81a1798` | CrispASR GGUF transcribers, Scribe keyterms, the Parakeet preset, **additive merging of new defaults**, auto-spawned local servers, Cohere Q4/Q6_K |
| 04-20 | `8a0836d`, `159f2af`, `a4fdf81`, `b26a179`, `3c11ab1` | Git-hash version stamping, install scripts, tray + health probe + support bundle + diagnose, the GPU-backend setting, Voxtral local |
| 05-03 | `52ecb1d` | Granite Speech 4.1 local |
| 05-12 → 05-18 | `fcd39f2`, `cceb2a6` | Scribe `tag_audio_events`/`no_verbatim`; clipboard preserved across dictations |
| 05-26 → 05-27 | `68a7318`, `5f66c01` | Google Chirp 3; **one `ITranscriber` + factory** (four Cohere classes deleted) |
| 06-09 | `677ae86`, `626022f`, `5d00de0`, `bf3ad49` | `update-crispasr.ps1`, server `hotwords`/`beam_size` (v0.7), **one menu tree for tray and bar**, hook and injector extracted, `Interlocked` state |
| 06-12 | `558a8e2`, `fcdde88`, `c78ecef`, `106455d` | Hotword A/B tests (Cohere is a no-op, Parakeet weak); Parakeet RNNT + server punctuation; Soniox |
| 06-13 | `c94786a`, `ae223a9`, `7dc52bc`, `0774501` | **Realtime, AI-edit and med-correction removed**; **one shared bias list, routed natively**; Parakeet boost not on by default; truecase and extra-params fields |
| 06-14 | `6e1fa03`, `e9ccd50` | Deepgram (general + Medical); ONNX Cohere removed |
| 08-28 | `a721ce9` | Keyboard-hook watchdog |
| 08-29 | `176d4a6`, `b0476ca` | **Warm mic + pre-roll**, persistent audio out, no mis-press lockout; Reson8, Modulate, Smallest.ai; the Qwen3-ASR 1.7B local preset |
| 09-23 | `fef3ba2`, `a16352c` | **Never lose a dictation**: deadlines, the journal, loud failures, ElevenLabs request parity (ported from elevenlabs-web) |
| 09-23 | `a9e288a` | **Scribe Medical preset**, ElevenLabs auth resolution, sibling key inheritance, the Granite glob fix, a 9-min pool + keep-alive + pre-warm, **the streamed upload** |
| 09-23 | `8c0a52d` | This file rewritten and audited against the code |
| 09-23 | `82fbe2c` | **Quiet speech no longer dropped as silence** (`SpeechDetector`), takes judged silent kept, a 1 s clipboard restore that never clobbers a newer copy. The desktop ran `SilenceThreshold` 0.001 for a few hours before it, as a stopgap |
| 09-24 | `29b2c79` | **Drop-in local models**: a GGUF copied into the model folder is offered under 🔌 Provider ▸ ➕ and becomes a provider in one click, loaded at once (`LocalModelDiscovery.cs`, `WarmUpAsync`); `scripts\get-model.ps1`; crispasr's backend detection checked for every model on disk, so added models pass no `--backend` |
| 09-25 | the two commits after `ecd81e2` | Voxtral Mini 3B measured: the best local model without a list, and a CrispASR tokenizer bug that breaks it with the owner's list. **Qwen3 no longer recites the bias list into long takes**: 60 s pieces, and WhisperInk cuts a longer take at its own pauses (`LocalTakeSplitter`); [CrispASR#471](https://github.com/CrispStrobe/CrispASR/issues/471) filed |
| 09-28 | the commit after `59dc0df` (no app code changed) | **CrispASR v0.8.38 deployed** after an A/B against v0.8.30 ([5.2](#52-updating-prebuilt-releases-the-normal-path)): upstream's fixes for #471 and #472, so Voxtral 3B works with the list and no server-cut piece of silence reaches a model; Parakeet v3's encoder scaling fixed. With it, the A/B tooling: `_local_bias_ab.ps1 -Exe/-Csv`, `_ab_compare.ps1`, `update-crispasr.ps1 -Zip` (and `-Tag` required), `restore-crispasr.ps1` |
| 09-28 | `474c4f0` | **Omi Health provider** (`OmiTranscriber`, presets `omi-medical` and `omi-medical-edge`, both English): `vocabulary` as a JSON array, takes over 60 s through Omi's job path, one retry on capacity; harness section 1c and `omi-live`. With it, the local-model survey: Canary-Qwen 2.5B and Gemma 4 E2B measured and rejected, 249 list terms measured on Qwen3, and the candidates still untested (VibeVoice-ASR, MedASR, Omi Med STT) |
| 09-28 | the commit after `474c4f0` | **Keep all audio**: with `KeepAudio` on, the journal moves every take it would delete to `archive\yyyy-MM\` with its text and provider (`UnsentTakes.ArchiveFolder`, `Retire`), and never deletes audio. With it, the live results: both Omi models rejected for charting (the flagship dropped the list on a 111 s take), VibeVoice-ASR rejected for push-to-talk; `omi-live` reads WAV lengths from the header |
| 09-29 | `c1006e5` | **TranscriptGuard** (a transcript that is the bias list is never pasted) and `ITranscriptWarning` (Omi's dropped list); the corpus scorer, the cloud corpus runner and the read-aloud script |
| 09-29 | `581ee96` | **No more stuck Ctrl**: a press refused for a missing key or a busy take releases the modifiers, and "No API key!" gets the Error tone, a balloon and a log line. Mistral's `context_bias` goes as one field per term |
| 09-29 | `3901b4d` | **Mistral works**: a list term with a space failed every request (400), so phrases go with underscores. Keyless providers say "(no key)" in 🔌 Provider; `Language` "auto" sends no language field to OpenAI-style providers |
| 09-29 | the commit after `3901b4d` | **Mistral tuned from live measurement**: segment timestamps (they make its list work, and feed the incomplete-transcript check), the model pinned to `voxtral-mini-2602`, text trimmed. Measured on the clips and the read-aloud set |
| 10-12 | the commit after `4a69885` (branch `fix/real-level-bars`) | **The recording bars show the mic's real level**, on a decibel scale, instead of a random animation. Built the evening the dictation mic dropped off USB and every take was recorded from an empty input while the bars danced ([8.1](#81-running-the-app)) |
| 10-12 | `23ef0d4` (built on `fix/real-level-bars`; committed 11-25 with other desktop work) | **A missing microphone is announced, not silently replaced**: the chosen mic is saved and found by name (`MicSelection`, `SelectedDeviceName`); another input stands in when it's gone, with an Error tone, a balloon, "⚠ Mic not connected" and a cue at every take; a 3 s watch notices it leaving and coming back; the menu's tick follows the name; every open logs its device |
| 10-30 | `89f8c0b` (branch `feat/zoom-scribe`, off `b1cab35`) | **Zoom Scribe Pro provider** (`ZoomScribeTranscriber`, preset `zoom-scribe`): multipart upload, `en-US`, Zoom's voice-activity detection off with an on-again retry when the answer is empty, takes over 29 s cut at their pauses; harness section 1d, `_scratch\zoom\zoom-probe.ps1`, corpus-cloud support. Measured on the clips, the real takes and the read-aloud set ([4.14](#414-zoom-scribe)) |
| 10-30 | `b099ce7` (same branch) | **One copy at a time** (`SingleInstance`): starting WhisperInk while it runs now shows the running copy's bar instead of starting a second copy that answers Ctrl+Space too. Built the evening a click on a pinned icon was found to do that |
| 11-01 | `2b586cd` (same branch) | **Zoom text from its own silence detection is delivered with a warning**, since that detection can leave out words and nothing would otherwise show it. The warning everywhere now says "⚠ Check the text!" rather than "⚠ Check terms!" |
| 11-08 | `5077399` (branch `feat/mic-level`, off `feat/zoom-scribe`) | **The mic's input level in the menu**: 🎙 Microphone ▸ 🎚 Level sets Windows' own input volume for the mic being recorded from (`MicLevel`, Core Audio), at the owner's request. No gain stage of WhisperInk's own ([9.2](#92-decided-against-dont-re-propose-without-new-evidence)) |
| 11-25 | `34f8c24` (merges `0a08f39` and `23ef0d4`) | **The desktop's uncommitted work merged into `main`**: the mic found by name, harness checks and bias tooling, beside Zoom, the one-copy guard and 🎚 Level. The merge kept the desktop's copy of this file and of the harness whole, which dropped main's Zoom, one-copy and 🎚 Level docs and harness sections; they were put back on 2026-12-05. Deployed on 2026-12-05, after the VEC's third drop off USB |
| 12-06 | `46408ec` (branch `feat/soniox-v6`; deployed 18:36) | **Soniox v6, with strict English and a medical context**: `stt-async-v6` shipped, a config on v5 repaired (Soniox removes v5 on 2026-12-15); `language_hints_strict` for a single language and two `context.general` pairs on every request, at the owner's request, measured neutral. The corpus runner pins each model and gained Scribe v3, Soniox v6 (four ways) and Voxtral 3 Small and Mini; all were measured on both corpora ([4.3](#43-context-biasing)). Also the docs and harness sections the merge `34f8c24` had dropped |
| 12-13 | `c6c3981` (branch `docs/crispasr-0859-short-takes`; no app code changed) | **CrispASR v0.8.59 deployed** after an A/B against v0.8.38 run on both GPUs at once (`_local_bias_ab.ps1 -Device`/`-PortOffset`) ([5.2](#52-updating-prebuilt-releases-the-normal-path)). **Cohere Transcribe 2** measured and not wired in ([4.3](#43-context-biasing)); Qwen3 switched to Q8_0 on the desktop. Also the short-take test sets' tooling (`_scratch\web-takes`, `_scratch\short-takes`, 2026-12-06/07) |

## 9.2 Decided against: don't re-propose without new evidence

| Idea | When | Why not |
|---|---|---|
| Realtime/partials dictation mode | Removed 06-13 (`c94786a`) | Complexity for no clinical benefit at the time. CrispASR's `--ws-port` (whisper-only) is the path if it returns |
| LLM "AI-edit" or medical-correction post-processing | Removed 06-13 | Rewrites clinical text unpredictably, and it caused problems. A *deterministic* rule would still need the owner's sign-off |
| Parakeet `HotwordsBoost` on by default | Reverted 06-13 (`7dc52bc`) | Boost 10 with a real list garbled neighbouring words |
| Cohere decoder prompt-conditioning ("Route B") | Shelved 06-14 | Fixed one clip, broke another and a control |
| LFM2-Audio local preset | Trialled and removed 06-14 | CUDA flash-attention crash; CPU-only was 2.4× realtime with double periods |
| ONNX Cohere provider | Removed 06-14 | Superseded by CrispASR GGUF |
| Modulate Velma 2 as the default | Rejected 08-29 | A 6× latency variance spike, 0/5 first-word capitalization, and English Fast discards bias terms |
| Smallest.ai for clinical use | 08-29 | No biasing; Pulse Pro wrote *hematemesis* for *hematochezia* |
| Truecasing (`LocalTruecaseModel`) | Wired 06-13, off | Upstream models over-capitalize or do nothing |
| Scribe v2 Realtime | 09-23 | Keyterms ≤50 terms of ≤20 chars, less accurate than batch per ElevenLabs, costs more, no Medical variant |
| `file_format=pcm_s16le_16` without streaming | 09-23 | Measured no gain |
| A gain stage, auto gain, echo cancellation or noise suppression in WhisperInk | 11-08 | A multiplier raises the room noise with the voice, so it can't make a take clearer; auto gain adapts during the first syllable the pre-roll exists to keep; push-to-talk has no echo to cancel; ElevenLabs evens out the level itself. The owner's VEC has no Windows effects to switch on either. Measured that day over 2,173 takes: nothing wrong with the capture ([3.4](#34-capture-pipeline-miccapturecs)). The level control is Windows' own setting instead |
| A regional ElevenLabs host | 09-23 | Global routing already lands in `us-central1` |
| Granite as a biased local option | 09-23 | Biasing rewrote a correct term; lowercase output |
| Canary-Qwen 2.5B, Gemma 4 E2B | 09-28 | Canary-Qwen: 0/3 hard terms and can't take the list. Gemma: invented six sentences after a clip |
| VibeVoice-ASR 7B for dictation | 09-28 | Short takes come back as "[Unintelligible Speech]", "[Music]" or invented text, with or without the list. Only good on long recordings in one pass |
| Omi Health (flagship or Edge) for charting | 09-28 | Flagship: *haematemesis* without the list, a broken control with it, and the list silently dropped on a 111 s take. Edge, the open model: Parakeet v3's misses, slowly. The presets stay in the code. **New evidence, same day**: on 16 real takes the flagship with the list scored 2.4 %, second only to ElevenLabs ([4.3](#43-context-biasing)), so it is a candidate second opinion for takes under a minute, not a replacement; the list dependence and the long-take drop still hold |
| Granite Speech 5.0 2B | 11-22 | Ties Qwen3 on the read-aloud set (7.3 %) and trails it on real dictation (4.4 against 3.4 %). Writes *hyperkalemia* for *hypokalemia* and *hypertensive* for *hypotensive* whatever the prompt, and with the list no capitals or punctuation. CrispASR's own prompt for it rewrites a control. It needs CrispASR v0.8.45 or later and a prompt set at server start ([4.3](#43-context-biasing)) |
| Musci-ASR-qwen-1019 (a GRPO fine-tune of Qwen3-ASR 1.7B) | 11-22 | Worse than its base on both corpora (real 4.1 against 3.4 %, read-aloud 9.0 against 7.3 %, with the list). It writes numbers as words and acronyms as letters, and wrote *pentosan* for *pantoprazole*. Its leaderboard gain is on the public sets it was tuned on, not the held-out ones ([5.1](#51-current-deployment)) |
| Qwen3-ASR-1.7B-EN-Medical (`yuriyvnv`, a medical fine-tune of Qwen3-ASR 1.7B) | 11-23 | With the list it recites the list after short takes, the original in Qwen's own code too: TranscriptGuard would refuse 13–16 takes against base Qwen3's 3. Without the list it is 7.1 % on real dictation against base Qwen3's 3.4 % with the list. It still invents words after short takes. (The first Q4_K numbers, 38.8 % and 14.6 %, were mostly quantization damage; Q8_0 matches the original.) Its own card shows no gain on its medical test set ([4.3](#43-context-biasing)) |
| Cohere Transcribe 2 as a local preset | 12-13 | The best local model without a list (read-aloud 6.0 % against Qwen3's 8.8 %), and it writes nothing for non-speech. But it reads a list only at server start, so using one needs new plumbing, and that list turned a correct *ureteral colic* into *ureterolithiasis* and wrote "Poor dick chest pain". With lists, Qwen3 Q8_0 beats it on every set, most on the owner's short clinical takes (89.8 against 80.4 %). It writes *melanoma* for *melena*, *perineal* for *peroneal* ([4.3](#43-context-biasing)) |
| Scribe v2 Medical as the everyday provider | 12-07, the owner's call | On the owner's real short takes it's the weakest ElevenLabs model (121 of 136, against Scribe v3's 131), and it gets 2 of the 8 words the owner reported wrong. It made the same mistakes through WhisperInk's request as through the browser, so the fault is the model. With WhisperInk's long list it writes list terms into short takes ("MVC" for *CBC*). On long dictation it's no better than Scribe v3 (1.0 against 1.2 % on the read-aloud set, within noise), and it writes *hyperglycemic* for *hypoglycemic* ([4.3](#43-context-biasing)). On WhisperInk's own clinical phrases of 3–6 s it's level with Scribe v3 (62 against 59 of 69, 2026-12-07), so the case against it rests on single words. Scribe v3 replaces it. The preset stays in the code |

---

# Part 10 — Roadmap and open questions

## 10.1 Waiting on the owner's call

- **Which provider for single utterances?** (2026-12-06, [4.3](#43-context-biasing)). Half the owner's takes are under 3 s. On those real takes Soniox v6, Scribe v3, Chirp 3 and Zoom tie, and Scribe v2 Medical is behind them.
  - **WhisperInk:** keep Scribe v3, active since that evening. It's tied best on the real short takes, gets 7 of the 8 reported misses, and is about 6 times faster than Soniox.
  - **Soniox v6** is the most robust on a word that isn't on the list, but makes every take wait about 2 s.
  - **Both at once:** sending takes under about 3 s to Soniox v6 and the rest to Scribe v3 would get both. Not built. The streamed upload can be cancelled for free when a take turns out short.
  - **The short-utterance set (2026-12-07, 650 takes) agrees:** Scribe v3 is within noise of the best on the clinical short takes (93.3 % with the list against 94.7 %), and better than Soniox and Chirp on everything else.
    - Two questions remain. Soniox is still the most robust without a list (89.3 % clinical against v3's 77.8 %).
    - Does Soniox's medical context cost it the non-clinical takes (80 %)? Plain v6 on the 405 non-clinical clips would answer that for cents.
    - Two clinical clips wait for the owner's ear ([4.3](#43-context-biasing)).
  - **The short-phrase set agrees too** (2026-12-07, 1,369 archive takes under 6 s, [4.3](#43-context-biasing)).
    - Zoom leads (93.0 %, and 104 of 121 clinical without the list), about a point ahead of Scribe v3 (91.7 %). Making Zoom the primary would mean about 1 s a take, not streamed, against Scribe v3's 0.3 s ([4.14](#414-zoom-scribe)).
    - Soniox comes last (81.1 %), so sending short takes to Soniox would lose more on everyday dictation than it gains on clinical words that aren't on the list. The "both at once" idea above isn't worth building.
    - Recommendation unchanged: Scribe v3.
  - **elevenlabs-web:** its main service is still Scribe v2 Medical, the model behind every reported miss. Scribe v3 has been a choice in its Options since its PR #85. That's the owner's switch; the repo is read-only for WhisperInk work.
- **Take "Unsloth" and "Qwen3-ASR" off the shared list.** The owner added them on 2026-09-28 to test local models. On the web takes Scribe wrote them into dictation: "Unsloth knee sprain", and "Qwen3 ASR" for *clindamycin* (Scribe v2 and v2 Medical, through WhisperInk's request). Remove them in 🎯 Context Bias Terms.
- **Stop sending the shared list to Mistral's Voxtral 3?** (2026-12-06, [4.11](#411-mistral-openai-cohere-cloud)). The list is what makes it write *dysphagia* for *dysphasia*, *perineal* for *peroneal* and *hematemesis* for *hemoptysis*; without it those are right, at a cost of more errors elsewhere (2.4 → 3.6 % on the read-aloud set for Small 3). That needs a per-provider "don't send the shared list" switch, which doesn't exist. Not worth building while Mistral is only a second opinion.
- **Keep Soniox's strict English and medical context?** Built at the owner's request on 2026-12-06 and on by default. Measured neutral on both corpora ([4.6](#46-soniox)): no clinically different word added or removed, scores within three words. Recommendation: keep strict English as asked; the context can stay or go.

- **Qwen3 at Q8_0 for every install?** The owner said yes to Q8_0 on 2026-12-13, and the desktop runs it ([1.2](#12-current-state-2026-09-28)). Measured 2026-11-23 ([4.3](#43-context-biasing)): with the list it halves the errors on real dictation (1.7 against 3.4 %; 14 of 16 takes perfect) and cuts the read-aloud set from 7.3 to 5.0 %, at the same speed, with no new list recitals and no clinically opposite swaps. Cohere Transcribe 2, measured 2026-12-13, doesn't change this: Q8_0 with the list beats it on every set, and it's 89.8 against 80.4 % on the short clinical takes.
  - **Done on the desktop alone:** the file moved from `staging-models\` into `cohere-gguf\`, and `qwen3-asr-1.7b-local`'s `LocalModelGlob` set to `qwen3-asr-1.7b-q8_0.gguf` in config.json with WhisperInk closed ([3.2](#32-configuration)). The Q4_K stays in the folder, so ➕ now offers it.
  - **Not done, for every install:** prefer the Q8_0 in `CreateDefaults()`, with a `RepairSupersededDefault` case. A machine without the file, like the laptop, would then find no model, so that route needs a fallback to the Q4_K. Only worth building if another machine gets the file.
- **Scribe Medical's punctuation.** It drops final periods more often than Scribe v2. The options:
  - accept it;
  - switch back to `elevenlabs`;
  - add a deterministic "end with a period" rule. That's post-processing, so ask first.
- **The keyterm list.** 249 terms bill every take as at least 20 s, and Medical got the clinical clips right with none. Trim it below 100 (keep names, brands and wound-care products) after a few days on Medical? First data (2026-09-28, [4.3](#43-context-biasing)): on 16 real takes Medical with **no keyterms at all** got every term right except the brand *Algidex Ag*, and the 228-term list changed nothing else beyond a word of rep-to-rep noise. It is one GI-heavy corpus with one brand, so the wound-care products are untested. **Second data, on the read-aloud script that does test them (2026-09-28, [4.3](#43-context-biasing)):** of 130 Scribe-only chances Medical gets 112 right with no Scribe list and 128 with it, and 14 distinct terms (mostly wound-care products, a few eponyms and spellings) account for the difference. Half the list's entries (123) were exercised; the rest are untested. **Recommendation from the data:** replace the 228-term Scribe list with the 67 in `script2\lists\` (60 recommended plus 7 extras: 85 sent with the shared 18, 0.6 % against 1.0 % on the script, no clip worse). Do it in ⚙ Configure Providers on both ElevenLabs presets, not by editing config.json ([3.2](#32-configuration)). Then record a short set that uses the 122 untested entries (this time including the 77 dropped) to confirm nothing was lost.
- **Transcripts at rest.**
  - They sit in `debug.log` (`result:` and HTTP-preview lines), `history.json`, `unsent\`, the Desktop support bundle, and `MyRecordings\temp_audio.wav`. The last two are OneDrive-synced.
  - With Keep all audio on (the owner's choice, 2026-09-28), `archive\` also holds every take's audio and text for good, unencrypted, on this PC only.
  - The options: a "no transcripts in the log" switch, redaction at bundle time, and moving the debug WAV out of OneDrive.
- **A Mistral-only word list** (asked for on 2026-09-29, then deferred in favour of pushing a stable build). The design: Mistral gets the shared list plus a short list of its own, merged and deduplicated under its 100-term cap, the way Scribe's `ScribeKeytermsRaw` works. The owner's view: only a few terms really matter. The data agrees. Against the shared list alone, the 85-term recommended list fixed 16 misses on the read-aloud set: *serosanguineous* (3 lines), *epibole* (2), *Vashe*, *Hydrofera Blue Classic*, *Aquacel Ag ribbon*, *Medipore*, *Endoform*, *Profore*, *Marjolin's ulcer*, *probe-to-bone*, *eschar*, *CrispASR*, *Voxtral*. It **broke one**: N04's *ascites* became "vashes", pulled toward *Vashe*. So a short list of about 13 terms, then a re-run of the set (`corpus-cloud mistral --terms <shared + those>`), with the caveat that they were picked from this same script. The dangerous misses (*dysphasia*, *epinephrine*, *peroneal*, *labetalol*, *ondansetron*) were on no list Mistral was sent, so whether a list fixes them is untested. Adding them would also need a check that the list doesn't pull a spoken *dysphagia* or *norepinephrine* the other way, as *Vashe* pulled *ascites*.
- **A Zoom-only word list**, the same idea for `zoom-scribe` (2026-10-30). Most of Zoom Pro's read-aloud errors are wound-care brands on Scribe's own list, which Zoom isn't sent (114/130 Scribe-only terms; [4.14](#414-zoom-scribe)). Zoom takes ≤100 phrases, so the shared 18 plus up to 82 of its own. Its saved Vocabulary Asset (`vocabulary_id`) is no way round that: the same 100-phrase limit, and a request can't use one beside an inline list (Zoom's docs, checked 2026-11-01). Untested; if built, re-run `corpus-cloud zoom-scribe` on the read-aloud set, with the same in-sample caveat as the Scribe lists.
- **A local model as the primary?** `qwen3-asr-1.7b-local` is the candidate: 6 of 6 clips with the list. `voxtral-local` (Voxtral Mini 3B) works with the list since CrispASR v0.8.38 (2026-09-28) and uses a take's context best, but misses *ureterolithiasis* on the clip alone ([4.3](#43-context-biasing)). First measurement on real recordings (2026-09-28, 16 takes against Scribe Medical's verified text, [4.3](#43-context-biasing)): Qwen3 with the list 3.4 % WER and 10 of 16 clips perfect, and it wrote *hematochezia* for a single spoken *hematemesis*. That doesn't support making a local model the primary.
  - **Nothing open beats it (survey, 2026-09-28).** Qwen3-ASR 1.7B leads the Open ASR Leaderboard's open models on general English (4.31% average WER), and no open model has third-party medical numbers. The cloud lead is medical training data. Canary-Qwen, Gemma 4 E2B, VibeVoice-ASR and Omi Med STT (hosted) were measured on the clips and lost ([4.3](#43-context-biasing)). The candidates:
    - **VibeVoice-ASR 7B** (Microsoft, Jan 2026; `cstr/vibevoice-asr-GGUF`, q8_0 9.45 GB): a CrispASR drop-in (`vibevoice`), and the only open model trained to read a keyword list. CrispASR takes the list only as `--context` at server start (`params.context`; there's no per-request field, checked in v0.8.38's `crispasr_server.cpp`), so using it for real means a respawn when the list changes. General WER 5.58%. **Measured 2026-09-28: built for long recordings, unfit for push-to-talk.** On 5 s clips it scored 1/6 without the list and 3/6 with it, turning whole clips into "[Unintelligible Speech]", "[Music]" or invented sentences, at 16 kHz too. On a 111 s take in one pass with the list it was perfect; in 30 s pieces it wasn't.
    - **Google MedASR** (105M CTC, Dec 2025, HAI-DEF terms): the only open model trained on physician dictation, with self-reported WER far below Whisper's on Google's private dictation sets. But CrispASR can't run it (only transcribe.cpp, which has no server), it has no biasing, it writes spoken punctuation as `{period}` and no casing, and its general English is poor (17.9% on LibriSpeech clean).
    - **Omi Med STT v1** (Omi Health, Sept 2026; `omi-health/omi-med-stt-v1`, CC-BY-4.0): Parakeet TDT 0.6B v2 plus a medical adapter, a rank-128 bottleneck added after every Conformer layer. Self-reported on a private 1,513-clip GP-consultation set: 6.5% WER, 97.8% medical-term recall, 95% on drugs. CrispASR can't run it: its GGUF (`omi-health/omi-med-stt-v1-gguf`, q8_0 929 MB) is for a patched `parakeet.cpp`, and CrispASR's Parakeet engine has no adapter. **Keep the file out of `cohere-gguf\`**: its architecture is `parakeet`, so ➕ would offer it, and a load that ignored the adapter would be plain Parakeet v2 under the Omi name. Omi's patch is about 40 lines of C++. **Measured through Omi's hosted copy** (`omi-medical-edge`, 2026-09-28): no better than Parakeet v3 on the clips ("hematochesia" ×2, "uretherethiasis"), so **not worth running locally** ([4.3](#43-context-biasing)).
    - Not worth it: Voxtral Small 24B (no CrispASR support, no biasing), Granite Speech 3.3 8B, Kyutai STT, Phi-4-multimodal, Whisper large-v3 (`prompt` only, which WhisperInk doesn't send).
  - **Survey update (2026-11-22; Hugging Face search for medical speech models, plus the Open ASR Leaderboard).** Granite Speech 5.0 2B, Musci-ASR and `yuriyvnv/Qwen3-ASR-1.7B-EN-Medical` (2026-11-23) were measured and rejected ([9.2](#92-decided-against-dont-re-propose-without-new-evidence)). Not yet measured:
    - **NVIDIA Nemotron 3.5 Transcribe 30B-A4B** (2026-10, OpenMDW-1.1, commercial use allowed). Not medical-trained.
      - **Biasing:** it takes the list as a per-request instruction ("Transcribe with punctuation and capitalization. Context terms: …"). NVIDIA's medical example adds "Use these terms only when supported by the audio."
      - **Runtime:** NVIDIA's NeMo-Speech.cpp, which has a Windows x86_64 CUDA release (v0.3.0, 508 MB) and a local server (`/v1/chat/completions` with `input_audio`). As a provider it would need a new transcriber kind.
      - **Size:** the IQ4_NL GGUF is a 19 GiB decoder plus a 1.6 GiB encoder, for 24 GB GPUs, so it takes one 3090.
      - **Leaderboard:** 6.13 average, the same as Qwen3 1.7B's 6.15, but worse on the private scripted set (3.58 against 2.87).
      - **In NVIDIA's report:** a fine-tuned copy beat "an open medical-specialist model" on Eka Care's Indian-English medical clips (12.17 against 13.79 % WER).
    - **Lower:**
      - `yuriyvnv/parakeet-tdt-0.6b-EN-Medical`, the rejected Qwen3 fine-tune's Parakeet sibling: `.nemo` only, and the Parakeet family ignores the list;
      - Google MedASR: trained on dictation, but lowercase, no biasing, and CrispASR doesn't run it;
      - Eka Care Parrotlet-a 2.5 Pro: Whisper large-v3 encoder plus MedGemma 4B, Indian English and Indic languages, a Python/torch stack;
      - Salesforce SOV-Transcribe-1: Apache-2.0, context biasing, leaderboard 5.96; 27B MoE in bf16, vLLM or Transformers only;
      - CobuildX `cbx-healthcare-speech-to-text-0.6B`: its own card says the base model is more accurate on single short sentences;
      - Ivy Dictation: rewrites what was said ("Tuesday, sorry, Thursday" → "Thursday");
      - Whisper medical fine-tunes: trained on PriMock57's 57 consultations.
  - Both upstream bugs the owner filed on 2026-09-25 ([CrispStrobe/CrispASR#471](https://github.com/CrispStrobe/CrispASR/issues/471), [#472](https://github.com/CrispStrobe/CrispASR/issues/472)) are fixed in the deployed v0.8.38; `plans/voxtral-3b-tokenizer-fix.md` is history.
- **Granite Speech 5.0 TurboCTC** (IBM, released 2026-08-25: 470M, English only, a CTC Conformer with no LLM head, 1.33% WER on LibriSpeech test-clean). The owner asked for it on 2026-09-24, and it **can't be a drop-in yet**:
  - CrispASR has no backend for its `general.architecture`, `granite_speech5_ctc`, in v0.8.36 or upstream `main`, and no issue asks for one. Still none in v0.8.48 (checked 2026-10-30). IBM's other 5.0 model, Granite Speech 5.0 2B, does run there ([5.1](#51-current-deployment)).
  - [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp) runs it (GGUFs at `handy-computer/granite-speech-5.0-470m-turboctc-gguf`, prebuilt Windows CUDA binaries) but has no server mode, so using it would mean a second local engine in WhisperInk.
  - Recommended: ask CrispASR upstream for it. It already runs the Granite 4.1 NAR, whose encoder is a close relative (a self-conditioned Conformer with a BPE CTC head). Once it's there it's a CrispASR update plus a ➕. Filing the issue is public, so it needs the owner's go-ahead.
  - Expect lowercase with no punctuation: its vocabulary has capitals only as single base characters, none in its 16,127 merges, so as a drop-in it would get `fullstop`. It has no vocabulary-biasing surface.
- **Phone link**: WhisperInk as a listener on elevenlabs-web's existing worker endpoints. **CapsLock-hold** as a second hotkey?
- **Public-repo hygiene.**
  - `plans/packaging-polish-prompt.md` contains the owner's full name in a path, and `_scratch/biasing/_routeb_gate.ps1` a hardcoded username.
  - Fixing the files is easy. Removing them from history needs a rewrite and a force-push, and that's the owner's decision.

## 10.2 Known bugs found in the 2026-09-23 audit

Each was inferred from reading the code; none was reproduced. Line numbers are at `a9e288a`.

| Bug | Where | Effect |
|---|---|---|
| **A bad config.json edit wipes the API keys** | `LoadConfig` (one try/catch; `WarmMicEnabled` and the numeric knobs are read without a type check) then `RunFirstRunCheck` → `SaveConfig` | A wrong-typed value aborts the load partway; the first-run check then saves the partial or default providers over the file |
| **The support bundle can leak API keys** | `SupportBundle.cs:194–197` | If config.json doesn't parse, it's zipped raw |
| **Google Chirp 3 ignores the take's deadline** | `GoogleChirp3Transcriber.cs:79–96, 192, 196` | Its own 30 s client limit applies instead: the hidden length limit the deadlines were meant to remove |
| **Empty text is reported as a request failure by 6 providers** | Soniox, Deepgram, Google Chirp 3, Modulate, Smallest and Reson8 return `null` for an empty transcript | "Failed — saved ↻" with no `returned NO TEXT` line, instead of "No text!", which hides how a broken backend presents. With `SilenceThreshold` at 0 it also turns a silent take's Dismissed blip into an Error. Several of their comments claim otherwise |
| **"⚡ Instant start: OFF" keeps the mic open anyway** | `RestartMicIdleTimer` returns early when warm-mic is off (MainWindow ~1287) | After the first take the mic stays open for the whole session. Seen live on 2026-10-12: with it off, WhisperInk held a dead input open for 6 minutes between takes, so re-plugging the real mic changed nothing until it was re-picked ([8.1](#81-running-the-app)) |
| **The watchdog false-reinstalls after quiet periods** | `KeyboardHookService.cs:139` | The sweep is skipped while the hook sees keys, so their "pressed since" bits survive and trip the next idle check (6 reinstalls on 2026-09-23 after 37–56 s of quiet). Harmless, but noisy |
| **The settings dialog breaks Smallest.ai and `auto`** | `ProviderSettingsWindow.xaml.cs:67–72, 106–108, 121` | Strips the required trailing `/` and saves `auto` or multi-code languages as `en`, on every provider shown in the dialog |
| **`update-crispasr.ps1` never prunes** | Its `.old-*` backups in `cohere-gguf\` and its `%TEMP%\crispasr-update-*` folders | About 1 GB per CUDA backup, the 2026-09-28 one included. (Its other bug, a default tag of v0.7.1 that downgraded a bare run, is fixed: `-Tag` is required) |
| **A GGUF added after a failed take isn't found** | `CrispAsrServerTranscriber` resolves the glob once | Needs a provider switch, settings save or restart |
| **`cohere-gguf-server`'s loose glob** | `cohere-transcribe-*.gguf` | Downloading the q4 or q5 model (`scripts\get-model.ps1` or `download-cohere-*`) would silently change the CPU preset's model, and that file would never be offered under ➕, because the preset already "uses" it. **Cohere Transcribe 2's files are named `cohere-transcribe-2-*.gguf`** and sort ahead of `cohere-transcribe-q6_k.gguf`, so one dropped into the model folder would become the CPU preset's model and never be offered. Its Q8_0 is kept in `staging-models\` (2026-12-13) until the glob is pinned (to `cohere-transcribe-q*.gguf`, with a `RepairSupersededDefault` case) |
| **Stale diagnostics** | `ProviderDiagnostics.cs:77`, `CrispGpuProbe.cs:10–12` | Checks for `cohere.dll`/`parakeet.dll`; the GPU probe's comment claims it runs crispasr |
| **Computed properties saved to config.json** | `ApiProvider` has no `[JsonIgnore]` | Nine dead fields per provider (`IsElevenLabs`, `Resolved*`, …) |
| **A dead input is called "Too quiet?"** (seen 2026-10-12, not an audit inference; [8.1](#81-running-the-app)) | Guard 2a (`level.Peak <= 0`) only catches exact digital zero | An input with nothing on it still has a bit of noise (peak 0.0001), so it passes the dead-input guard and gets the silence gate's "Too quiet? Saved ↻" instead of the Error "No mic signal!". The other half of that evening's failure, a missing mic replaced without a word, is fixed: the mic is found by name and a missing one announced ([3.4](#34-capture-pipeline-miccapturecs)), and silence on a stand-in input is "Mic missing!". What's left is the chosen mic itself delivering nothing (a hardware mute, a dead capsule). Fix, not built: treat a near-zero take as dead input, with the threshold measured against real silent takes from the owner's mic first (one on 2026-09-23 was RMS 0.00022 and peak 0.0015; that evening's dead input was 0.00002 and 0.0001). The real level bars show it meanwhile |
| **🎚 Level acts on the wrong device while the chosen mic is missing** (found reading the code on 2026-12-05, not reproduced) | `MainWindow.BuildMicLevelMenu` uses `_selectedDeviceNumber`, which `ApplyMicChoice` updates only while the chosen mic is connected | With the mic gone, the first device stands in, but the Level menu reads and sets whatever sits at the missing mic's old position: the stand-in only when that position was 0 (as on the desktop), otherwise another input or none. Two features from two branches that met in the merge `34f8c24`. Fix: have the menu use the index of the device actually open, the stand-in's, not the chosen mic's position |
| **The health probe's port check leaks a faulted task** (seen 2026-09-24, not an audit inference) | `HealthProbe.IsPortListeningAsync` races `ConnectAsync` against a 300 ms `Task.Delay` and disposes the client when the delay wins | A refused connect to localhost takes Windows longer than 300 ms, so switching to a local provider whose server isn't up yet (every ➕ add) abandons the connect. Its faulted task (SocketException 995) reaches `debug.log` about 2 s later as `!!! TaskScheduler.UnobservedTaskException !!!`. Harmless but alarming. Fix: `ConnectAsync(host, port, token)` with the timeout on the token |
| **CrispASR's Voxtral 3B tokenizer emits ids past the model's vocabulary** (upstream; found and reproduced 2026-09-24; **fixed in v0.8.38, deployed 2026-09-28**) | CrispASR `src/voxtral.cpp`, v0.8.30 through v0.8.37. `tekken_build_reverse` makes all 150,000 serialized Tekken entries mergeable, but the model has embedding rows for the first 130,072 only. The August fix for the same bug (upstream #338, `voxtral_tekken_vocab.h`) went into `voxtral_tts.cpp` and `voxtral4b.cpp` only | A bias term whose merges reach the tail gets an id ≥ 131,072, and the embedding lookup reads out of bounds. "epigastric" → `astric` = 146,371: every take, `neutral` included, returns ~520 `<unk>` after ~6 s. "syncopal" → `opal` = 131,628 happened not to show, but it's the same read, and on CPU #338 hit an assertion. `_scratch\biasing\_tekken_ids.ps1` names the affected terms in a list. Upstream fix: use `active_bpe_count()` and `token_id_in_range()` in `src/voxtral.cpp`. Reported as [CrispStrobe/CrispASR#472](https://github.com/CrispStrobe/CrispASR/issues/472) with a `jfk.wav` repro (`--hotwords epigastric`): 512 `<unk>` on CUDA, and on CPU a `GGML_ASSERT(i01 >= 0 && i01 < ne01)` in `get_rows`. Still in v0.8.37. Fixed in v0.8.38 (`5433cb0d`): only the 130,072 entries with embeddings take part in merges, an out-of-range id is dropped with a warning instead of reaching `get_rows`, and the 3B uses the shared mistral-common pre-tokenizer ([4.12](#412-local-presets-crispasr)). On the desktop the full 21-term list then transcribed all 24 A/B requests properly (2026-09-28) |
| **CrispASR can cut a take into a piece of pure silence, and a speech-LLM fills it** (upstream; found and reproduced 2026-09-24; **fixed in v0.8.38, deployed 2026-09-28**) | The server's slicer (`crispasr_energy_chunk_slices`, for a take longer than `chunk_seconds`) cuts at the quietest 100 ms in the last 5 s before each mark. When a take runs past a mark after the speech has stopped, that's the silence after the last word | Qwen3 answers a silent piece, even 0.3 s of one, with the whole bias list, or with invented text when there's no list. Fixed on our side for `qwen3-asr-1.7b-local` (2026-09-25): 60 s pieces, and WhisperInk cuts a longer take itself so no piece is silent ([5.3](#53-how-whisperink-runs-it-crispasrservertranscriber)). Granite and speech-LLMs added with ➕ still get the server's 30 s pieces; on v0.8.30 Granite recited the list too ([4.3](#43-context-biasing)). Reported upstream with a `jfk.wav` repro as [CrispStrobe/CrispASR#471](https://github.com/CrispStrobe/CrispASR/issues/471). Fixed in v0.8.38 (`ee38c7a5`): after slicing, a slice with no speech in it is dropped. That's judged by its loudest 100 ms against the recording's own 10th- and 95th-percentile levels, so room noise counts as silence ([10.3](#103-backlog) has the catch). On the `-Tails` takes it stopped every recital by Qwen3 and Granite (2026-09-28) |
| **Zoom can answer with timestamps and a speaker name in the text** (seen in the 2026-12-06 web-takes run, found 2026-12-07; not reproduced in the app) | `ZoomScribeTranscriber` pastes `result.text_display` as it comes | On 6 of 266 web takes, the same 6 with and without the list, Zoom's `text_display` came back as `00:00.00 <name> …` with a timestamp before each segment. Five of the takes were under 29 s and all were ordinary 16 kHz mono, so the app's cutting isn't the cause; none of the 1,395 archive takes did it on 2026-12-07. In the app that text would be pasted into the chart as is. Fix, not built: take the text from `segments[].text`, or refuse text that starts with a timestamp, after one probe call saves Zoom's raw answer for one of the six |
| **A transcript of `<unk>` tokens is pasted as a success** (found 2026-09-24) | `CrispAsrServerTranscriber.PostMultipartAsync` returns any non-empty `text` | The Voxtral bug above would have pasted 2,600 characters of `<unk>` into the chart with the Success tone, and the take would count as delivered. v0.8.38 fixed that bug, not this one: the next tokenizer bug, or a rollback to v0.8.30, would paste it again. Fix: treat `<unk>` in the text as a failed request (Error, take kept for a retry) |
| **`HttpTranscriber` has no separate client-timeout arm** | `HttpTranscriber.cs:87–97` | A client timeout logs as a generic `TaskCanceledException` (only reachable after the 2 h 10 min backstop) |
| **Dead code** | `TextInjector.TypeTextTo`/`GetSelectedText`; MainWindow `ActiveApiKey`, `TryParsePortFromUrl`, `GetWavDurationMs(string)`, private `IsLocalProvider`; `HealthProbe.Last`; the `AppConfig` class | Delete |
| **Stale comments and labels** | `AppConfig.cs` Parakeet RNNT (says null = beam-5); the `TextInjector` class comment (realtime/AI modes); comments calling it a "hook thread"; `BiasMechanism = "hotwords"` on the Cohere and Voxtral 4B presets, whose backends ignore it | Mislead readers |

## 10.3 Backlog

- **Made-up words for non-speech on local models.** `TranscriptGuard` refuses the bias list coming back, but Granite 2B and 2B Plus, Parakeet RNNT and Cohere still write short phrases ("thank you", "Mhm", "the film was directed by …") for a cough or a throat clear, and a local Qwen3 without the list writes "Uh huh." Text alone can't tell those from a real one-word dictation. Options, none built: a shorter minimum for sustained speech in `SpeechDetector` (a cough was 330 ms, but real one-word takes can be that short, and a wrongly dropped take is a lost dictation, so it needs the read-aloud clips to tune), or a denylist of the phrases that appeared, delivered with a Warn instead of dropped. The cloud providers and the other Parakeet models didn't do it.

- **The other local speech-LLMs still get the server's 30 s pieces** ([10.2](#102-known-bugs-found-in-the-2026-09-23-audit)). WhisperInk's own cuts apply only to a preset that sets `chunk_seconds`, so far just Qwen3. Granite's preset, and a Qwen3 or Granite added with ➕, would need it too; measure each first, since one piece per minute suited Qwen3 and not necessarily them. Upstream's #471 fix, deployed with v0.8.38, drops a slice with no speech: on the `-Tails` takes it stopped Granite reciting the list, which it did on v0.8.30 (2026-09-28, [4.3](#43-context-biasing)). But it judges by the loudest 100 ms, so a slice holding nothing but a click or a cough, such as the key-up click at the end of a take, would still be sent (not tested). WhisperInk's own cuts judge by sustained speech, which a click isn't, so keep them for Qwen3. Before relying on upstream alone for Granite, test the `-Tails` takes with a click added to the tail.
- **Streamed upload for Deepgram and Smallest.ai.** Both take the audio as the raw request body, with the format in query params.
- **Coverage checks for Deepgram and Soniox.** Deepgram has per-word `end` times and Soniox tokens have `end_ms`, so each is a small `ITranscriptCoverage` implementation.
- **A `PreRollRing` test in the harness.** The old "400 trials" check was never committed.
- **`TranscriptCoverage` still uses a fixed 0.01 speech-frame threshold**, from the same wrong calibration the silence gate had. On quiet takes it under-detects speech, so the incomplete-transcript check goes lenient. Switch it to `SpeechDetector`'s per-take floor.
- **Check `SpeechDetector` against real silence.** Its negative cases are synthetic. The takes kept under 🔇 Judged silent, with the levels in their `[skip]` lines, are the data.
- **`LoadConfig` should save after merging or repairing defaults.** Also make it robust per field: skip a bad field rather than abort the load.
- **Try a Whisper large-v3-turbo preset** for `prompt` biasing. The transcriber would need to send `prompt`, and the GGUF is ~1.6 GB.
- **Pull the batch pipeline out of `MainWindow`** into its own state machine.
- **A `-dev N` GPU-index knob.**
- **CrispASR `/load` hot-swap** instead of one port per preset.
- **Update `README.md`.** It describes deleted Cohere classes and a removed "mode = Batch", and its provider and file tables are months out of date; only "Adding your own local model" was rewritten (2026-09-24). Also update `docs/TRANSCRIPTION_ACCURACY_GUIDE.md`, which has no Scribe Medical or streaming. There is also no `LICENSE` file, though README links to one.
- **Retire `scripts\download-cohere-*.ps1`** for `get-model.ps1`, which checks the download and never leaves a partial file where the app looks.
- **Settings dialog fields for local presets.** It shows only beam size and hotword boost; the glob, port, backend hint and punctuation model need a config.json edit. Less pressing now that ➕ fills them in.
- **Housekeeping.**
  - `origin` has `main`, `parameter-optimization` (an abandoned April fork), and `feat/zoom-scribe`, `feat/mic-level` and `desktop/zoom-scribe` (checked 2026-12-05). Those three are merged into `main`, and so are nine local branches: `feat/drop-in-local-models`, `feat/keep-audio`, `feat/omi-provider`, `feat/omi-warning`, `fix/real-level-bars`, `feat/zoom-scribe`, `feat/mic-level`, `desktop/zoom-scribe` and `claude/gracious-mirzakhani-c9c315`. All of them can be deleted; deleting the remote ones is a push, so it waits for the owner.
  - Old worktrees under `.claude\worktrees\` hold stale copies of the source. **Exclude `.claude` from repo-wide searches.**

---

# Maintaining this file

This file is how the next session picks the project up, so a stale sentence here costs more than a missing one. The 2026-09-23 rewrite audited every checkable claim against the code, and found several that had quietly stopped being true:
- Granite "ignoring" bias terms;
- Reson8 "never tested";
- closing the window "uninstalling" the hook;
- a build target and a DLL history that were both wrong;
- a Chirp 3 logging gotcha that had long been fixed.

- **Update it in the same commit as the change it describes.** New behaviour goes in the matching Part. Don't append dated narrative at the end.
- **Keep [1.2 Current state](#12-current-state-2026-09-28) true.** It is the first thing a session reads.
- **Date every measurement and name the method and sample size.** Numbers from different harnesses or days aren't comparable. Put the comparison in one table from one run.
- **Record decisions *and rejections*** in [Part 9](#part-9--history-and-decisions) with the reason, so they aren't re-proposed without new evidence.
- **Check names, counts and constants with grep before writing them.**
- **The repo is public.** No API keys, voice recordings, transcripts, personal names or employer details, here or anywhere in the repo.
- **Machine-specific facts belong in "Current state"**, marked as such (which provider is active, which GGUFs are on disk). They differ between the desktop and the laptop.
